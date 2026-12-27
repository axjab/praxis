# Making an existing directory operable

How to bring an existing directory to the operable-dir shape without breaking
what it does. The directory already has users, scripts, data and rules of its
own: preserve all of them unless the user explicitly changes them.

## Contents

1. Before changing anything
2. Think about the tree first
3. Milestones
4. From Make to just
5. Keeping what the directory already promises
6. Worked examples: outpost, toolbox

## 1. Before changing anything

- Run `scripts/audit.sh <dir>` and read the directory's own `AGENTS.md`,
  `README.md`, `CONTEXT.md` and rules files. A rule of the repo outranks this
  guide: if it says the README is generated or the owner's, regenerate it or
  propose text; if it says never touch master, work on its branch.
- State the directory's purpose in one line and list every existing command
  (Make targets, CLI subcommands, scripts, documented one-liners) with what
  each needs, changes and prints. This list is the parity check.
- Note generated files and their generators, data invariants, hooks, tests and
  CI that call the interface. They move with the interface when it changes.
- Check what the directory already does well. Do not replace a working CLI,
  library, generator or layout just to match another repo.

## 2. Think about the tree first

Before scaffolding, apply the architect pass in
[architecture.md](architecture.md):

- Is there already a clear place for the root justfile? Great; work in place.
- Would a tree change make this directory materially more operable (component
  shelf, separating source/generated/data, one command center)? Propose the
  current tree, proposed tree, reasons, moves, references and rollback, then
  **wait for the user's approval before moving or renaming anything for
  operability**.
- If the tree is fine or the user does not approve, leave paths alone. "Make
  this repo operable" authorizes the justfile and recipes, not a silent
  restructure.
- Never delete legacy or unrelated files as a side effect. Archive or leave
  them until the owner decides.

## 3. Milestones

Each milestone leaves the directory working and its checks passing, so a stop
between two leaves nothing broken.

1. **Minimal justfile.** Run
   `scripts/scaffold.sh <dir> <name> "<purpose>"` for the minimal starter
   (`--variant provisioning` only for a machine-setup repo), or create the
   justfile by hand beside what exists. Preserve existing files and generated
   regions; merge by hand rather than overwriting.
2. **Justfile at parity.** Every existing command that people rely on gets a
   recipe that delegates to the same script/CLI and preserves effects, output
   and exit statuses. A Makefile or old CLI may stay until this milestone
   passes; then update README, AGENTS, docs that quote the old command, tests
   and CI in the same change that removes it. For a data repo, wrap its CLI
   and add inferred recipes (`add`, `tui`, `render`, `check`, …) rather than
   deleting the CLI.
3. **Inferred high-value recipes.** Read [recipes.md](recipes.md), choose the
   few recipes central to this directory's purpose, and implement them one
   vertical slice at a time (recipe, help, header, implementation, docs,
   check/test, manual screen check).
4. **Checks and docs.** Add or adapt `just check`/tests if the repo lacks them,
   make it verify the interface and generated docs, and sync README/AGENTS
   without breaking generated sections or the repo's own rules.
5. **Screens when useful.** If browsing/selection/parallel work benefits, add
   a TUI (reuse the existing Go module/CLI if present; see [ui.md](ui.md)).
   Do not add a screen where a plain command suffices.
6. **Evolution.** Record remaining recipe candidates and tree ideas in the
   repo's roadmap/docs or reply. Keep the justfile current in future changes.

For repo conversion requests where the user asked for the work, proceed with
these milestones; the approval gate is specifically for moving/renaming the
tree for operability and for owner-only or destructive actions.

## 4. From Make to just

