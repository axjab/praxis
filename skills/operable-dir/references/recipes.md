# Inferring the just interface

How to decide what a directory's justfile should do. The goal is not to fill a
template; it is to expose the handful of commands that make this directory
pleasant and reliable to operate, then let the interface grow with it.

## Contents

1. Read the signals
2. State the purpose
3. Inventory existing workflows and invariants
4. Build recipe candidates
5. Score and choose
6. Examples
7. The living interface

## 1. Read the signals

Read before writing. Each signal tells you something different:

| Signal | What it tells you |
|---|---|
| `README.md`, `AGENTS.md`, `CLAUDE.md`, `CONTEXT.md` | stated purpose, audience, rules, routes, generated sections |
| `justfile` / `Makefile` | existing command surface, parity requirements, naming style |
| `go.mod`, `package.json`, `pyproject.toml`, manifests | language, build/test/run commands, existing modules |
| `cmd/`, `bin/`, `tools/`, `scripts/` | existing CLI and implementation to wrap, not replace |
| `data/`, `*.toml`, `*.json`, database files | source records vs derived facts; generators and invariants |
| `tests/`, CI workflows, hooks | required checks, commands CI expects, commit gates |
| `docs/` | long-lived contracts, roadmap, incidents, manual tests |
| git history | recent direction, renamed paths, unfinished migrations |

Ask: what is source, what is generated, what is private, what changes the
machine, and what does the user actually repeat? Preserve all existing rules
and state paths.

## 2. State the purpose

Write one sentence that says what the directory exists to do and for whom.
Examples:

- **toolbox**: "Maintain an inventory of useful tools and repositories, capture
  new links quickly, and browse saved or starred links."
- **config**: "Manage personal host configuration as independently operable
  components, each installed, checked and removed by its own justfile."
- **bloodborne**: "Set up a game on friends' PCs, verify the machine is ready,
  and keep the setup current."
- **a Go library**: "Let people build, test, run examples and release a Go
  library."
- **an agent workspace**: "Hold one role agent's instructions, data and routes
  and expose its recurring setup and check workflows."

If the purpose is unclear, infer the most likely one from the files and state it
in your reply; do not use ambiguity as a reason to refuse.

## 3. Inventory existing workflows and invariants

List every command that already exists (CLI subcommands, Make targets, scripts,
documented one-liners) with what it needs, changes and prints. List invariants
too:

- generated files that must never be hand-edited (e.g. a README inventory
  between `BEGIN INVENTORY` / `END INVENTORY` markers);
- hooks/tests/CI that call a specific command;
- owner-only or destructive actions;
- repo rules in `AGENTS.md` (branch, commit, README ownership, no sudo);
- data layout and state paths that must stay stable.

This list is the parity checklist for anything you wrap or replace.

## 4. Build recipe candidates

Generate candidates with their job, not from a fixed template:

- **Entry**: `help` always.
- **Verify**: `check`, `test`, `lint`, `doctor` (only if state/prerequisites
  need diagnosing).
- **Build/run**: `build`, `run`, `dev`, `serve`, `examples`.
- **Change lifecycle**: `install`, `uninstall`, `update`, `pull`, `sync`.
- **Records/collection**: `add`, `set`, `rm`, `show`, `list`, `find`, `search`,
  `tui`/`browse`, `export`.
- **Generation/ingestion**: `render`, `index`, `stars`, `scan`, `import`,
  `refresh`.
- **Editing/operations**: `edit`, `open`, `daemon`.
- **Publishing**: `release`, `publish`, `push` (owner-only by default).

For each candidate ask:

1. Does the user do this more than once?
2. Is it the main purpose of this directory, or a nice-to-have?
3. Does an existing command already implement it? If yes, wrap it, don't rewrite.
4. Does it mutate a machine or data? Does it need confirmation or an explicit
   owner rule?
5. Does it benefit from a TUI (browsing/choosing/parallel status) or is plain
   output better?
6. Can it work non-interactively for agents and scripts?

## 5. Score and choose

Pick a small first set, ordered by:

1. **Central to the purpose** — for toolbox, `add` and `tui`/`list`; for config,
   `install`/`doctor`/`edit`; for a library, `build`/`test`.
2. **Frequency** — repeated daily workflows beat rare administrative ones.
3. **Existing implementation available** — wrapping is faster and safer.
4. **Discoverability** — the commands a newcomer needs first.
5. **Safety/owner-only** — expose them explicitly and document the rule.

