# The operable-dir contract

What makes a directory operable, and why. The model was drawn from
`axjab/bloodborne` (a single-purpose machine setup), `axjab/config` (a shelf of
independently operable components), `axjab/security`, and inventory-style
directories such as `toolbox` (data + CLI + generated docs + TUI). Those are
examples of patterns, not a mandatory template.

## Contents

1. What makes a directory operable
2. The justfile contract
3. Choosing recipes
4. Checks, tests and docs
5. Output, questions, jobs and safety
6. README, AGENTS.md and docs
7. Directory tree patterns
8. Screens and TUIs
9. Variant: machine provisioning
10. Variant: component shelf
11. Anti-patterns

## 1. What makes a directory operable

An operable directory has one obvious command surface, a living `justfile`, and
enough documentation and checks that a person or agent can act without reading
all the implementation first.

It applies to any directory with recurring work: host configuration, game and
app setups, inventories and bookmark catalogs, data repos, libraries, CLIs,
knowledge workspaces and agent homes. There is no exclusion list. A directory
with an existing CLI, generated README or data files is a normal case: keep the
implementation, put `just` in front of it, and preserve its invariants.

Operability is about:

- **Discoverability**: `just` and `just help` show what the directory can do.
- **Fit**: the recipes match what this directory is actually for.
- **Continuity**: the justfile evolves with the directory and docs/checks move
  with it.
- **Safety**: read-only commands stay read-only; mutating commands are explicit;
  generated files are regenerated, not hand-edited.

## 2. The justfile contract

The root `justfile` is the directory's command center:

1. **Header comment.** One line saying what the directory is for, then every
   recipe with one line each (the header is the map people read first).
   A bare `just` and `just help` should list the same recipes.
2. **Settings.** Use `set shell := ["bash", "-euo", "pipefail", "-c"]` when
   recipes call shell commands. Use `set dotenv-load` only when the directory
   has an ignored `.env`; use explicit `env()` defaults for settings people may
   override, with a comment when the value is not obvious.
3. **Recipes are thin.** A recipe validates arguments and delegates to a script
   under `tools/`/`scripts/`, an existing binary such as `bin/tool`, a component
   `justfile`, or a Go TUI. Bodies longer than a short command belong in a
   script that can be tested alone.
4. **Recipe help.** A comment above the recipe is the help text. Keep it short
   and specific; use `[no-exit-message]` when the delegated script's error is
   the message the user should see.
5. **Arguments and selectors.** Use explicit arguments or selectors instead of
   `read -p` menus. Accept multiple targets when that is the natural workflow
   (`just add link1 link2 link3 ...`), and accept a selector to narrow an
   aggregate (`just install helix`, `just sync .`).
6. **Help stays first.** The first recipe is `help`, so a bare `just` works.
   Unknown recipes already fail loudly in just.
7. **No dead scaffolding.** Add only recipes this directory uses. Keep the
   comments honest: a placeholder recipe says it is planned and exits non-zero.

The justfile is the documented interface even when the implementation lives
elsewhere. It is not required to replace an existing CLI or Makefile immediately;
it must cover their working commands before they are removed.

## 3. Choosing recipes

Only `help` is mandatory. Infer the rest from the directory's purpose, its
existing commands and repeated workflows. The full inference procedure and
archetype examples are in [recipes.md](recipes.md).

Common vocabulary, used only when it fits:

| Recipe | Use when |
|---|---|
| `help` | Always. Lists recipes and explains settings. |
| `check` | The directory has validation, tests, lint or invariants to run. |
| `build` | There is something to compile or package. |
| `test` | Tests deserve their own verb separate from repo checks. |
| `update` / `pull` | The directory tracks upstream; fast-forward only. |
| `install` / `uninstall` | The directory changes a machine or user environment. |
| `doctor` | External prerequisites or live state can be unhealthy; read-only. |
| `add` / `set` / `rm` | The directory manages records or entries. |
| `list` / `find` / `show` | The directory is a collection people query. |
| `tui` / `browse` | A navigable screen over records or options helps. |
| `render` / `index` | Derived docs/data are generated from source files. |
| `sync` / `stars` / `refresh` | Data is imported or synchronized with an upstream. |
| `release` / `publish` | Outside-the-machine actions, owner-only by default. |
| `edit` / `sync` / component verbs | A component shelf manages independent parts. |

