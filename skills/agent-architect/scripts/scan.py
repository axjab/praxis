#!/usr/bin/env python3
"""Collect mechanical facts about a role-agent repository, for the audit step.

    python3 -I scan.py <repo> [--data-dir PATH]

Prints a markdown report of facts and flags. It reads files and lists names;
it never prints the contents of the private data directory and never writes.
Judgement (is this flag a real problem?) is left to the agent reading the report.
"""

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

SKIP_DIRS = {".git", "node_modules", "__pycache__", ".venv", "venv", "dist", "build"}
TEXT_EXT = {"", ".md", ".txt", ".py", ".sh", ".bash", ".json", ".yaml", ".yml", ".toml",
            ".html", ".js", ".ts", ".cfg", ".ini", ".env", ".csv"}
ABS_PATH = re.compile(r"(?<![\w.$}~-])(/(?:home|Users|workspace|root|mnt|opt|srv|data)/[^\s'\"`)>\]|,;]+|[A-Z]:\\[^\s'\"`]+)")
URL = re.compile(r"https?://[^\s)>\]'\"`]+")
COMMON_ENV = {"HOME", "PATH", "PWD", "USER", "SHELL", "TMPDIR", "TERM", "LANG", "OLDPWD", "IFS",
              "BASH_SOURCE", "LINENO", "RANDOM", "SECONDS", "HOSTNAME", "EDITOR", "PYTHONPATH"}
ENV_PATTERNS = [
    re.compile(r"os\.environ\.get\(\s*['\"]([A-Z][A-Z0-9_]+)['\"]"),
    re.compile(r"os\.environ\[\s*['\"]([A-Z][A-Z0-9_]+)['\"]\s*\]"),
    re.compile(r"os\.getenv\(\s*['\"]([A-Z][A-Z0-9_]+)['\"]"),
    re.compile(r"process\.env\.([A-Z][A-Z0-9_]+)"),
    re.compile(r"\$\{?([A-Z][A-Z0-9_]{2,})"),
]
SECRET_KEY = re.compile(r"(KEY|TOKEN|SECRET|PASSWORD|PASSWD)", re.I)
SCRIPT_DIRS = ("bin", "scripts", "_tools", "tools")
HOOK_DIRS = (".agents/hook.d", ".agents/hooks.d", ".agent/hook.d", ".claude/hooks", "hooks")


def ignore_rules(repo):
    """Simple .gitignore support for non-git folders: names, /anchored paths, *.ext."""
    rules = []
    gi = repo / ".gitignore"
    if gi.exists():
        for line in gi.read_text(errors="replace").splitlines():
            line = line.strip()
            if line and not line.startswith(("#", "!")):
                rules.append(line)
    return rules


def ignored(rel, rules):
    parts = rel.parts
    for r in rules:
        r2 = r.strip("/")
        if r.startswith("*."):
            if rel.name.endswith(r[1:]):
                return True
        elif "/" in r2:
            if rel.as_posix() == r2 or rel.as_posix().startswith(r2 + "/"):
                return True
        elif r.startswith("/"):
            if parts and parts[0] == r2:
                return True
        elif r2 in parts:
            return True
    return False


def list_files(repo):
    """Tracked + untracked-not-ignored files; nested repos are reported, not entered."""
    nested = []
    try:
        out = subprocess.run(["git", "-C", str(repo), "ls-files", "-co", "--exclude-standard"],
                             capture_output=True, text=True, check=True).stdout
        if subprocess.run(["git", "-C", str(repo), "rev-parse", "--show-toplevel"],
                          capture_output=True, text=True).stdout.strip() == str(repo.resolve()):
            files = [repo / f for f in out.splitlines()]
            for d in repo.rglob(".git"):
                if d.parent != repo:
                    nested.append(d.parent.relative_to(repo))
            return [f for f in files if f.is_file()], nested, True
    except (subprocess.CalledProcessError, FileNotFoundError):
        pass
    rules = ignore_rules(repo)
    files = []
    for root, dirs, names in os.walk(repo):
        root = Path(root)
        rel_root = root.relative_to(repo)
        if root != repo and (root / ".git").exists():
            nested.append(rel_root)
            dirs[:] = []
            continue
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS and not ignored(rel_root / d, rules)]
        for n in names:
            rel = rel_root / n
            if not ignored(rel, rules):
                files.append(root / n)
    return files, nested, False


