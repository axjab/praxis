"""Tests for hooks/dispatch.sh: it must run the project's drop-ins as if Claude Code ran each as its own hook.

Run from the repository root: python3 -m unittest discover -s tests
"""

import json
import os
import shutil
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DISPATCH = ROOT / "hooks" / "dispatch.sh"


class Dispatch(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp)
        self.project = self.tmp / "project"
        (self.project / "repo").mkdir(parents=True)
        self.home = self.tmp / "home"
        self.home.mkdir()

    def drop_in(self, event, name, body, executable=True, project=None, folder_name=".agents/hook.d"):
        folder = (project or self.project) / folder_name / event
        folder.mkdir(parents=True, exist_ok=True)
        path = folder / name
        path.write_text("#!/usr/bin/env bash\n" + body + "\n")
        if executable:
            path.chmod(path.stat().st_mode | stat.S_IXUSR)
        return path

    def run_dispatch(self, event="SessionStart", payload=None, project_dir="default", cwd=None, path=None):
        """project_dir: "default" = self.project, None = CLAUDE_PROJECT_DIR unset, else that path.
        path: replaces PATH, e.g. to hide jq."""
        payload = dict(payload or {"hook_event_name": event, "source": "startup"})
        payload["cwd"] = str(cwd or self.project)
        env = {k: v for k, v in os.environ.items() if k != "CLAUDE_PROJECT_DIR"}
        env["HOME"] = str(self.home)
        if project_dir == "default":
            env["CLAUDE_PROJECT_DIR"] = str(self.project)
        elif project_dir is not None:
            env["CLAUDE_PROJECT_DIR"] = str(project_dir)
        if path is not None:
            env["PATH"] = str(path)
        return subprocess.run([str(DISPATCH), event], input=json.dumps(payload),
                              capture_output=True, text=True, env=env)

    # Where the drop-ins come from

    def test_project_without_hook_d_runs_nothing(self):
        result = self.run_dispatch()
        self.assertEqual((result.returncode, result.stdout, result.stderr), (0, "", ""))

    def test_project_drop_in_runs(self):
        self.drop_in("SessionStart", "10-a.sh", """echo '{"systemMessage":"a"}'""")
        self.assertEqual(json.loads(self.run_dispatch().stdout), {"systemMessage": "a"})

    def test_both_hook_directories_run_in_documented_order(self):
        self.drop_in("SessionStart", "20-b.sh", """echo '{"systemMessage":"b"}'""")
        self.drop_in("SessionStart", "10-a.sh", """echo '{"systemMessage":"a"}'""")
        self.drop_in("SessionStart", "01-c.sh", """echo '{"systemMessage":"c"}'""",
                     folder_name=".agents/hooks.d")
        self.drop_in("SessionStart", "01-old.sh", "exit 2", folder_name=".agent/hook.d")
        result = self.run_dispatch()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout), {"systemMessage": "a\nb\nc"})

    def test_project_dir_wins_when_claude_works_in_a_subfolder(self):
        self.drop_in("SessionStart", "10-a.sh", """echo '{"systemMessage":"a"}'""")
        result = self.run_dispatch(cwd=self.project / "repo")
        self.assertEqual(json.loads(result.stdout), {"systemMessage": "a"})

    def test_codex_event_without_project_dir_uses_its_cwd(self):
        # Codex sets PLUGIN_ROOT and CLAUDE_PLUGIN_ROOT but not CLAUDE_PROJECT_DIR.
        self.drop_in("PreToolUse", "10-deny.sh", """jq -c '{hookSpecificOutput: {hookEventName: "PreToolUse",
            permissionDecision: "deny", permissionDecisionReason: (.turn_id + " " + .tool_name)}}'""")
        payload = {"hook_event_name": "PreToolUse", "session_id": "s", "turn_id": "t1", "model": "m",
                   "permission_mode": "default", "tool_name": "Bash", "tool_use_id": "u",
                   "tool_input": {"command": "rm -rf /"}}
        result = self.run_dispatch("PreToolUse", payload, project_dir=None)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(result.stdout)["hookSpecificOutput"]["permissionDecisionReason"], "t1 Bash")

    def test_cwd_is_the_fallback_when_project_dir_is_unset(self):
        self.drop_in("SessionStart", "10-a.sh", """echo '{"systemMessage":"a"}'""")
        result = self.run_dispatch(project_dir=None, cwd=self.project)
        self.assertEqual(json.loads(result.stdout), {"systemMessage": "a"})

    def test_another_projects_hooks_do_not_run(self):
        other = self.tmp / "other"
        other.mkdir()
        self.drop_in("SessionStart", "10-a.sh", """echo '{"systemMessage":"a"}'""")
        self.assertEqual(self.run_dispatch(project_dir=other, cwd=other).stdout, "")

    def test_home_hook_d_is_never_used(self):
        self.drop_in("SessionStart", "10-home.sh", """echo '{"systemMessage":"home"}'""", project=self.home)
        self.assertEqual(self.run_dispatch().stdout, "")

    # Without jq

    def bin_without_jq(self):
        """A PATH holding only bash, so `#!/usr/bin/env bash` still resolves but jq does not."""
        folder = self.tmp / "bin"
        folder.mkdir()
        (folder / "bash").symlink_to(shutil.which("bash"))
        return folder

    def test_without_jq_and_no_drop_ins_is_silent(self):
        result = self.run_dispatch(path=self.bin_without_jq())
        self.assertEqual((result.returncode, result.stdout, result.stderr), (0, "", ""))

    def test_without_jq_a_drop_in_is_an_error_that_names_jq(self):
        hook = self.drop_in("SessionStart", "10-a.sh", """echo '{"systemMessage":"a"}'""",
                            folder_name=".agents/hooks.d")
        result = self.run_dispatch(path=self.bin_without_jq())
        self.assertEqual((result.returncode, result.stdout), (1, ""))
        self.assertIn("jq is required", result.stderr)
        self.assertIn(str(hook), result.stderr)

    # What the dispatcher does with them

    def test_messages_and_context_are_joined_in_name_order(self):
        self.drop_in("SessionStart", "20-b.sh",
                     """echo '{"systemMessage":"b","hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"cb"}}'""")
        self.drop_in("SessionStart", "10-a.sh",
                     """echo '{"systemMessage":"a","hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"ca"}}'""")
        out = json.loads(self.run_dispatch().stdout)
        self.assertEqual(out["systemMessage"], "a\nb")
        self.assertEqual(out["hookSpecificOutput"], {"hookEventName": "SessionStart", "additionalContext": "ca\ncb"})

    def test_exit_2_blocks_with_stderr_and_stops_later_drop_ins(self):
        self.drop_in("PreToolUse", "10-guard.sh", "echo 'no pushing' >&2; exit 2")
        marker = self.tmp / "ran"
        self.drop_in("PreToolUse", "20-later.sh", f"touch {marker}", folder_name=".agents/hooks.d")
        result = self.run_dispatch("PreToolUse", {"tool_name": "Bash", "tool_input": {"command": "git push"}})
        self.assertEqual(result.returncode, 2)
        self.assertIn("no pushing", result.stderr)
        self.assertFalse(marker.exists())

    def test_json_denial_and_stop_survive_later_allow_with_their_own_reasons(self):
        self.drop_in("PreToolUse", "10-deny.sh", """echo '{
          "continue":false,"stopReason":"stop","decision":"block","reason":"block",
          "hookSpecificOutput":{"permissionDecision":"deny","permissionDecisionReason":"deny"}
        }'""")
        self.drop_in("PreToolUse", "20-allow.sh", """echo '{
          "continue":true,"stopReason":"other","decision":"approve","reason":"other",
          "hookSpecificOutput":{"permissionDecision":"allow","permissionDecisionReason":"allow"}
        }'""", folder_name=".agents/hooks.d")
        output = json.loads(self.run_dispatch("PreToolUse").stdout)
        self.assertEqual(output, {
            "continue": False, "stopReason": "stop", "decision": "block", "reason": "block",
            "hookSpecificOutput": {"permissionDecision": "deny", "permissionDecisionReason": "deny"},
        })

    def test_other_failures_are_reported_and_do_not_block(self):
        self.drop_in("SessionStart", "10-broken.sh", "echo boom >&2; exit 1")
        self.drop_in("SessionStart", "20-ok.sh", """echo '{"systemMessage":"ok"}'""")
        result = self.run_dispatch()
        self.assertEqual(result.returncode, 0)
        self.assertIn("boom", result.stderr)
        self.assertEqual(json.loads(result.stdout)["systemMessage"], "ok")

    def test_non_executable_files_are_skipped(self):
        self.drop_in("SessionStart", "10-off.sh", """echo '{"systemMessage":"off"}'""", executable=False)
        self.assertEqual(self.run_dispatch().stdout, "")

    def test_output_that_is_not_a_json_object_is_ignored_with_a_warning(self):
        self.drop_in("SessionStart", "10-text.sh", "echo plain text")
        result = self.run_dispatch()
        self.assertEqual((result.returncode, result.stdout), (0, ""))
        self.assertIn("did not print one JSON object", result.stderr)

    def test_every_drop_in_gets_the_same_input(self):
        for name in ("10-a.sh", "20-b.sh"):
            self.drop_in("SessionStart", name, """jq -c '{systemMessage: .source}'""")
        self.assertEqual(json.loads(self.run_dispatch().stdout)["systemMessage"], "startup\nstartup")

    def test_symlinked_hook_d_is_followed(self):
        real = self.tmp / "versioned-hooks"
        self.drop_in("SessionStart", "10-a.sh", """echo '{"systemMessage":"a"}'""", project=real)
        (self.project / ".agents").mkdir()
        (self.project / ".agents" / "hook.d").symlink_to(real / ".agents" / "hook.d")
        (self.project / ".agents" / "hooks.d").symlink_to(real / ".agents" / "hook.d")
        self.assertEqual(json.loads(self.run_dispatch().stdout), {"systemMessage": "a"})


