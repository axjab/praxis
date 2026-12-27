# Adopting the standard in an existing repo

How to bring a working repo to the standard without breaking what it does.
The repo already has users, scripts that work, and rules of its own: the
change must keep all three.

## Contents

1. Before changing anything
2. Milestones
3. From Make to just
4. Keeping what the repo already promises
5. Worked example: outpost (hunters-dream)

## 1. Before changing anything

- Run `scripts/audit.sh <repo>` and read the repo's own AGENTS.md, README
  and rules files. A rule of the repo outranks this standard: if it says the
  README is the owner's, propose README text instead of editing it; if it
  says never touch master, work on its branch.
- List every command the repo has today (Make targets, scripts people run,
  documented one-liners), with what each needs and prints. This list is the
  parity check for later.
- Note what the tests and CI call (`make test` in a workflow, a test that
  greps `make help`). They move with the interface.
- Show the plan (the milestones below, filled in for this repo) and wait for
  a yes before the first edit.

## 2. Milestones

Each one ends with the repo working and its checks passing, so a stop
between two of them leaves nothing broken.

1. **Scaffold beside what exists.** `scripts/scaffold.sh <repo> <name>
   "<purpose>"` adds the missing files and reports the ones it left alone
   (`exists`). Merge those by hand: the existing AGENTS.md keeps its rules,
   the existing .gitignore gains `.env` and `.cache/`.
2. **The justfile, at parity.** Every existing command gets a recipe that
   does the same thing, calling the same script. The old interface stays
   until this milestone is checked. Then remove it in the same change that
   updates the README, AGENTS.md, the docs that quote it, the tests and CI.
3. **Doctor.** Cards for this machine and this repo from the template, then
   one per area the repo's README tells people to check by hand: those
   manual checks are the first doctor rows. Each row's advice is a recipe.
   Decide about Go here: commit `bin/ui` when the people who run the repo may
   lack Go 1.24.2 or newer, or tell them to install Go in the README.
4. **Questions and jobs through the UI.** Replace `read -p` prompts,
   numbered menus and `select` loops with `ui pick`, `ui choose`,
   `ui confirm` or `ui input`, each with an answer in advance. Long or
   repeated work (builds, downloads, one task per item) runs through `ui run`.
5. **README and AGENTS.md.** Goal, decision, status and "Check your
   machine" on top of the README; every recipe in a table. AGENTS.md becomes
   a router with the repo's rules kept word for word.
6. **check.** `just check` passes: interface, scripts, UI, tests. Add the
   repo's existing tests as `tests/*.sh` or as a check part.

Repos already on Charm v1 (bloodborne, config) move to v2 as a seventh,
separate milestone (references/ui.md, §9).

## 3. From Make to just

| Make | just |
|---|---|
| `.DEFAULT_GOAL := help` and a hand-written `help` | `help` as the first recipe, listing the recipes' own comments |
| `VAR ?= default` | `export VAR := env("VAR", "default")` |
| `override version := $(shell cat VERSION)` | `version := \`cat VERSION\`` |
| `make build forge` (goals as selectors) | `build image="":` with `just build forge`; empty means all |
| `make forge` (a goal as a short form) | `alias forge := ...` is not possible with arguments; add a recipe `forge: (build "forge")` |
| `$(MAKE) --no-print-directory X` | `just --justfile {{ quote(justfile()) }} X` |
| `.PHONY: ...` | nothing: every recipe is phony |
| goal-typo guard (`$(error Unknown command)`) | nothing: just already refuses unknown recipes |
| colour variables for `MAKE_TERMOUT` | nothing: colour comes from tools/ui |
| `make -n` dry run | `just --dry-run X` |
| shell lines with `\` continuations and `$$` | a script under `tools/`, called with quoted arguments |
| `make help` checked by a test | `tools/check.sh interface`, which checks the header, help and README |

CI that ran `make X` installs just first (`apt install just` on Debian
runners, or a pinned release with its checksum) and runs `just X`.

## 4. Keeping what the repo already promises

- The same commands still work, by their new names, with the same effects,
  prerequisites and exit statuses. Messages that tests or docs quote stay
  word for word unless both change together.
- Steps the repo reserves for the owner (publishing, releasing, merging,
  anything on a live host) become recipes the agent never runs, listed as
  such in AGENTS.md's rules.
- State stays where it was: volumes, `~/.local/state` paths, cache folders.
  A move needs its own migration step and a line in the README.
- Nothing is deleted as a side effect. Old docs, legacy folders and archives
  stay until the owner decides; the plan lists them as open questions.
- Commit only when asked, on the branch the repo's rules name, after
  `just check` passes.

## 5. Worked example: outpost (hunters-dream)

Today: two Debian images (outpost, forge) from one Dockerfile, a Makefile
that is declared the interface (`help build test push up down enter run`,
image names as selectors), `do/` scripts behind it, `tests/check.sh` that
fails when a command is missing from `make help` or the README, and owner
rules (never `make push`, never touch master, ask before `up`/`down` on a
host with live instances).

Plan:

- **just**: `build image=""`, `forge`/`outpost` as recipes calling build,
  `test image=""`, `push image=""` (the owner's), `up image=""`, `enter
  image="forge"`, `run image="forge"`, `down`. Settings `ENGINE`, `AGENT_UID`,
  `AGENT_GID`, `RUNTIME`, `RECREATE` as `env()` defaults. `make wizard`, the
  Makefile's own proof of concept of an interactive menu, becomes the default
  behaviour of the UI: a bare `just up` on a terminal asks which images with
  `ui pick`.
- **jobs**: `build` of both images and the smoke tests run through `ui run`,
  one job per image, each with its log.
- **doctor** cards: *This machine* (Linux amd64, Docker Engine, Compose v2,
  free disk, an SSH public key, Kata if `RUNTIME=kata`); *Images*
  (`ghcr.io/axjab/<role>:<VERSION>` built locally, its age against the
  Dockerfile); *Demo* (containers up, ports 2201/2202/38080/48080 free or
  ours, the admin key file a public key); *This repo* (updates, branch).
- **rules kept**: never `just push`; never modify or merge master; ask before
  `just up` and `just down` on a host with live instances; record validation
  in `docs/VALIDATION.md`.
- **tests**: `tests/check.sh`'s job moves to `tools/check.sh interface`; the
  smoke tests stay as they are, behind `just test`, and the CI workflow
  calls `just test`.
