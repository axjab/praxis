# AGENTS.md

REPO_NAME: REPO_PURPOSE. People clone it, run `just doctor`, and follow what it
says.

## Where things live

| Path | What |
|---|---|
| `README.md` | the goal, the decision, the status, and every command for the person who cloned it |
| `justfile` | the interface: every command, its settings and their defaults; `just` lists them |
| `tools/install.sh` | the script behind `install`: the parts, the picker, the parallel jobs |
| `tools/checks/` | the checks behind `doctor`, one script per card, printing check lines |
| `tools/check.sh` | the checks behind `check`: interface, scripts, UI and tests |
| `tools/update.sh` | the background `git fetch` every `just` command starts, and `update` |
| `tools/ui/` | the Go program behind every screen (Bubble Tea, Bubbles, Lip Gloss, Huh); `main.go` lists its commands |
| `tools/ui.sh` | runs it, building it into `.cache/bin/` when its sources changed |
| `tests/` | offline tests behind `just check` |
| `docs/` | longer material: research, guides, incidents; `docs/manual-testing.md` holds the steps only a person can test |

## Routes

| If asked to | Read | Done when |
|---|---|---|
| check this machine, or "why does X not work" | run `just doctor -plain` | the findings and their fixes are in the reply |
| add or change a command | `justfile`, the script behind it, `README.md` | `just check` passes |
| add or change a check | `tools/checks/`, `tools/ui/doctor.go` (the line format) | `just doctor` shows it, `just check` passes |
| change a screen | `tools/ui/`, then `just build` | `just check` passes, and the screen was looked at in a real terminal |
| install, update or change this machine | the recipe's script | the owner ran it (see Rules) |

## Rules

- Use the `just` recipes; do not call `tools/` scripts directly when a recipe
  exists.
- `doctor` and `check` only read (the first run may build the UI into
  `.cache/`): run them freely. Recipes that change the machine (`install`, and
  any other that writes outside this repo) are the owner's to run: give the
  exact command and wait.
- Keep the interface current in the same change: the justfile header, the
  recipe's help comment, the README's tables, and any doc that quotes the
  command. `just check` fails when one is missing.
- A job must never ask anything: questions happen before `ui run` starts the
  jobs, through `ui pick`, `ui confirm` or `ui input`, and each has a setting
  that answers it in advance.
- Every screen goes through `tools/ui` in the Charm palette. A new kind of
  screen is a new `ui` command, not a `read -p` in a script.
- Private settings live in `.env`, which git ignores. Never commit secrets,
  hostnames or personal paths.
