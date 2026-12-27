---
name: operable-dir
description: Turn any directory or repository into an operable one centered on a living justfile interface. Use for any repo or folder the user wants made operable, given a justfile, standardized like bloodborne or config, audited, or converted from Make or an existing CLI, including inventories, bookmark catalogs, data repos, host configs, game setups, and component shelves. Inspect the directory, infer its purpose, propose or restructure the tree when that improves operability, infer the most useful `just` recipes, and add a polished Charm TUI with Bubble Tea, Bubbles, Lip Gloss or Huh when interactive browsing, selection, tables or long jobs help. Keep the interface evolving with the directory in every change.
---

# Operable directory

An operable directory has one command center: its root `justfile`. A person or
agent runs `just` to see what the directory can do, runs the few recipes that
matter for its purpose, and never has to remember a pile of script paths or
flags. The `justfile` is allowed to call an existing CLI, scripts, Makefile
targets, component justfiles or a Go TUI behind the scenes; it is the front
door, not a replacement for working implementation.

This skill applies to any directory with recurring workflows, not only machine
provisioning. Inventories, bookmark lists, data repos, libraries, apps, host
configs, game installers, knowledge workspaces and agent workspaces all qualify.
Read [references/standard.md](references/standard.md) for the contract and
[references/recipes.md](references/recipes.md) for how to infer the right
recipes.

## The core contract

- **The directory root has a `justfile`.** `just` and `just help` work. `help`
  is the first recipe and lists every recipe with one line each in the justfile
  header. A bare `just` is the quickest way to learn the directory.
- **Recipes are thin and named for what a person wants.** Put logic in
  `tools/`, `cmd/`, `scripts/` or an existing CLI; the recipe validates and
  delegates. Keep names as verb phrases (`add`, `find`, `tui`, `doctor`,
  `install`, `render`, `check`, `update`).
- **Documented workflows go through `just`.** README, `AGENTS.md`, docs, CI
  and handoff notes name the `just` recipe, not the script behind it. Existing
  tools and their own help may remain, but `just` is the documented entrypoint.
- **The interface is inferred, not templated.** Only `help` is universal.
  Add `check` when there is something to validate, `build` when there is
  something to build, `update` when the directory tracks upstream, `install`
  and `doctor` when machines or external state are involved, `add` and `tui`
  when the directory is a collection, and so on. Do not scaffold dead recipes
  just to match a checklist.
- **The interface keeps evolving with the directory.** A workflow done twice
  earns a recipe; a recipe nobody uses is removed. Each interface change lands
  in the same change as its help comment, header line, implementation, docs,
  check or test, and manual verification for screens. `just check` should
  catch drift between the justfile, its header, and what the docs promise.
- **Preserve what the directory already is.** Keep its data, generated files,
  rules, hooks and working tools. Never hand-edit a generated README section
  or facts file; regenerate it through its generator (`just render`). Audit is
  read-only; recipes that change a machine or user data are explicit and
  owner-aware.

## Think like an architect, not a form-filler

Before adding recipes, understand the directory and question its tree. A
better layout can make a directory dramatically more operable: one obvious
command center, isolated components with their own justfiles, source separate
from generated output, data separate from code, and no duplicated entrypoints.
Some repositories need only a root justfile; others are clearer as a component
shelf or a feature-oriented tree.

When the current tree fights the directory's purpose, propose a concrete
change and **wait for the user's approval before renaming or moving anything just
for operability**. Show the current tree, the proposed tree, why it is more
operable, what moves, which references/scripts/tests/docs must change, and how
to roll back. Approved moves are allowed and should be applied completely in
one change; unapproved or stylistic churn is not. If the tree is already fine,
say so and leave it alone. See
[references/architecture.md](references/architecture.md) for the proposal
format and safe move checklist.

## How to infer the interface

Do this before writing a justfile or a recipe:

1. **Read the directory.** Read `README.md`, `AGENTS.md`/`CLAUDE.md`/`CONTEXT.md`,
   manifests (`go.mod`, `package.json`, `pyproject.toml`), an existing Makefile
   or justfile, scripts, `cmd/`, `tools/`, `data/`, tests and recent history.
   Identify what the directory is for, who acts in it, what is source vs
   generated vs data, and what already works.
2. **State the purpose in one line.** Example: "Maintain an inventory of useful
   tools and repositories, capture new links quickly, and browse saved or
   starred links."
3. **List existing workflows and invariants.** Example from toolbox: `bin/tool`
   already supports `add`, `find`, `show`, `set`, `stars`, `scan`, `refresh`,
   `render` and `check`; entries are TOML; `data/facts.json` and the README
   inventory are generated; commits run `bin/tool check`.
