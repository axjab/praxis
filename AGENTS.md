# Praxis

Keep each skill in `skills/<name>/SKILL.md`. All integrations use that directory directly. Keep one copy of each skill and avoid symlinks.

The repository root is the Claude Code plugin root for the full `praxis` bundle. In `.claude-plugin/marketplace.json`, standalone entries for `tldr` and `tutor` use their existing `skills/<name>/` directories as plugin roots. Each directory has a root `SKILL.md`, and the marketplace entry supplies the plugin name and the description shown in Discover. Use the skill's description for that listing. Use this pattern for future skills offered as standalone installs.

Place each new capability in its conventional directory. Add agent-specific adapters only when an integration needs one.

Run `./scripts/repo-admin.py` with Python 3 to compare the local skill inventory with the marketplace manifest. The menu shows the root bundle and each skill's standalone entry, and can add one or all missing entries. Review the resulting marketplace diff before committing.

TLDR uses Markdown headings so the client can apply its theme. Keep the relative filesystem modification age for local files separate from dates supplied by the document. Keep the age helper beside TLDR's `SKILL.md` so both marketplace install paths include it.
