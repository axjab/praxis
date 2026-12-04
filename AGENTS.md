# Praxis

Keep each skill in `skills/<name>/SKILL.md`. All integrations use that directory directly. Keep one copy of each skill and avoid symlinks.

The repository root is the Claude Code plugin root for the full `praxis` bundle. In `.claude-plugin/marketplace.json`, standalone entries for `tldr` and `tutor` use their existing `skills/<name>/` directories as plugin roots. Each directory has a root `SKILL.md`, and the marketplace entry supplies the plugin name. Use this pattern for future skills offered as standalone installs.

Place each new capability in its conventional directory. Add agent-specific adapters only when an integration needs one.
