# Praxis

Praxis packages shared agent capabilities. Each skill lives in `skills/<name>/SKILL.md`.

## Claude Code

Add the marketplace and install Praxis. Choose **User** scope to use it across projects.

```text
/plugin marketplace add axjab/praxis
/plugin install praxis@axjab
```

To install individual skills, use any of the standalone entries.

```text
/plugin install tldr@axjab
/plugin install tutor@axjab
/plugin install bash-style@axjab
/plugin install agent-architect@axjab
```

If you already added the marketplace, run `/plugin marketplace update axjab` to refresh its entries. Choose between the full bundle and standalone installs to avoid loading the same skill twice. `/hooks` lists the hooks the bundle adds.

| Skill | Full bundle | Standalone |
| --- | --- | --- |
| Summarize a document | `/praxis:tldr path/to/document.md` | `/tldr:tldr path/to/document.md` |
| Start a codebase walkthrough | `/praxis:tutor on` | `/tutor:tutor on` |
| Apply the Bash house style | `/praxis:bash-style` | `/bash-style:bash-style` |
| Audit, fix or start a role agent repo (task-ops style) | `/praxis:agent-architect path/to/repo` | `/agent-architect:agent-architect path/to/repo` |

Agent Architect also loads on its own when you ask to critique or restructure an agent repository's `AGENTS.md`, routes, data layout or profile.

For local development, launch `claude --plugin-dir /absolute/path/to/praxis`.

## Hooks

Each project supplies its own executable scripts. In Claude Code, Codex and OpenCode, `hooks/dispatch.sh` checks the session workspace for `.agents/hook.d/<Event>/` and `.agents/hooks.d/<Event>/`. If both exist, it runs `hook.d` first, then `hooks.d`, in name order within each. If both point to the same event directory, it runs that directory once. Move old `.agent/hook.d/` scripts to one of the supported paths.

```text
<project>/.agents/hook.d/
├─ SessionStart/10-hello.sh
└─ PreToolUse/10-guard.sh
```

Make a script executable to enable it; remove it or use `chmod -x` to turn it off. Scripts get event JSON on stdin and can print one JSON object on exit 0. Exit 2 stops the remaining scripts for that event. Enable the dispatcher only in workspaces whose scripts you trust: they run with the client's OS privileges.

