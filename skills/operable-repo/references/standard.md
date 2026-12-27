# The operable-repo standard

What a repository of this shape holds, and why. The samples it was drawn
from: `axjab/bloodborne` (a game set up on friends' PCs) and `axjab/config`
(personal host configuration), with `axjab/security` close behind.

## Contents

1. When it applies
2. Layout
3. The commands
4. Doctor
5. Questions, jobs and safety
6. README.md
7. AGENTS.md
8. docs/
9. Checks and tests
10. Variant: a shelf of components

## 1. When it applies

A repo that people clone onto real machines to bring them to a working state
and keep them there: install, configure, check, update. The owner runs it on
several hosts, friends who are not developers may run it on theirs, and
agents run it too. So the repo has to be its own operator's manual: clone,
one command, and it says what is left to do.

It does not apply to libraries, plugins, role agents (agent-architect), ICM
knowledge workspaces (icm-architect), or data repos such as an inventory.
Those have other readers and other interfaces.

## 2. Layout

| Path | Holds | Why |
|---|---|---|
| `README.md` | goal, decision, dated status, then every command, for the person | the first thing a friend reads; it must be enough |
| `AGENTS.md` | purpose, where things live, routes, rules, for the agent | a router, so an agent reads only what a task needs |
| `CLAUDE.md` | the single line `@AGENTS.md` (`GEMINI.md`: `@./AGENTS.md`) | one copy of the rules, whatever the tool |
| `justfile` | the only interface: every command and setting | one place to learn and to change what the repo does |
| `tools/` | the scripts behind the recipes, one concern each | recipes stay readable; scripts stay testable |
| `tools/checks/` | one script per doctor card | a card is easy to add, read and test alone |
| `tools/ui/` | the Go program behind every screen | one look everywhere, and the polish lives in one place |
| `tools/ui.sh` | builds the UI when its sources change, then runs it | nobody runs a stale UI, and nobody has to remember to build |
| `tests/` | offline tests behind `just check` | changes can be checked without touching the machine |
| `docs/` | research, guides, incidents, manual tests | the long material stays out of README and AGENTS.md |
| `.env` | private settings (servers, paths), ignored by git | the repo can be public; the hosts stay private |
| `.cache/` | the built UI, ignored by git | builds never show up as changes |
| `bin/ui` | optional: the committed, static UI | for repos whose users may not have Go |

Commit `bin/ui` when the people who run the repo may lack Go 1.24.2 or
newer (friends, fresh hosts before Go is installed); otherwise the README
tells them to install Go alongside `just`. `just build` refreshes `bin/ui`
and `just check` fails while it is older than its sources. Otherwise leave
it out: a binary in git grows the history with every rebuild.

## 3. The commands

`just` everywhere: recipe comments are the help text, `[no-exit-message]`
lets a script's own error be the message, and `set dotenv-load` reads `.env`.

The justfile, top to bottom:

1. A header comment: one line saying what the repo brings a machine to, then
   every command with one line each, then how to change a setting for one
   run and for every run. `just check` fails when a command is missing here.
2. `set dotenv-load` and `set shell := ["bash", "-euo", "pipefail", "-c"]`.
3. Settings as `export NAME := env("NAME", default)`, each with a comment
   when its value is not obvious. A pinned version says why it is pinned.
4. A private `_update-check` recipe running `tools/update.sh check || true`,
   depended on by commands that act (`help`, `install`, `update`, `build`,
   and mutating custom recipes). `doctor` and `check` never depend on it, so
   they stay read-only and offline. The check runs in the background and
   never waits for the network.
5. `help` first, so a bare `just` lists the commands.
6. Each recipe: a help comment of at most 28 characters (the list fits 50
   columns), `[no-exit-message]` when it calls a script, and a body of one
   or two lines that calls a script under `tools/` or `tools/ui.sh`.

Every repo has:

| Command | Does | Changes the machine |
|---|---|---|
| `just` / `just help` | lists the commands | no |
| `just doctor` | checks the machine, prints a verdict and the fixes | no (first UI build writes `.cache/` only) |
| `just install [part...]` | installs, picking the parts on a terminal | yes |
| `just update` | fast-forwards this repo; never overwrites local changes | this repo only |
| `just check` | the checks of the repo itself | no |
| `just build` | rebuilds the UI | `.cache/` (and `bin/ui`) only |

The first `doctor`, `check` or `build` on a fresh clone builds the UI with Go
and downloads its Charm modules; after that they work offline.

Add a recipe for every other everyday task (`record`, `pad`, `uninstall`,
`edit`, `sync`...). A task someone does twice gets a recipe; a recipe that
nobody uses goes, and leaves nothing that refers to it. Turning something
on is `just X on`, off is `just X off`, and `just X` shows its state.

## 4. Doctor

`just doctor` answers one question: is this machine ready, and if not, what
exactly is left to do? It is the command a friend runs first, the one an
agent runs before anything else, and the one a bug report is pasted from.

- Read-only: it changes nothing on the machine or in the repo (the first run
  may build the UI into `.cache/bin/` and download Go modules). `doctor`
  never runs the update check or starts a git fetch. Safe for anyone to run
  at any time.
- One card per area (this machine, this repo, then the repo's own areas),
  all checked in parallel with a spinner each, so a slow check never holds
  up the rest.
- Each finding is a row: a mark (✓ good, ! warn, ✗ bad, · info), a label, a
  value, and for warn and bad an advice line with the exact command that
  fixes it. Advice is an instruction ("Run: just install proton"), not a
  diagnosis.
- The verdict card comes last: "✓ Ready" with the repo's own ready line,
  or "✗ Not ready yet · N things to fix" with the fixes numbered, then the
  warnings.
- Exit 0 ready, 1 something to fix (a finding about the machine, not a bug in
  the repo), 2 wrong usage, 130 interrupted.
- The live view clears itself and the report is printed as ordinary output,
  so it can be scrolled, copied and piped. Paths under the home folder are
  written `~/...`, so a shared report does not carry a user name.
- `just doctor -plain` prints the findings as check lines, for agents, for
  scripts, and for one doctor to be a card of another.

A check is any script that prints check lines:

```
ok: Proton: 10.0-3
info: Local IP: 192.168.1.20
warn: Free space: 41 GB -- The game needs 35 GB; keep room for saves
fail: Nightwatch: not found -- Run: just install nightwatch
```

It exits 0, or 1 when it found something to fix. Anything else means the
check itself broke, and doctor shows that as a failed row with the command
to run it alone. Write checks in Bash under `tools/checks/`; move one into
Go (`tools/ui`) only when it needs what shell does badly, such as hashing
thousands of files in parallel with a progress bar.

## 5. Questions, jobs and safety

- **Ask before, never during.** Questions (which parts, are you sure, which
  server) happen first, through `ui pick`, `ui choose`, `ui confirm`,
  `ui input` or `ui write`. Then `ui run` starts the work as jobs with stdin
  closed, so no job can hang on a prompt nobody sees.
- **Every question has an answer in advance**: an argument (`just install
  helix`) or a setting (`<REPO>_YES=1`). Without a terminal, a question exits
  2 at once and the script names that answer. Agents and cron depend on it.
- **Long work runs in parallel**, at most `JOBS` at a time, each with its own
  log in `~/.local/state/<repo>/logs`. Package managers are called under a
  shared `flock`, so parallel jobs never run apt or pacman at once.
- **sudo asks once**, before the jobs (`sudo -v`); the jobs use the cached
  credentials.
- **Reruns are safe.** Install skips what is in place, refuses to replace a
  file it did not create ("move it aside first"), and records what it added
  under `~/.local/state/<repo>/`, so uninstall removes only that.
- **Debian and Arch alike.** A script that installs packages handles both
  `apt-get` and `pacman`, and says which command it would run on others.
- **Private stays private.** Servers, paths and keys live in `.env`; reports
  shorten home paths; nothing secret is printed or committed.
- **Downloads are verified** by checksum before anything uses them.
- **Helpers stay in one place.** `tools/install.sh` provides `pkg_install`
  (apt-get or pacman under one flock), `SUDO` (the command that gains root),
  `install_file` / `remove_installed_file` (records under
  `~/.local/state/<repo>/installed-files` and refuses to replace files it
  did not create), and `download_verified URL DEST SHA256`. Use them in
  `install_<part>` functions instead of reimplementing safety rules.
- **Updates fast-forward only.** `just update` never merges over local
  changes; it says what is in the way instead.

## 6. README.md

Written for a friend who has never seen the repo, in short sentences and
plain words. No jargon a non-developer would stop at, no em-dashes.

1. Title, then `Goal:`, `Decision:` (bold the choice) and `Status (date):`
   with one bullet per open problem, each linking to its doc.
2. **Check your machine**: how to get `just` and Go 1.24.2 or newer on
   Debian and Arch (unless the repo commits `bin/ui`), that the first UI
   build downloads its Go modules, then `just doctor`, what it shows, and
   what its exit status means.
3. One section per task (install, update, each feature), each with a
   `| Command | What it does |` table. Every recipe appears in a table.
4. Settings: `| Setting | Default | What it changes |`, and how to set one
   for one run or in `.env`.
5. Documents: `| Document | Content |` for everything in `docs/`.

## 7. AGENTS.md

A router under about 60 lines; content lives in its destination.

- One paragraph: what the repo brings a machine to, and that people start
  with `just doctor`.
- **Where things live**: `| Path | What |`, every file or folder an agent may
  need, with what it is for and where its output goes.
- **Routes**: `| If asked to | Read | Done when |`, from checking the machine
  (`just doctor -plain`) to changing a command (`just check` passes).
- **Rules**: use the recipes, not the scripts behind them; `doctor` and
  `check` are free to run (a first run may build the UI into `.cache/`),
  anything that changes the machine is the owner's to run; keep the interface
  current in the same change; jobs never ask;
  every screen goes through `tools/ui`; secrets stay in `.env`. Add a rule
  only after something went wrong, and say what it prevents.

## 8. docs/

- Numbered when they are read in order: `01-research.md`, `02-install-guide.md`.
- Dated when they record events: `04-incident-2026-12-24.md`, newest entry
  first, each with what happened, the evidence, the cause as far as known
  and the next test.
- `manual-testing.md`: the steps only a person can check (real screens, real
  keys, a real second machine), each with the command and what you should see.
- Longer-lived repos add `roadmap.md` (done, next, planned, needs decision)
  and `updates.md` (a newest-first log for the owner), as `config` does.

## 9. Checks and tests

`just check` runs `tools/check.sh` through `ui doctor`, one card per part:

- **Interface**: every recipe is in the justfile header, has a help comment
  of at most 28 characters and appears in the README; the README names no
  recipe that does not exist.
- **Scripts**: `bash -n` and `shellcheck -x` on every script.
- **UI**: `gofmt`, `go vet`, `go test`; a committed `bin/ui` matches its
  sources.
- **Tests**: every `tests/*.sh` passes. They are offline and safe: they use
  temporary folders, fake roots or `SUDO='echo'`, never the real machine.

`just check` changes nothing in the repo or on the machine; only a first UI
build writes `.cache/bin/` and downloads Go modules. Nothing is done until
`just check` passes, and a test is never weakened to make it pass.

## 10. Variant: a shelf of components

When a repo manages many independent things (`config`: helix, bash, niri...),
each gets its own folder with its own justfile (`install`, `uninstall`,
`doctor`, `edit`, `pull` as it needs them), and the root justfile only
forwards: `just install helix` runs `helix/justfile`'s install, and
`just install .` runs it in every folder that has one, in parallel through
`ui run`. A component's `doctor` prints check lines, so the root's doctor
shows one card per component. A folder becomes a component by having a
justfile; there is no registry. Record this deviation in `CONTEXT.md`
(icm-architect) so nobody "fixes" it.
