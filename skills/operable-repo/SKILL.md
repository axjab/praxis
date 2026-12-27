---
name: operable-repo
description: Build, audit or convert a repository that people clone onto real machines to set them up, check them and keep them working, such as dotfiles and host configuration, a game or app set up on friends' PCs, container images with a demo, or a security setup on hosts. The standard is one justfile as the only interface, a read-only `just doctor` that says what is left to do, install and update commands, and every screen as a glamorous Charm TUI in Go (Bubble Tea, Bubbles, Lip Gloss, Huh) with parallel jobs, spinners, progress bars, pickers and tables. Plus an AGENTS.md router and a README a non-developer can follow. Use it whenever the user wants such a repo started, standardized, made "like bloodborne" or "like config", moved from a Makefile to just, given a doctor or a pretty terminal UI, or checked against the standard, even if they only name the repo. Not for libraries, plugins, role agents or knowledge workspaces.
---

# Operable repo

A repo of this shape is its own operator's manual. Someone clones it onto a
machine, runs `just doctor`, and is told exactly what is ready and what is
left, each fix with its command. `just install` asks its questions first, in
a polished terminal UI, then does the work in parallel with a live status.
`just update` keeps every copy current. The owner, friends who are not
developers, and agents all use the same few commands.

It was drawn from `axjab/bloodborne` (a game in co-op on several PCs) and
`axjab/config` (personal host configuration), with `axjab/security` close.
`axjab/outpost` (hunters-dream) is the first repo to convert.

## When it applies

Use it for a repo whose job is to bring real machines to a working state and
keep them there. Leave it out for libraries, plugins, role agents (use
agent-architect), ICM knowledge workspaces (icm-architect) and data repos
such as an inventory: their readers and interfaces differ. When it is unclear
whether a repo is this kind, ask the user before scaffolding anything.

## The shape at a glance

- **`justfile`, the only interface.** `help` first; a header comment listing
  every command; settings as `env()` defaults with private ones in the
  ignored `.env`; thin recipes that call `tools/` scripts; a background
  update check on commands that act, never on doctor or check.
- **`just doctor`.** Read-only (the first run may build the UI into
  `.cache/`). One card per area, checked in parallel, then
  a verdict with numbered fixes. Exit 0 ready, 1 something to fix. Checks are
  scripts in `tools/checks/` that print `fail: label: value -- advice` lines.
- **`just install`, `just update`, `just check`, `just build`.** Questions
  first (with an answer in advance for agents), then jobs with stdin closed;
  update fast-forwards only; check runs the repo's checks.
- **`tools/ui/`, every screen.** One Go program, Charm v2, the Charm palette:
  `ui doctor`, `ui run`, `ui pick`, `ui choose`, `ui confirm`, `ui input`,
  `ui write`, `ui table`. `tools/ui.sh` rebuilds it when its sources change.
- **README.md for the person, AGENTS.md for the agent.** README: goal,
  decision, dated status, "Check your machine", a command table per task.
  AGENTS.md: a router of Where things live, Routes and Rules.

The full standard, with the reason for each part, is in
[references/standard.md](references/standard.md). Read it before Adopt or
New; read the sections you need for Audit and Extend.

## The UI must be glamorous

The owner loves pretty terminal UIs. Every interactive screen goes through
`tools/ui`: no `read -p`, no numbered menus, no bare `echo` progress. Plain
output such as check lines, errors and update notices can be echoed.
Long tasks run concurrently with a spinner per task, a progress bar and a
stopwatch. Choices are filterable pickers, records are navigable tables,
yes/no is a Huh confirm, text is a Huh input or textarea, and views compose
from Bubbles components. Results stay printed after quitting, and every
screen also works without a terminal: plain lines for agents, exit 2 for
questions that cannot be asked. [references/ui.md](references/ui.md) covers
the polish bar, the components by job, composition, concurrency and the
Charm v2 API. Read it before writing or changing any screen, and look at
every new screen in a real terminal (or a `script` pseudo-terminal) before
calling it done.