Defer nice-to-haves and plan them in docs or the reply. A missing recipe is a
recommendation, not a failure. Avoid a recipe for a one-off or a synonym for an
existing command.

## 6. Examples

### toolbox: inventory and bookmarking

Existing CLI: `bin/tool` (`add`, `find`, `show`, `set`, `scan`, `stars`,
`refresh`, `render`, `check`). Data: `tools/*.toml`, `data/facts.json`
(generated facts), README inventory between markers (generated). Rules:
README inventory and facts are never hand-edited; commit only when asked;
`bin/tool check` must pass.

Inferred justfile (wrap the CLI, keep the data layout):

```just
# toolbox: inventory of useful tools and saved links
#
#   help      show this list
#   add       capture one or more links or repos
#   find      find saved entries by words or status
#   list      print saved entries as rows
#   tui       browse saved links and starred repos in a table
#   stars     import GitHub stars not yet captured
#   scan      show new trending repos
#   refresh   re-read GitHub facts for every repo
#   render    regenerate the README inventory
#   check     validate entries and the generated README
#   update    fast-forward this repo
#
# Settings: JOBS=N for parallel refresh where supported.

set shell := ["bash", "-euo", "pipefail", "-c"]

# Show this list
help:
    @just --justfile {{ quote(justfile()) }} --list --unsorted --no-aliases

# Capture one or more links or repos
[no-exit-message]
add *args:
    @bin/tool add {{ args }}

# Find saved entries
[no-exit-message]
find *words:
    @bin/tool find {{ words }}

# Regenerate the README inventory
[no-exit-message]
render:
    @bin/tool render

# Validate entries and the generated README
[no-exit-message]
check:
    @bin/tool check

# Fast-forward this repo
[no-exit-message]
update:
    @git pull --ff-only

# Browse saved links and starred repos
[no-exit-message]
tui *args:
    @go run ./cmd/tui {{ args }}
```

The actual implementation adds the `cmd/tui` Bubble Tea table (or an existing
Go subcommand) reading `tools/*.toml` + `data/facts.json` through the existing
inventory package, with filters for all/starred/spotted and plain output when
not on a TTY. `just add link1 link2 link3 ...` forwards all targets to the
existing CLI; it does not reimplement capture. `render` and `check` call the
generator/validator; the README markers stay intact. `doctor` is optional here:
add it only if checking Go, `gh` auth or stale facts is genuinely useful.

### config: component shelf

Root justfile forwards to components; a directory becomes a component by having
its own `justfile`, no registry. Root recipes: `help`, `pull`, `push`, `sync`,
`install [dir|.]`, `uninstall`, `doctor`, `edit`, `add`, `rm`, `build`.
Components define only what they need (`install`, `uninstall`, `doctor`, `edit`,
`pull`, `sync`, `packages`, `first`). Discovery uses `*/justfile`; `.` aggregates
components implementing the requested recipe in parallel; bare `pull`/`install`
opens a picker when a terminal exists. Deliberate deviations live in `CONTEXT.md`.

### bloodborne: machine provisioner

Single-purpose repo; justfile exposes `help`, `doctor`, `install`, `update`,
`check`, `build`, plus run/launch recipes. `doctor` runs read-only checks in
`tools/checks/` and prints a Charm UI report; `install` asks parts first, then
runs jobs in parallel with logs; `tools/ui/` holds the Go UI. See the
provisioning variant in [standard.md](standard.md#9-variant-machine-provisioning)
and the starter in `assets/templates/provisioning/`.

### Go library

`help`, `build`, `test`, `lint`, `run example="..."`, `update` (fast-forward),
`release` (owner-only). No `install`/`doctor` unless the library ships an
installer or has external service prerequisites. Keep `go test ./...` parity.

## 7. The living interface

The justfile is part of the directory's product surface:

- **Add**: every new recurring workflow gets a recipe, help comment, header
  line, implementation, README/AGENTS entry, check/test, and manual test if it
  draws a screen.
- **Rename**: when a recipe's meaning changes, rename it in the same change and
  update every reference (docs, CI, hooks, tests, scripts).
- **Remove**: when a workflow is obsolete, remove the recipe and every reference
  to it; leave no dead help line.
- **Check drift**: when the repo has a `check`, make it verify that the header
  lists every recipe, help comments exist, docs don't name missing recipes, and
  generated docs are current. Run `just check` after each interface change.
- **Keep parity**: while migrating from Make or another CLI, keep the existing
  commands working until the justfile covers them; then update README, AGENTS,
  CI and tests in the same change.
