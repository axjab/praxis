# Praxis

Praxis packages shared agent capabilities. Each skill lives in `skills/<name>/SKILL.md`.

## Claude Code

Add the marketplace and install Praxis. Choose **User** scope to use it across projects.

```text
/plugin marketplace add axjab/praxis
/plugin install praxis@axjab
```

If you previously installed the individual plugins, update the marketplace with `/plugin marketplace update axjab`, install Praxis, then uninstall the old `tldr@axjab` and `tutor@axjab` entries.

| Skill | Example |
| --- | --- |
| Summarize a document | `/praxis:tldr path/to/document.md` |
| Start a codebase walkthrough | `/praxis:tutor on` |

For local development, launch `claude --plugin-dir /absolute/path/to/praxis`.

## OpenCode v2

Launch OpenCode from the Praxis root to use the included `opencode.json`. To use the skills from other working directories, add the absolute checkout path to the skills array in your user configuration. For a checkout at `/workspace/praxis`, the entry looks like this:

```json
{
  "skills": ["/workspace/praxis/skills"]
}
```