When a directory already has commands, delegate to them first. Do not duplicate
logic in a recipe just to have a recipe.

## 4. Checks, tests and docs

`just check` is the directory's own verification when it has one:

- The justfile header lists every recipe; every recipe has a help comment.
- README and AGENTS.md name the recipes people use (or the generator emits the
  command section from the same source).
- Shell scripts are syntax-checked (and shellcheck where available); Go code is
  formatted and tested; offline tests pass.
- Generated files match their sources or regenerate cleanly. A README inventory
  generated by `tool render` is never hand-edited; `just check` calls the
  generator's check or regenerates to a temp file and compares.
- No stale docs name a removed recipe.

Keep checks offline and safe by default. A check must not install packages,
modify user data or call the network unless the directory's own contract says
so and the recipe is explicit. Do not weaken a test to make it pass.

## 5. Output, questions, jobs and safety

- **Non-interactive first.** Commands that accept arguments should work without
  a terminal so agents, scripts and cron can call them. When a choice truly
  needs a person, ask through a TUI/UI prompt and exit 2 with the answer setting
  named when no terminal is available.
- **Read-only means read-only.** `audit`, `doctor`, `check`, `list`, `tui` (when
  browsing) and `help` change nothing. `doctor` and `check` never run an update
  check or a network fetch. A first UI build may write a cache directory only.
- **Mutating commands are explicit.** Recipes that install, delete, publish or
  rewrite data say so in their name/help and confirm owner-only actions. Keep
  existing state paths and data locations unless a migration is approved.
- **Preserve existing tools.** Wrapping `bin/tool`, `make`, a component justfile
  or a Go subcommand is preferred over rewriting it. Their behavior, messages
  and exit statuses are parity requirements.
- **Long work can run in parallel** when independent, with bounded jobs and a
  log per job where the variant needs it. Do not add concurrency to a simple
  data command.
- **Private data stays private.** Optional `.env` and cache folders are ignored
  when the directory uses them; reports shorten home paths; secrets are never
  printed or committed. A data repo with no secrets does not need `.env`.
- **Generated output is regenerated.** Never hand-edit `data/facts.json`, a
  generated README section or another derived artifact. Add or fix the generator
  and call it through a recipe.

## 6. README, AGENTS.md and docs

Fit the directory's existing conventions rather than overwriting them:

- **README.md** tells a person what the directory is for and how to use it.
  Add or link the command list; keep generated sections generated. For new
  directories, include a one-line purpose, the command table, and how to run the
  checks. A non-developer-friendly setup repo may also have Goal/Decision/Status
  and "Check your machine"; a library or inventory does not need that shape.
- **AGENTS.md** is a router: what the directory is, where things live, routes
  for common requests, and rules. Keep it short and point to the justfile first.
  Existing `AGENTS.md` rules stay word for word unless the user approves a
  change.
- **CLAUDE.md / GEMINI.md** may be a single pointer to `AGENTS.md` where the
  directory uses them.
