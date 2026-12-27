# AGENTS.md

REPO_NAME: REPO_PURPOSE. Start with `just help`; it is the command center.

## Where things live

| Path | What |
|---|---|
| `README.md` | purpose and how to use this directory |
| `justfile` | the interface: every recipe, its settings and defaults |
| `tools/` | scripts behind recipes; logic lives here, recipes stay thin |
| `docs/manual-testing.md` | steps only a person can check |
| `tests/` | offline tests behind `just check`, when present |

## Routes

| If asked to | Read / run | Done when |
|---|---|---|
| understand or use this directory | `just help` | the requested command ran or was explained |
| add or change a command | `justfile`, its script in `tools/`, `README.md`, `AGENTS.md` | `just check` passes |
| change a screen | the UI code, then `just check` | the screen was checked in a real terminal |
| restructure the tree | this file and the directory's rules | the user approved the move; `just check` passes |

## Rules

- Use the `just` recipes; do not call scripts directly when a recipe exists.
- Keep the interface current in the same change: justfile header, help
  comment, README/AGENTS entry, script, test/check.
- `just check` is read-only: run it freely. Recipes that change a machine,
  publish or rewrite data are the owner's to run unless authorized.
- Never hand-edit generated files; regenerate them through their generator.
- Private settings live in `.env`, which git ignores; never commit secrets.