The dispatcher needs Bash and [`jq`](https://jqlang.org) on the machine running the hooks. If an event has executable drop-ins and `jq` is missing, it reports an error. See [`hooks/KNOWN-ISSUES.md`](hooks/KNOWN-ISSUES.md) for open issues.

### Claude Code

The full bundle registers `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `Stop`, `SubagentStop`, `PreCompact`, `Notification`, and `SessionEnd` via `hooks/hooks.json`. The dispatcher looks in `$CLAUDE_PROJECT_DIR`, falling back to the event's `cwd`. On startup below a folder marked by `.agents/`, it shows a hint without loading the parent folder's scripts. `$HOME` is skipped when looking for a parent workspace.

### Codex

Codex reads the Claude marketplace and loads the bundle's `hooks/hooks.json` through its Claude plugin compatibility. No separate manifest is needed.

```text
codex plugin marketplace add axjab/praxis
codex plugin add praxis@axjab
```

Codex skips plugin hooks until you trust them: open `/hooks` in the CLI (or **Settings > Hooks** in the desktop app), review the dispatcher entries and trust them. Trust covers the hook definition and the plugin's bundled scripts, so a Praxis update asks for a new review. It does not cover a workspace's drop-ins, which change without a new review.

Codex runs every registered event except `Notification`, which it has no event for and skips without a warning. Codex doesn't set `CLAUDE_PROJECT_DIR`, so the dispatcher uses the event's `cwd`: the folder Codex was started in. Start Codex at the workspace root, or the startup hint names the `.agents/` folder above you. Codex sets `PLUGIN_ROOT` alongside `CLAUDE_PLUGIN_ROOT`, and its events carry the Claude fields plus Codex ones such as `turn_id`.

Codex is stricter than Claude Code about some output, and the dispatcher passes merged output through unchanged:

- `PreToolUse` accepts only `systemMessage` and `hookSpecificOutput` (`permissionDecision: "deny"`, or `"allow"` with `updatedInput`). `continue`, `stopReason` or `suppressOutput` mark the hook as failed and the tool call goes ahead. `permissionDecision: "ask"` isn't supported yet.
- `SessionEnd` hooks time out after 1 second by default, so keep those drop-ins quick.
- Plain stdout from `SessionStart` and `UserPromptSubmit` becomes context in Codex as in Claude Code, but the dispatcher drops it (see known issue 5).

### OpenCode V2

The adapter is discovered when OpenCode runs from the Praxis checkout. To enable hooks in another workspace, add the adapter directory to that workspace's `opencode.json` (substitute the absolute path to your Praxis checkout):

```json
{
  "plugins": ["/workspace/praxis/.opencode/plugins/praxis-hooks"]
}
```

| Drop-in event | When OpenCode runs it |
| --- | --- |
| `SessionStart` | Before the first user prompt the plugin sees in a session, including a resumed session after plugin reload. |
| `UserPromptSubmit` | Before admitting a user prompt. |
| `PreToolUse` / `PostToolUse` | Before a tool call / after a successful tool call, through OpenCode's tool hooks. |
| `PreCompact` | Before the compaction model request. |
| `Stop` / `SubagentStop` | After successful execution in a top-level / child session. These observe completion asynchronously. |

The adapter uses the session's OpenCode location as the workspace and supplies it as both `cwd` and `CLAUDE_PROJECT_DIR`. It sets `client: "opencode"`, `hook_event_name`, and `session_id`, plus `source: "startup"` for `SessionStart`, `prompt` for `UserPromptSubmit`, and native OpenCode tool names and inputs for tool hooks. There is no Claude transcript path; hooks that read Claude transcripts need an OpenCode-aware reader.

OpenCode applies `additionalContext` from startup and prompt hooks to model requests, and from compaction hooks to the compaction request. OpenCode V2 plugins can't show text in the chat or a toast. So the adapter asks the agent to relay a `systemMessage` from `SessionStart` or `UserPromptSubmit`: it adds the message to the model context with an instruction to start the reply to that prompt with it, word for word. Each message is relayed once, in the reply to the prompt it came with. Block reasons, drop-in diagnostics (stderr) and the `systemMessage` of other events go to the server log and, when OpenCode runs in a [Herdr](https://herdr.dev) pane (`HERDR_SOCKET_PATH` is set), to a Herdr notification titled `<workspace> · <Event>` (⚠️ for warnings). The adapter runs `$HERDR_BIN_PATH` or `herdr` from `PATH`. Herdr shows notifications only when toasts are on: set `delivery = "herdr"` under `[ui.toast]` in `~/.config/herdr/config.toml` (the default is `"off"`), then run `herdr server reload-config`. Exit 2 and JSON block/deny results can abort prompt admission, a tool call before execution, or compaction. For a blocked prompt, OpenCode reports a generic error to the client and logs the hook's reason. Completion hooks can't undo an action; Claude-specific approval prompts, input rewrites, `Notification`, and `SessionEnd` aren't mapped.

## OpenCode V2 skills

Launch OpenCode from the Praxis root to use the included `opencode.json`. To use the skills from other working directories, add the absolute checkout path to the skills array in your user configuration. For a checkout at `/workspace/praxis`, the entry looks like this:

```json
{
  "skills": ["/workspace/praxis/skills"]
}
```

## Tests

Run `python3 -m unittest discover -s tests` from the checkout. Skills with model-run test cases keep them in `skills/<name>/evals/`, in the layout `claude plugin eval` reads; run them from the skill directory with `claude plugin eval . --scaffold`.

Run `node --test tests/opencode-hooks.test.mjs` with Node.js 22 or later to test the OpenCode adapter with real drop-in scripts and no model credentials.

## Repository administration

Run `./scripts/repo-admin.py` from the checkout with Python 3. The menu shows which skills have standalone marketplace entries and can add missing entries to `.claude-plugin/marketplace.json`.