- **docs/** holds longer research, history, incidents, roadmap and manual tests.
  `docs/manual-testing.md` lists steps only a person can check, especially for
  interactive screens and owner-only actions.
- If a command is documented, the recipe must exist; if a recipe exists, it
  must be discoverable from `just help` and the README/AGENTS route.

## 7. Directory tree patterns

The tree is part of the interface. Choose the simplest pattern that fits and
propose a restructure only when it clearly improves operability
([architecture.md](architecture.md)):

- **Flat/single-purpose directory**: root `justfile`, scripts in `tools/`,
  optional `cmd/`, `tests/`, `docs/`. Good for a library, CLI or small tool.
- **Data/catalog directory**: source records in `tools/` or `entries/`, derived
  data in `data/`, generator/CLI in `cmd/` or `bin/`, root `justfile` with
  `add`, `list`/`tui`, `render`, `check`. Keep existing paths such as toolbox's
  `tools/*.toml` and `data/facts.json`; do not rename for taste.
- **Component shelf** (`config` style): immediate child directories with their
  own `justfile` are components; root justfile forwards one component or
  discovers an aggregate; no central manifest; workspace support folders
  (`docs/`, `tests/`, `tools/`, `_templates/`) are not components.
- **Provisioning repo** (`bloodborne` style): root justfile, `tools/` scripts,
  `tools/checks/`, optional `tools/ui/`, `docs/`, `tests/`. `doctor` and
  `install` are central because the job is setting up machines.
- **Agent home / knowledge workspace**: compose with `agent-architect` or
  `icm-architect`; the justfile exposes setup, check, index/render and any
  recurring workflow without hiding the workspace's own routes.

## 8. Screens and TUIs

A screen is optional; add one when interactive browsing, selection or progress
watching makes the directory more usable. Examples: a filterable table of saved
links and starred repos, a picker of components to install, a doctor view with
cards, a parallel install status.

Reuse the existing Go module/CLI when present; when starting fresh, use Charm v2
(Bubble Tea, Bubbles, Lip Gloss, Huh) and the polish rules in [ui.md](ui.md).
Non-TTY behavior is part of the recipe: print plain rows/lines, or exit 2 with
the setting that answers the question. No screen is a reason to fail an audit.

## 9. Variant: machine provisioning

For directories whose job is to bring a machine to a working state and keep it
there (bloodborne, security, syncthing):

- Standard recipes: `help`, read-only `doctor` with one card per area and a
  verdict, `install [part...]`, `update`, `check`, `build`.
- `doctor` prints check lines (`ok:`, `info:`, `warn:`, `fail: ... -- advice`)
  from `tools/checks/`; exit 0 ready, 1 something to fix.
- Questions happen before jobs (`ui pick`/`choose`/`confirm`/`input`), with an
  answer in advance (`<REPO>_YES=1` or arguments); jobs run with stdin closed.
- `tools/ui.sh` builds the shared Go UI when sources change; `tools/ui/` holds
  the Charm v2 program. Commit `bin/ui` only if users may lack a suitable Go.
- Debian/Arch package handling, `sudo -v` once, `~/.local/state/<repo>/` state,
  `.env` for private settings and `.cache/` for the built UI are appropriate for
  this variant, not universal requirements.
- `scripts/scaffold.sh <dir> <name> "<purpose>" --variant provisioning` copies
  the full starter from `assets/templates/provisioning/`. Its templates pass
  their own `just check`; extend them instead of writing a new UI from scratch.

## 10. Variant: component shelf

For directories managing many independent things (`config`: helix, bash, niri):

- Each component is an immediate child with its own `justfile`, header and
  lifecycle recipes only as needed (`install`, `uninstall`, `doctor`, `edit`,
  `pull`/`sync`).
- The root justfile forwards one component or discovers an aggregate:
  `just install helix` runs `helix/justfile`; `just install .` runs every
  folder that has one, in parallel where useful.
- A folder becomes a component by having a `justfile`; no central registry.
  Workspace/support directories are not components.
- Component `doctor` prints check lines so the root shows one card per component.
- Record deliberate deviations from a generic layout in the repository's own
  `CONTEXT.md` so nobody "fixes" them later.

## 11. Anti-patterns

- Refusing a directory because it is an inventory, data repo or already has a CLI.
- Copying a full provisioning scaffold (doctor/install/UI) into every repo.
- Replacing a working CLI instead of wrapping it.
- Hand-editing generated README sections or facts files.
- Hand-writing a friend-facing README template over a repo's generated docs.
- Adding a TUI when a plain CLI command or table output is enough, or failing
  an audit because no TUI exists.
- Renaming or moving directories without approval, or as a side effect of an
  unrelated recipe.
- Letting the justfile drift from its header, README, AGENTS routes or checks.
- Treating one-time shell one-liners as permanent just recipes, or keeping
  dead recipes because they were in a template.