def read(path):
    try:
        if path.suffix.lower() not in TEXT_EXT or path.stat().st_size > 512_000:
            return None
        return path.read_text(errors="replace")
    except OSError:
        return None


def section(title, lines, empty="none found"):
    print(f"\n## {title}\n")
    if lines:
        for line in lines:
            print(f"- {line}")
    else:
        print(f"- {empty}")


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("repo")
    ap.add_argument("--data-dir", help="private data dir to list (names only); default: any *_DATA_DIR env var the repo uses")
    args = ap.parse_args()
    repo = Path(args.repo).expanduser().resolve()
    if not repo.is_dir():
        sys.exit(f"scan: {repo} is not a directory")

    files, nested, is_git = list_files(repo)
    texts = {f: t for f in files if (t := read(f)) is not None}
    rel = lambda p: p.relative_to(repo).as_posix()

    print(f"# Role-agent scan: {repo.name}\n")
    print(f"{len(files)} files scanned ({'git: tracked + untracked, ignored excluded' if is_git else 'not a git repo: walked, simple .gitignore rules applied'}). Facts and flags only; judge each one.")

    # Entry file
    entry = repo / "AGENTS.md"
    lines = []
    if entry.exists():
        et = entry.read_text(errors="replace")
        n = et.count("\n")
        lines.append(f"`AGENTS.md`: {n} lines" + (" (over ~60: is it carrying content a mode should hold?)" if n > 60 else ""))
        for m in re.finditer(r"You are \*\*([^*]+)\*\*|named (?:in a nod to|after) ([^.,]+)", et):
            lines.append(f"persona/attribution: `{m.group(0)}` (does it change behaviour? if not, it only costs context)")
        for u in sorted(set(URL.findall(et))):
            lines.append(f"external URL in the always-loaded entry file: {u} (will the agent go and read it? distill into a local file instead)")
        m = re.search(r"^##[^\n]*[Rr]oute[^\n]*\n(.*?)(?=^## |\Z)", et, re.M | re.S)
        rows = [l for l in (m.group(1).splitlines() if m else []) if l.startswith("|") and not set(l) <= set("|- :")]
        lines.append(f"routes: {max(len(rows) - 1, 0)}" if m else "no Routes section: how does the agent find the right mode or script?")
    else:
        lines.append("no `AGENTS.md` at the root")
    for name in ("CLAUDE.md", "GEMINI.md"):
        p = repo / name
        if p.exists():
            t = p.read_text(errors="replace").strip()
            ok = t in ("@AGENTS.md", "@./AGENTS.md") or (len(t.splitlines()) == 1 and "AGENTS.md" in t)
            lines.append(f"`{name}`: " + ("one-line pointer to AGENTS.md" if ok else f"{len(t.splitlines())} lines, not a pointer (second copy of the rules?)"))
    section("Entry file", lines)

    # Hardcoded values
    abs_hits, url_hits = [], []
    for f, t in texts.items():
        for i, line in enumerate(t.splitlines(), 1):
            for m in ABS_PATH.findall(line):
                abs_hits.append(f"`{rel(f)}:{i}` {m}")
            if f.suffix in (".json", ".py", ".sh", "") and f.parent.name != "sample":
                for u in URL.findall(line):
                    if "${" not in line and not u.startswith(("https://github.com", "https://claude.ai")):
                        url_hits.append(f"`{rel(f)}:{i}` {u}")
    section("Absolute paths in repo files (use env vars or relative paths)", abs_hits[:40])
    section("Literal service URLs in config/scripts (env var candidates)", url_hits[:20])

    # Secrets in .mcp.json and settings
    sec = []
    for f in [repo / ".mcp.json"] + list((repo / ".claude").glob("settings*.json")):
        if not f.exists():
            continue
        try:
            data = json.loads(f.read_text())
        except json.JSONDecodeError as e:
            sec.append(f"`{rel(f)}`: invalid JSON ({e})")
            continue
        def walk(o, path=""):
            if isinstance(o, dict):
                for k, v in o.items():
                    if isinstance(v, str) and SECRET_KEY.search(k) and v and "${" not in v:
                        sec.append(f"`{rel(f)}` {path}{k}: literal value (secret in a file?)")
                    walk(v, f"{path}{k}.")
            elif isinstance(o, list):
                for v in o:
                    walk(v, path)
        walk(data)
    section("Secrets", sec)

    # Environment variables
    used = {}
    for f, t in texts.items():
        top = rel(f).split("/")[0]
        if top in SCRIPT_DIRS or any(rel(f).startswith(h) for h in HOOK_DIRS) or f.name == ".mcp.json":
            for pat in ENV_PATTERNS:
                for v in pat.findall(t):
                    if v not in COMMON_ENV and not v.startswith(("CLAUDE_", "BASH_")):
                        used.setdefault(v, set()).add(rel(f))
    readme = (repo / "README.md").read_text(errors="replace") if (repo / "README.md").exists() else ""
    entry_text = entry.read_text(errors="replace") if entry.exists() else ""
    env_lines = []
    for v in sorted(used):
        where = ", ".join(sorted(used[v])[:4])
        set_now = "set" if os.environ.get(v) else "unset here"
        doc = "documented in README" if v in readme else "NOT in README"
        env_lines.append(f"`{v}` ({set_now}; {doc}{'; named in AGENTS.md' if v in entry_text else ''}): {where}")
    section("Environment variables used by scripts, hooks and MCP config", env_lines)

    # Scripts and routing
    contracts = [f for f in files if f.name == "CONTEXT.md"]
    routed_text = entry_text + "".join(texts.get(c, "") for c in contracts)
    hook_files = [f for f in files if any(rel(f).startswith(h + "/") for h in HOOK_DIRS)]
    hook_text = "".join(texts.get(h, "") for h in hook_files)
    script_lines = []
    for d in SCRIPT_DIRS:
        for f in sorted((repo / d).glob("*")) if (repo / d).is_dir() else []:
            if f.is_file() and not f.name.startswith(".") and f.suffix not in (".pyc", ".md"):
                name = f"{d}/{f.name}"
                in_routes = name in routed_text or f.name in routed_text
                events = sorted({h.parent.name for h in hook_files if f.name in texts.get(h, "")})
                state = "routed" if in_routes else "UNROUTED (no route or mode names it: the agent may never use it)"
                if events:
                    state += f"; also run by hooks: {', '.join(events)}"
                script_lines.append(f"`{name}`: {state}")
    section("Scripts", script_lines)

    # Mode contracts
    mode_lines = []
    for c in contracts:
        t = texts.get(c, "")
        missing = [h for h in ("Inputs", "Process", "Outputs", "Check") if not re.search(rf"^##\s+{h}\b", t, re.M)]
        linked = rel(c) in entry_text or rel(c.parent) in entry_text
        mode_lines.append(f"`{rel(c)}`: " + (f"missing sections {missing}" if missing else "Inputs/Process/Outputs/Check present")
                          + ("" if linked else "; not linked from AGENTS.md"))
    section("Mode contracts (CONTEXT.md)", mode_lines)

    # Hooks
    hook_lines = []
    for h in sorted(hook_files):
        t = texts.get(h, "")
        note = ""
        if "systemMessage" in t and "additionalContext" not in t:
            note = " (messages the user only: the agent never sees this output; add additionalContext if the agent must act on it)"
        hook_lines.append(f"`{rel(h)}`{note}")
    for f in [repo / ".claude/settings.json", repo / ".claude/settings.local.json"]:
        if f.exists():
            try:
                hooks = json.loads(f.read_text()).get("hooks", {})
            except json.JSONDecodeError:
                hooks = {}
            for event, entries in hooks.items():
                hook_lines.append(f"`{rel(f)}` hook on {event}: {len(entries)} entr{'y' if len(entries) == 1 else 'ies'}")
    if hook_files and not any((repo / ".claude" / s).exists() and "hooks" in (repo / ".claude" / s).read_text() for s in ("settings.json", "settings.local.json")):
        hook_lines.append("hook files exist but no .claude/settings*.json wires them: a plugin or dispatcher must run them (is that in the README setup?)")
    if re.search(r"session (starts|start\b)", entry_text, re.I):
        hook_lines.append("AGENTS.md has a session-start instruction: the agent can't detect session start reliably; a SessionStart hook can")
    section("Hooks", hook_lines)

    # Settings
    set_lines = []
    for f in [repo / ".claude/settings.json", repo / ".claude/settings.local.json"]:
        if not f.exists():
            continue
        try:
            s = json.loads(f.read_text())
        except json.JSONDecodeError:
            continue
        both = set(s.get("enabledMcpjsonServers", [])) & set(s.get("disabledMcpjsonServers", []))
        if both:
            set_lines.append(f"`{rel(f)}`: MCP servers both enabled and disabled: {sorted(both)}")
        if "autoMemoryEnabled" in s:
            set_lines.append(f"`{rel(f)}`: autoMemoryEnabled={s['autoMemoryEnabled']}" + (" (local file: not shared with clones)" if "local" in f.name else ""))
    section("Settings", set_lines)

    # Privacy and layout
    lay = []
    gi = (repo / ".gitignore").read_text(errors="replace") if (repo / ".gitignore").exists() else ""
    for d in ("local", ".claude/settings.local.json"):
        if (repo / d).exists():
            lay.append(f"`{d}` " + ("is gitignored" if d.split("/")[-1] in gi else "exists but is NOT in .gitignore"))
    for n in nested:
        lay.append(f"nested repository `{n}/` (has its own .git: submodule, vendor, or drop .git before publishing)")
    lay.append("backlog: " + ("`TODO.md`" if (repo / "TODO.md").exists() else "no TODO.md (where do development tasks live?)"))
    section("Layout and privacy", lay)

    # Private data dir: names only
    data_dirs = []
    if args.data_dir:
        data_dirs.append(("--data-dir", Path(args.data_dir).expanduser()))
    else:
        for v in used:
            if v.endswith(("_DATA_DIR", "_DATA", "_HOME")) and os.environ.get(v):
                data_dirs.append((v, Path(os.environ[v])))
    dl = []
    for label, d in data_dirs:
        if d.is_dir():
            names = sorted(p.name + ("/" if p.is_dir() else "") for p in d.iterdir())
            dl.append(f"{label} = `{d}`: {', '.join(names) or '(empty)'}")
            dl.append("profile: " + ("present" if any(n.startswith("profile") for n in names) else "none (where do the user's goals and preferences live?)"))
        else:
            dl.append(f"{label} = `{d}`: missing")
    for f, t in texts.items():
        if rel(f).split("/")[0] not in SCRIPT_DIRS and not any(rel(f).startswith(h) for h in HOOK_DIRS):
            continue
        for i, line in enumerate(t.splitlines(), 1):
            if re.search(r"DATA_DIR|data dir", line, re.I) and re.search(r"\bonly\b|schema", line, re.I):
                dl.append(f"`{rel(f)}:{i}` may restrict what the data dir holds: does it still match where data should live?")
    section("Private data directory (names only)", dl, empty="no *_DATA_DIR variable set or given")


if __name__ == "__main__":
    main()
