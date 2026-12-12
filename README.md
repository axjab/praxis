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

Praxis brings the mechanism; each project brings its hooks. Each event registered in `hooks/hooks.json` runs `hooks/dispatch.sh`, which runs the executable scripts in the project's `.agent/hook.d/<Event>/`, in name order. The project is the folder the session started in (`$CLAUDE_PROJECT_DIR`), so the hooks keep working while Claude works in a subfolder, and a project without `.agent/hook.d/` runs none.

```text
<project>/.agent/hook.d/
├─ SessionStart/10-hello.sh
└─ PreToolUse/10-guard.sh
```

Add a hook by dropping a script in; nothing else changes. Remove it, or `chmod -x` it, to turn it off.

The dispatcher needs [`jq`](https://jqlang.org). Without it, a project with drop-ins gets an error naming `jq`, and a project without them is unaffected. Open problems are listed in `hooks/KNOWN-ISSUES.md`.

**The convention:** a folder with `.agent/` is an agent workspace root. Start Claude Code below one (in a folder without its own `.agent/`) and you get a one-line hint, once, at startup, after an empty line:

```text
⚠️ .agent/ found 1 level up at /workspace (hooks: SessionStart). Is this intentional?
```

It never blocks, since starting lower down is often intentional. Claude doesn't get it, so it won't repeat it. `$HOME` is never treated as a workspace root.

## OpenCode v2

Launch OpenCode from the Praxis root to use the included `opencode.json`. To use the skills from other working directories, add the absolute checkout path to the skills array in your user configuration. For a checkout at `/workspace/praxis`, the entry looks like this:

```json
{
  "skills": ["/workspace/praxis/skills"]
}
```

## Tests

Run `python3 -m unittest discover -s tests` from the checkout. Skills with model-run test cases keep them in `skills/<name>/evals/`, in the layout `claude plugin eval` reads; run them from the skill directory with `claude plugin eval . --scaffold`.

## Repository administration

Run `./scripts/repo-admin.py` from the checkout with Python 3. The menu shows which skills have standalone marketplace entries and can add missing entries to `.claude-plugin/marketplace.json`.
