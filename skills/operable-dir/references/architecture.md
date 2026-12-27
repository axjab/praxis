# The tree is part of the interface

Operable directories are not only about adding a justfile. Think like an
architect: look at how the directory is organized, what each path promises, and
whether that shape makes the directory's workflows obvious or fighting them.
The agent is expected to question the current tree and suggest a better one
when it materially improves operability. Suggesting is part of the job;
silently rearranging is not.

## Contents

1. When to question the tree
2. What a better tree looks like
3. Proposing a restructure
4. Approval gate
5. Executing an approved move
6. Examples

## 1. When to question the tree

Inspect the tree after reading the purpose and existing interface. Consider a
restructure when one or more is true:

- **No obvious command center**: several unrelated scripts, Makefiles or
  entrypoints compete; a root justfile would be clearer.
- **Unclear component boundaries**: independent things share one flat folder
  and would be easier to install, check, edit or disable separately.
- **Repeated command surfaces**: many near-duplicate scripts or per-folder
  justfiles with no coordinator.
- **Source and generated output are mixed**: a generated README section,
  facts file or cache sits where editors/greps confuse it with source.
- **Data and code are tangled**: changing data risks touching implementation,
  or the generator cannot be found.
- **Dead or legacy directories block discovery**: old scripts/folders sit next
  to active ones and agents keep picking the wrong one (do not delete them
  without approval).
- **Paths fight the tools**: scripts assume a directory layout the repo's
  justfile or package manifest cannot express cleanly.

Do not propose a move for taste, symmetry, a personal naming preference or
because another repo does it differently. If the tree is already clear, say so
explicitly and leave it alone. Preserve the repository's deliberate deviations
(recorded in `CONTEXT.md` or `AGENTS.md`).

## 2. What a better tree looks like

Use the simplest pattern that fits the directory's purpose:

- **Single root justfile** for small tools, libraries, inventories and scripts.
  Keep existing source paths; add `tools/` or `scripts/` only for new logic.
- **Component shelf** when parts are independently installed/checked/edited:
  `<component>/justfile` per component, root justfile forwards/aggregates,
  discovery by justfile presence, workspace/support folders separate.
- **Data/catalog split**: source records where the repo already keeps them
  (e.g. `tools/*.toml`), derived data in a generated folder (`data/`), a clear
  generator/CLI (`cmd/` or `bin/`), and a root justfile with `add`/`list`/`tui`/
  `render`/`check`. Do not rename existing paths merely to match a favorite
  layout; only move when the current layout hides source vs generated or blocks
  a recipe.
- **Feature-oriented tree** in an app/library when modules are independent:
  each feature owns its code/tests, root justfile keeps build/test/run/release.
- **Workspace factory** alongside a component shelf: `_templates/`, `_tools/`,
  `docs/`, `tests/`, `tools/` are support, not components.

A good tree makes the root justfile short, keeps each file's purpose obvious
from its path, avoids a central registry when discovery works, and keeps
`just help` describing reality.

## 3. Proposing a restructure

Propose in the reply before changing anything. Use a compact format:

```
Proposed tree change
Purpose: <directory purpose in one line>
Why the current tree hurts operability: <specific friction>
Current -> Proposed:
  <current path> -> <proposed path> (reason)
  <unchanged path> (unchanged)
Moves: git mv old new; ...
References to update: justfile, README.md, AGENTS.md, docs/..., tests/..., CI/hooks
Checks: <what will prove nothing broke>
Rollback: git mv ... or git checkout -- <paths>
```

Include:

- the concrete current and proposed tree (a small fenced tree is enough);
- which paths move, rename, merge or split, and which stay unchanged;
- why the change improves operability (not aesthetics);
- every reference that must move with it (justfiles, imports, docs, scripts,
  tests, hooks, CI, state paths);
- parity and data safety: no data loss, generated files regenerated through
  their generator, existing commands still available through `just`;
- how to revert.

If the change is large, split it into safe steps, each leaving the directory
working. Do not mix a restructure with a feature recipe or a TUI change in the
same step unless the user asks; keep the diff reviewable.

## 4. Approval gate

**Wait for explicit user approval before renaming, moving, splitting or
merging directories/files just for operability.** The user's "make this repo
operable" authorizes the justfile and recipes; it does not authorize a tree
restructure. If you already proposed a tree change and the user did not approve
it, leave the paths alone and implement the interface in the current tree.

- Approval can be given in the same session ("yes, restructure", "do that").
- If the user rejects or ignores the proposal, record the decision and do not
  relitigate it; work within the existing tree.
- One approval covers the exact proposed moves; if you discover during
  execution that another move is needed, ask before adding it.
- Destructive deletion of unrelated/legacy files is always separate and needs
  explicit approval, even if a move was approved. Archiving or leaving legacy
  paths is safer.

## 5. Executing an approved move

After approval, do the migration completely in one coherent change:

1. Use `git mv` where the files are tracked, so history and rename detection
   stay intact; use `mv` only for untracked files.
2. Update every reference in the same change: justfiles and component
   discovery, `README.md`, `AGENTS.md`, docs, scripts, tests, CI, hooks, package
   manifests/imports, and any state/log path that points at the old location.
3. Keep existing commands working through `just`; if a command's path was
   public, keep a recipe alias or document the new path in the same change.
4. Do not hand-edit generated files; regenerate them through their tool.
5. Run the repository's checks (`just check` and relevant tests), plus a manual
   check of any moved screen or owner-only path.
6. Report the moves, the references updated and the check results. If any
   reference or generated artifact could not be updated, say so and stop before
   claiming completion.

If the directory is not under git, make a backup or work with the owner's
chosen mechanism before a move; never move files without a recoverable path.

## 6. Examples

### toolbox: keep the tree, wrap the CLI, add TUI where it fits

Current tree already has clear boundaries (`bin/tool`, `cmd/tool`, `tools/*.toml`,
`data/facts.json`, generated README, `AGENTS.md`). No move is needed; say so.
Add a root `justfile` wrapping the CLI and generated checks, and add a `tui`
recipe plus Go code in the existing module (`cmd/tui` or a subcommand). Do not
rename `tools/*.toml` or move generated data just to match another repo.

### a flat scripts directory: propose a component shelf

If a directory holds many independent scripts with no command center, propose:

```
Current: install.sh, check.sh, backup.sh, sync.sh, docs...
Proposed:
  justfile                  # root coordinator: help, install ., doctor ., check
  install/justfile          # install recipe + files
  backup/justfile           # backup recipe + files
  sync/justfile             # sync recipe + files
  docs/...
```

Only after approval move each concern into its component with its own justfile;
delete nothing old without explicit approval. The root justfile discovers
components by `justfile` presence, as in `config`.

### mixed generated/source data: separate classes

If generated files sit beside source records and editors/tests confuse them,
propose moving only the generated output to a clearly named folder (or keeping
it in place if its generator already owns it), update the generator and checks,
and regenerate. If the repo's rules say the generated path is fixed, keep it and
document the marker instead.