class StartHint(unittest.TestCase):
    """On SessionStart (startup), a session started below an .agents/ workspace root gets a hint."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp)
        self.root = self.tmp / "ws"
        self.start = self.root / "repo" / "src"            # 2 levels below the root
        self.start.mkdir(parents=True)
        self.home = self.tmp / "home"
        self.home.mkdir()

    def hook(self, base, event, name="10-x.sh", body="exit 0", folder_name="hook.d"):
        folder = base / ".agents" / folder_name / event
        folder.mkdir(parents=True, exist_ok=True)
        path = folder / name
        path.write_text("#!/usr/bin/env bash\n" + body + "\n")
        path.chmod(path.stat().st_mode | stat.S_IXUSR)
        return path

    def run_start(self, start=None, source="startup", event="SessionStart"):
        start = start or self.start
        env = {k: v for k, v in os.environ.items() if k != "CLAUDE_PROJECT_DIR"}
        env.update(HOME=str(self.home), CLAUDE_PROJECT_DIR=str(start))
        payload = {"hook_event_name": event, "source": source, "cwd": str(start)}
        result = subprocess.run([str(DISPATCH), event], input=json.dumps(payload),
                                capture_output=True, text=True, env=env, cwd=self.tmp, timeout=5)
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout) if result.stdout else {}

    def test_two_levels_down_names_the_root_the_levels_and_the_hooked_events(self):
        hook = self.hook(self.root, "SessionStart")
        moved = self.tmp / "hook"
        hook.rename(moved)
        hook.symlink_to(moved)
        self.hook(self.root, "PreToolUse", folder_name="hooks.d")
        out = self.run_start()
        self.assertEqual(out, {"systemMessage":
            f"\n⚠️ .agents/ found 2 levels up at {self.root} (hooks: PreToolUse, SessionStart). Is this intentional?"})

    def test_one_level_down_says_level(self):
        (self.root / ".agents").mkdir()
        self.assertIn("found 1 level up at", self.run_start(self.root / "repo")["systemMessage"])

    def test_relative_start_path_is_resolved(self):
        (self.root / ".agents").mkdir()
        output = self.run_start(self.start.relative_to(self.tmp))
        self.assertIn(f"found 2 levels up at {self.root}", output["systemMessage"])

    def test_root_without_drop_ins_says_no_hooks(self):
        (self.root / ".agents").mkdir()
        self.assertIn("(no hooks)", self.run_start()["systemMessage"])

    def test_the_hint_is_for_the_person_only(self):
        (self.root / ".agents").mkdir()
        self.assertNotIn("hookSpecificOutput", self.run_start())

    def test_a_nested_workspace_is_its_own_root(self):
        (self.root / ".agents").mkdir()
        (self.start / ".agents").mkdir()
        self.assertEqual(self.run_start(), {})

    def test_starting_at_the_root_runs_its_drop_ins_and_gives_no_hint(self):
        self.hook(self.root, "SessionStart", body="""echo '{"systemMessage":"hello"}'""")
        self.assertEqual(self.run_start(self.root), {"systemMessage": "hello"})

    def test_outside_any_workspace_is_silent(self):
        self.assertEqual(self.run_start(), {})

    def test_home_is_never_a_workspace_root(self):
        (self.home / ".agents").mkdir()
        start = self.home / "projects" / "x"
        start.mkdir(parents=True)
        self.assertEqual(self.run_start(start), {})

    def test_only_on_startup(self):
        (self.root / ".agents").mkdir()
        for source in ("resume", "clear", "compact"):
            self.assertEqual(self.run_start(source=source), {}, source)

    def test_only_on_session_start(self):
        (self.root / ".agents").mkdir()
        self.assertEqual(self.run_start(event="UserPromptSubmit"), {})

    def test_hint_joins_a_drop_in_message_of_a_nested_workspace_above(self):
        # The start folder's own drop-ins run and suppress the hint.
        (self.root / ".agents").mkdir()
        self.hook(self.start, "SessionStart", body="""echo '{"systemMessage":"own"}'""")
        self.assertEqual(self.run_start(), {"systemMessage": "own"})


class Manifest(unittest.TestCase):
    def test_every_event_runs_the_dispatcher_with_its_own_name(self):
        hooks = json.loads((ROOT / "hooks" / "hooks.json").read_text())["hooks"]
        for event, groups in hooks.items():
            command = groups[0]["hooks"][0]["command"]
            self.assertEqual(command, "${CLAUDE_PLUGIN_ROOT}/hooks/dispatch.sh " + event)

    def test_every_event_is_one_claude_code_and_codex_both_accept(self):
        # Codex 0.177 events. Notification is Claude-only: Codex skips it. Codex-only events
        # (Interrupt, PreModelRequest, PostModelRequest) would risk the file failing in Claude Code.
        codex = {"PreToolUse", "PermissionRequest", "PostToolUse", "PreCompact", "PostCompact",
                 "UserPromptSubmit", "SubagentStart", "SubagentStop", "Stop", "SessionStart", "SessionEnd"}
        hooks = json.loads((ROOT / "hooks" / "hooks.json").read_text())["hooks"]
        self.assertEqual(set(hooks) - codex, {"Notification"})

    def test_praxis_ships_no_hooks(self):
        self.assertFalse((ROOT / "hooks" / "hook.d").exists())
        for folder_name in ("hook.d", "hooks.d"):
            self.assertFalse((ROOT / ".agents" / folder_name).exists())


if __name__ == "__main__":
    unittest.main()
