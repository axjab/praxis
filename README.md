# Praxis

Praxis packages shared agent capabilities. Each skill lives in `skills/<name>/SKILL.md`.

## Claude Code

Add the marketplace and install Praxis. Choose **User** scope to use it across projects.

```text
/plugin marketplace add axjab/praxis
/plugin install praxis@axjab
```

To install individual skills, use either or both standalone entries.

```text
/plugin install tldr@axjab
/plugin install tutor@axjab
```

If you already added the marketplace, run `/plugin marketplace update axjab` to refresh its entries. Choose between the full bundle and standalone installs to avoid loading the same skill twice.

| Skill | Full bundle | Standalone |
| --- | --- | --- |
| Summarize a document | `/praxis:tldr path/to/document.md` | `/tldr:tldr path/to/document.md` |
| Start a codebase walkthrough | `/praxis:tutor on` | `/tutor:tutor on` |

For local development, launch `claude --plugin-dir /absolute/path/to/praxis`.

## OpenCode v2

Launch OpenCode from the Praxis root to use the included `opencode.json`. To use the skills from other working directories, add the absolute checkout path to the skills array in your user configuration. For a checkout at `/workspace/praxis`, the entry looks like this:

```json
{
  "skills": ["/workspace/praxis/skills"]
}
```

## Repository administration

Run `./scripts/repo-admin.py` from the checkout with Python 3. The menu shows which skills have standalone marketplace entries and can add missing entries to `.claude-plugin/marketplace.json`.