4. **Choose the recipes that make the biggest difference.** Use the archetype
   table and selection questions in
   [references/recipes.md](references/recipes.md). Prefer wrapping existing
   commands over rewriting them. For a collection, `add <one or more links>`
   and a navigable `tui`/`browse` table usually matter more than `install` or
   `doctor`.
5. **Add one vertical slice at a time.** Recipe, help comment, header line,
   delegate script/command, README/AGENTS row, check/test, and terminal check
   for any screen. Run `just help` and `just check` before calling it done.

Never refuse a directory because it is "data" or "already has a CLI". A data
repo's justfile wraps its CLI and regeneration commands; an existing app or
library keeps its implementation and exposes build/test/run/release through
just. Other skills compose with this one rather than excluding it.

## Screens and the TUI

Add a terminal screen when people browse records, choose among options, or
watch long work. For a collection or inventory, a searchable Bubble Tea table
over the data is often the highest-value recipe. Reuse the repository's
existing Go module and CLI when one exists (`cmd/tui` or a new command beside
`cmd/tool`); do not create a second unrelated tool. When starting fresh, the
house look is Charm v2 (Bubble Tea, Bubbles, Lip Gloss, Huh) as described in
[references/ui.md](references/ui.md).

Every screen also works when piped or run by an agent: print plain rows or
lines, and exit 2 when an interactive choice cannot be asked. Look at a new
screen in a real terminal before calling it done.

## Modes

### Audit: how far is this directory from operable?

1. Run `bash scripts/audit.sh <dir>`: adaptive check lines grouped by area,
   read-only.
2. Read the directory's own docs and rules for what a script cannot judge:
   inferred purpose, existing interface parity, generated-data invariants,
   rule conflicts, tree opportunities and screen polish.
3. Reply with a ranked table (gap, why it matters, fix), the directory's own
   rules to preserve, any tree proposal for approval, and the smallest useful
   next recipes. Change nothing.

### Make operable: new directory or existing one

1. Infer the purpose and recipe candidates as above.
2. If a tree change would materially help, propose it first and wait for
   approval; otherwise proceed in place.
3. Create a minimal root `justfile` (`scripts/scaffold.sh <dir> <name>
   "<purpose>"` creates the minimal starter; add `--variant provisioning` only
   when the directory is a machine setup like bloodborne). Add the high-value
   recipes first, delegating to existing code.
4. Keep parity with existing commands and interfaces while adding just. Only
   remove an old interface after the justfile covers it and README, AGENTS,
   docs, tests and CI move in the same change.
5. Finish with `just help`, `just check` (or the directory's existing checks),
   and a manual check for every screen or owner-only recipe.

### Extend: one recipe, check or screen

Read the justfile and the directory's rules. Determine whether the workflow is
new, renamed or obsolete; update the justfile, header, help comment,
implementation, docs/AGENTS, check/test and manual test together. Remove stale
references. Done when the directory's checks pass and `just help` tells the
truth.

### Restructure: propose a better tree

Use the architect pass. Propose only when it improves operability, give a
concrete migration plan, wait for approval, then move with `git mv` where
possible and update every reference in one change. Never move files silently as
a side effect of adding recipes.

## Working rules

- `scripts/audit.sh` and `just doctor`/`just check` when present are read-only
  (a first UI build may write `.cache/`): run them freely. Recipes that change a
  machine, publish, delete or rewrite user data are the owner's to run unless
  explicitly authorized.
- A repository's own rules outrank this skill. Preserve its wording and
  conventions, and say where this guide differs.
- Commit only when asked, on the branch the repository's rules name.
- After work, give the user concrete commands to test by hand and what they
  should see, especially for interactive screens.

## Bundled files

| File | Use |
|---|---|
| [references/standard.md](references/standard.md) | the operable-dir contract: justfile, recipes, checks, docs, safety, variants |
| [references/recipes.md](references/recipes.md) | inferring purpose and selecting recipes by directory archetype, with examples |
| [references/architecture.md](references/architecture.md) | thinking about the tree, proposing restructures, approval gate, safe moves |
| [references/ui.md](references/ui.md) | screens and TUIs: polish bar, Charm v2, table browser, concurrency, output rules |
| [references/adopt.md](references/adopt.md) | converting an existing directory while keeping its promises; Make to just; examples |
| `scripts/audit.sh DIR` | adaptive read-only conformance audit |
| `scripts/scaffold.sh DIR NAME ["PURPOSE"] [--variant provisioning]` | minimal starter by default; full provisioning variant on request |
| `scripts/charm-pins.sh [GO_VERSION]` | newest Charm v2 releases a Go version can build |
| `assets/templates/minimal/` | minimal justfile-centered starter |
| `assets/templates/provisioning/` | optional machine-provisioning starter (bloodborne/config shape) |

## Related skills

bash-style for every script; agent-architect and icm-architect when the
directory is also an agent home or knowledge workspace; bubbletea-designer for
choosing TUI components; skill-creator when changing this skill itself.
