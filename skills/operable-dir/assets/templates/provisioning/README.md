# REPO_TITLE

Goal: REPO_PURPOSE

Decision: GOAL_DECISION

Status (DATE): STATUS_LINE

## Check your machine

`just doctor` runs through a small Go UI. Install Go 1.24.2 or newer along
with `just`, unless this repo commits a ready-made `bin/ui`.

```sh
sudo apt install just             # Debian, Ubuntu
sudo apt install golang-go        # Debian, Ubuntu
sudo pacman -S --needed just      # Arch, CachyOS
sudo pacman -S --needed go        # Arch, CachyOS
just doctor
```

The first run builds the UI and downloads its Go modules; after that these
commands work offline. `just doctor` shows what this machine has and lists
what is left to do, each with the command that fixes it. It makes no changes
of its own, so run it whenever you like. It exits 0 when the machine is ready
and 1 when something needs fixing.

## Install

```sh
just install
```

It shows the parts, all of them chosen; untick what you do not want. They
install in parallel, with a live status, and a log per part in
`~/.local/state/REPO_NAME/logs`. Running it again is safe.

| Command | What it does |
|---|---|
| `just install` | Pick the parts, then install them |
| `just install example` | Install only that part, without the picker |

Without a terminal, name the parts, or set `REPO_ENV_YES=1` to install all of
them.

## Keep this repo up to date

Commands that act (`just help`, `just install`, `just update`, `just build`)
look for updates in the background, without slowing the command down. When
there are some, a line says so until you have them. `just doctor` and
`just check` stay read-only and offline.

```sh
just update
```

It does the same as `git pull`, and never overwrites your own changes.

## Change this repo

| Command | What it does |
|---|---|
| `just check` | Runs this repo's checks: the commands, the scripts, the UI and the tests |
| `just build` | Rebuilds the UI after a change to `tools/ui` (needs Go 1.24.2+) |

## Settings

Set one for a single run, `JOBS=2 just install`, or for every run in `.env`,
which git ignores.

| Setting | Default | What it changes |
|---|---|---|
| `JOBS` | `4` | How many parts install at once |
| `REPO_ENV_YES` | empty | `1` installs every part without asking |
