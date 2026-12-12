# Praxis

The repository root is the Claude Code plugin root for the full `praxis` bundle (`"source": "./"` in `.claude-plugin/marketplace.json`). Keep only the conventional directories that are in use, plus `skills/`. Place each new capability in its conventional directory. Add agent-specific adapters only when an integration needs one.

## Skills

Keep each skill in `skills/<name>/SKILL.md`. All integrations use that directory directly. Keep one copy of each skill and avoid symlinks.

In `.claude-plugin/marketplace.json`, standalone entries for `tldr`, `tutor`, `bash-style`, and `agent-architect` use their existing `skills/<name>/` directories as plugin roots. Each directory has a root `SKILL.md`, and the marketplace entry supplies the plugin name and the description shown in Discover. Use the skill's description for that listing. Use this pattern for future skills offered as standalone installs.

Run `./scripts/repo-admin.py` with Python 3 to compare the local skill inventory with the marketplace manifest. The menu shows the root bundle and each skill's standalone entry, and can add one or all missing entries. Review the resulting marketplace diff before committing.

TLDR uses Markdown headings so the client can apply its theme. Keep the relative filesystem modification age for local files separate from dates supplied by the document. Keep the age helper beside TLDR's `SKILL.md` so both marketplace install paths include it.

Agent Architect keeps its scan script, references and templates beside its `SKILL.md` so both marketplace install paths include them. Its `evals/` fixtures are small agent repositories with their own `.gitignore`, which hides some fixture files from git: stage those with `git add -f`. The fixtures' flaws are deliberate, so leave them unfixed.

## Hooks: drop-in, per project

Praxis ships the mechanism only, never hooks. `hooks/hooks.json` lists the events that run `hooks/dispatch.sh <Event>` and is not edited to add a project hook. Each project brings its own hooks as executable scripts in `$CLAUDE_PROJECT_DIR/.agent/hook.d/<Event>/NN-name.sh` (the folder the session started in; the event's `cwd` if unset). A script follows Claude Code's hook contract: the event as JSON on stdin; exit 0, 2 (block, stderr to Claude) or other (error); on exit 0, one JSON object or nothing on stdout. The dispatcher's header holds the details. The dispatcher requires `jq`; without it, it exits 1 naming `jq` only when the event has drop-ins to run. Track open dispatcher problems in `hooks/KNOWN-ISSUES.md`, and remove an entry when it is fixed.

A folder with `.agent/` is an agent workspace root. On `SessionStart` (startup), the dispatcher hints, to the person only and without blocking, when the session started below one.

## Tests

Run the tests before committing: `python3 -m unittest discover -s tests`.
