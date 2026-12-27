# Praxis

The repository root is the Claude Code plugin root for the full `praxis` bundle (`"source": "./"` in `.claude-plugin/marketplace.json`). Keep only the conventional directories that are in use, plus `skills/`. Place each new capability in its conventional directory. Add agent-specific adapters only when an integration needs one.

## Skills

Keep each skill in `skills/<name>/SKILL.md`. All integrations use that directory directly. Keep one copy of each skill and avoid symlinks.

In `.claude-plugin/marketplace.json`, standalone entries for `tldr`, `tutor`, `bash-style`, and `agent-architect` use their existing `skills/<name>/` directories as plugin roots. Each directory has a root `SKILL.md`, and the marketplace entry supplies the plugin name and the description shown in Discover. Use the skill's description for that listing. Use this pattern for future skills offered as standalone installs.

Run `./scripts/repo-admin.py` with Python 3 to compare the local skill inventory with the marketplace manifest. The menu shows the root bundle and each skill's standalone entry, and can add one or all missing entries. Review the resulting marketplace diff before committing.

TLDR uses Markdown headings so the client can apply its theme. Keep the relative filesystem modification age for local files separate from dates supplied by the document. Keep the age helper beside TLDR's `SKILL.md` so both marketplace install paths include it.

Agent Architect keeps its scan script, references and templates beside its `SKILL.md` so both marketplace install paths include them. Its `evals/` fixtures are small agent repositories with their own `.gitignore`, which hides some fixture files from git: stage those with `git add -f`. The fixtures' flaws are deliberate, so leave them unfixed.

## Hooks: drop-in, per project

Praxis ships a shared `hooks/dispatch.sh <Event>` and each project supplies executable scripts under `.agents/hook.d/<Event>/` or `.agents/hooks.d/<Event>/`. Claude Code registers events in `hooks/hooks.json`, and Codex loads the same file through its Claude plugin compatibility; OpenCode V2 maps events through `.opencode/plugins/praxis-hooks/server.js`. Register only events both Claude Code and Codex accept, since a Codex-only event key could break loading in Claude Code. Add a project script without editing any registration. A script receives event JSON on stdin and prints one JSON object or nothing on exit 0. Exit 2 stops dispatch and requests a block; see the README for the OpenCode mapping. The dispatcher requires `jq` when there are drop-ins to run. Track open issues in `hooks/KNOWN-ISSUES.md`.

A folder with `.agents/` marks an agent workspace root. On `SessionStart` (startup), the dispatcher emits a non-blocking hint when the session starts below one.

## Tests

Run the tests before committing: `python3 -m unittest discover -s tests`.