| Make | just |
|---|---|
| `.DEFAULT_GOAL := help` and hand-written `help` | `help` as the first recipe, listing recipes' own comments |
| `VAR ?= default` | `export VAR := env("VAR", "default")` |
| `override version := $(shell cat VERSION)` | `version := \`cat VERSION\`` |
| `make build forge` (goals as selectors) | `build image="":` with `just build forge`; empty means all |
| `make forge` (goal as short form) | a recipe `forge: (build "forge")` |
| `$(MAKE) --no-print-directory X` | `just --justfile {{ quote(justfile()) }} X` |
| `.PHONY: ...` | nothing: every recipe is phony |
| goal-typo guard (`$(error Unknown command)`) | nothing: just refuses unknown recipes |
| colour variables for `MAKE_TERMOUT` | colour comes from the UI layer |
| `make -n` dry run | `just --dry-run X` |
| shell lines with `\` continuations and `$$` | a script under `tools/` called with quoted arguments |
| `make help` checked by a test | interface check in `just check` |

CI that ran `make X` installs just first (`apt install just` on Debian runners,
or a pinned release with checksum) and runs `just X`.

## 5. Keeping what the directory already promises

- The same commands still work, by their new names, with the same effects,
  prerequisites and exit statuses. Messages tests or docs quote stay word for
  word unless both change together.
- Existing CLIs, data formats, generated files and paths stay unless a tree
  change is approved and migrated. Generated output stays generated; never
  hand-edit facts, README inventories or rendered files.
- Steps reserved for the owner (publishing, releasing, merging, anything on a
  live host or destructive to data) become recipes the agent never runs unless
  authorized; list them in `AGENTS.md` rules.
- State stays where it was: volumes, `~/.local/state` paths, cache folders. A
  move needs its own migration step and a line in the README.
- Nothing is deleted as a side effect. Old docs, legacy folders and archives
  stay until the owner decides; the plan lists them as open questions.
- Commit only when asked, on the branch the repo's rules name, after the
  checks pass.

## 6. Worked examples

### outpost (hunters-dream): Make to just with a provisioning UI

Today: two Debian images (outpost, forge) from one Dockerfile, a Makefile that
is declared the interface (`help build test push up down enter run`, image names
as selectors), `do/` scripts behind it, `tests/check.sh` that fails when a
command is missing from `make help` or the README, and owner rules (never
`make push`, never touch master, ask before `up`/`down` on a host with live
instances).

Plan:

- **just**: `build image=""`, `forge`/`outpost` as recipes calling build,
  `test image=""`, `push image=""` (owner's), `up image=""`, `enter
  image="forge"`, `run image="forge"`, `down`. Settings `ENGINE`,
  `AGENT_UID`, `AGENT_GID`, `RUNTIME`, `RECREATE` as `env()` defaults.
  `make wizard`, the Makefile's own proof of concept of an interactive menu,
  becomes the default behaviour of the UI: a bare `just up` on a terminal asks
  which images with `ui pick`.
- **jobs**: `build` of both images and smoke tests run through `ui run`, one job
  per image, each with its log.
- **doctor** cards: *This machine* (Linux amd64, Docker Engine, Compose v2,
  free disk, SSH public key, Kata if `RUNTIME=kata`); *Images* (image built
  locally, age against Dockerfile); *Demo* (containers up, ports free or ours,
  admin key file is a public key); *This repo* (updates, branch).
- **rules kept**: never `just push`; never modify or merge master; ask before
  `just up`/`just down` on a host with live instances; record validation in
  `docs/VALIDATION.md`.
- **tests**: `tests/check.sh`'s job moves to the interface check; smoke tests
  stay behind `just test`, and CI calls `just test`.

### toolbox: data repo + CLI + generated README + TUI

Today: `bin/tool` (Go CLI built into `local/`), `cmd/tool/`, one TOML entry per
tool in `tools/`, facts in `data/facts.json`, generated README inventory
between markers, `AGENTS.md` routes/rules, pre-commit runs `bin/tool check`.

Plan:

- **No tree restructure needed**: the existing layout is clear and its rules
  say facts/README are generated. Say so; do not move `tools/*.toml` to a new
  folder.
- **root justfile**: `help`, `add` (forwards one or more links/repos to
  `bin/tool add`), `find`, `list`, `tui`, `stars`, `scan`, `refresh`, `render`,
  `check`, `update`. `doctor` only if checking Go/`gh` auth/stale facts is
  useful, not as a gate.
- **TUI**: add `cmd/tui` (or a subcommand) in the existing Go module using
  Bubble Tea v2 + Bubbles table + textinput filter + help; reuse the inventory
  loader; filters for all/starred/saved; plain rows when not a TTY.
- **preserved**: `bin/tool` and its commands, TOML/facts schema, generated
  README markers (call `just render` / `bin/tool render`), `AGENTS.md` rules,
  pre-commit hook. `just check` calls `bin/tool check`.
- **verify**: `just add link1 link2 link3 ...` adds without duplicating;
  `just tui` browses all entries and starred/saved views in a real terminal;
  `just render` regenerates README; `just check` passes; commit only if asked.