## Choose a mode

### Audit: how far is this repo from the standard?

1. `bash scripts/audit.sh <repo>`: check lines grouped by area, read-only.
2. Read the repo's README, AGENTS.md and justfile or Makefile for what a
   script cannot judge: whether the README reads well for a friend, whether
   the doctor checks what actually breaks, how polished the screens are.
3. Reply with a table ranked by impact (gap, why it matters, the fix), the
   repo's own rules that any change must keep, and the milestones
   [references/adopt.md](references/adopt.md) would take. Change nothing.

### Adopt: convert an existing repo

Follow [references/adopt.md](references/adopt.md): audit, list today's
commands for parity, show the milestone plan and wait for a yes, then one
milestone at a time, each ending with `just check` passing. A Makefile goes
only once the justfile does everything it did, in the same change that
updates README, AGENTS.md, tests and CI.

### New: start a repo of this shape

1. Agree on the goal in one line, the machines it targets (Debian, Arch, or
   both), the parts `install` offers, and what `doctor` must check. Ask only
   what the user has not said. Decide whether the people running it may lack
   Go 1.24.2 or newer; if they may, plan to commit `bin/ui` built with
   `just build`.
2. `bash scripts/scaffold.sh <dir> <name> "<one-line purpose>"`, then fill
   the placeholders it lists (decision, status date and line).
3. Replace the example part in `tools/install.sh` and the example needs in
   `tools/checks/machine.sh`; add one check script per doctor card the goal
   needs, and the recipes and README rows for each everyday task.
4. `just check` passes; `just doctor` and `just install` look right in a
   real terminal; `docs/manual-testing.md` lists what only a person can see.

### Extend: add a command, a check or a screen to a conforming repo

One change carries everything: the recipe with its help comment, its line in
the justfile header, the script behind it, its README row, its AGENTS.md
entry if it adds a path, a test, and a manual test step if it draws
something new. A new kind of screen is a new `ui` command
([references/ui.md](references/ui.md), §8). Done when `just check` passes.

## Working rules

- `just doctor`, `just check` and the audit make no changes of their own (a
  first `doctor`/`check` may build the UI into `.cache/`): run them freely.
  Recipes that change the machine (install, uninstall, anything with sudo,
  anything on a live host) are the owner's to run. Give the exact command,
  the machine and what it changes, and wait.
- Keep the repo's own rules word for word, even where they differ from this
  standard, and say where they differ.
- Commit only when asked, on the branch the repo's rules name.
- After the work, give the user steps to test it by hand: the commands, and
  what they should see in their terminal.

## Bundled files

| File | Use |
|---|---|
| [references/standard.md](references/standard.md) | the standard: layout, commands, doctor, safety, README, AGENTS.md, docs, checks, the component-shelf variant |
| [references/ui.md](references/ui.md) | the UI: polish bar, ui commands, components by job, composition, concurrency, Charm v2 notes |
| [references/adopt.md](references/adopt.md) | converting a repo: milestones, Make to just, parity, the outpost example |
| `scripts/audit.sh DIR` | read-only conformance check lines, grouped by area |
| `scripts/scaffold.sh DIR NAME "PURPOSE"` | copies the templates, never overwriting; lists what is left to fill |
| `scripts/charm-pins.sh [GO_VERSION]` | the newest Charm v2 releases a Go version can build |
| `assets/templates/` | the files scaffold copies: justfile, README, AGENTS.md, `tools/` (ui, ui.sh, install, update, check, checks), tests, docs |

The templates pass their own `just check` as copied. Their Go UI is built and
tested; extend it instead of writing a new one.

## Related skills

bash-style for every script; bubbletea-designer to choose components for a
new screen; icm-architect when a folder grows a `CONTEXT.md` (the component
shelf variant); agent-architect when the repo is also a role agent's home.
