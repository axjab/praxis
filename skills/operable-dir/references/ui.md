# Screens and TUIs

A terminal screen earns its place when a person needs to browse records, pick
among options, answer questions or watch long-running work. Not every operable
directory needs one: a plain `just list` or `just show` is often the right
interface. When a screen is needed, make it polished, responsive and useful
without a terminal too.

## Contents

1. When a screen helps
2. The bar a screen must clear
3. The shared `tools/ui` helper (provisioning template)
4. Components by job
5. A table browser for records (inventory pattern)
6. Composing views
7. Concurrency
8. Output, terminals and exit statuses
9. Charm v2 notes
10. Adding a screen to an existing project
11. Moving a repo from Charm v1
12. A lab for screen experiments

## 1. When a screen helps

Add a TUI when:

- **Browsing records**: saved links, starred repos, tools, components, logs,
  inbox items; a filterable table/list is faster than reading a long README.
- **Choosing**: install parts, pick components, select files or options.
- **Watching work**: parallel installs, refreshes, builds or checks where a
  spinner/progress bar/stopwatch per task reassures the user.
- **Reviewing a diagnosis**: doctor cards and a verdict for a machine setup.

Skip a TUI when a one-shot command with clear plain output answers the
question; do not add a screen just to satisfy a template.

Reuse the repository's existing Go module and CLI if one exists (for example
`toolbox`: add `cmd/tui` or a `tui` subcommand beside `cmd/tool`, reading the
existing inventory package). When starting fresh, the house look is Charm v2
(Bubble Tea, Bubbles, Lip Gloss, Huh) as described below. A full starter lives
in `assets/templates/provisioning/tools/ui/` for provisioning repos.

## 2. The bar a screen must clear

- **The palette.** Purple `#7D56F4`, pink `#F25D94`, mint `#04B575`, amber
  `#FFB86C`, red `#FF5F5F`, gray `#767676`, cream `#FFFDF5`. No other colours.
  Every screen starts with the header badge: `[repo] command · detail`.
- **One set of marks**: ✓ good (mint), ! warn (amber), ✗ bad (red), · info
  (gray), and the Dot spinner (pink) while something runs.
- **Something always moves while work happens**: a spinner per task, a progress
  bar when the amount is known, a stopwatch when it takes more than a second.
  A frozen screen reads as a hang.
- **Fits the terminal.** Width between 32 and 84 columns; react to
  `tea.WindowSizeMsg`; cut long values with `…` instead of wrapping them into
  the next row; a view fits 24 lines or scrolls.
- **Rounded cards** with the title in the top border for grouped results;
  tables with a pink header and a purple selection.
- **Key help on screen** for anything interactive (`bubbles/help` with
  `key.Binding`s), and `q`/`esc`/`ctrl+c` always get out.
- **What matters stays after quitting.** Results, fixes and summaries are
  printed into normal scrollback where they can be copied. Use the alt screen
  only for browsers whose result is printed afterwards.
- **Words are for people**: "3 of 5 done", "Nothing changed.", "Not ready yet
  · 2 things to fix", never a stack trace or a Go error alone.
- **Look at it for real.** A screen is done when it has been seen in a real
  terminal at 80×24 and at full width, with samples that make it fail.

## 3. The shared `tools/ui` helper (provisioning template)

The provisioning starter ships one Go program behind every screen, built by
`tools/ui.sh` when its sources change. Its commands:

| Need | Command | Built from |
|---|---|---|
| check a machine, show cards and a verdict | `ui doctor TITLE=CMD...` | spinner, stopwatch, Lip Gloss cards |
| run long tasks in parallel with live status | `ui run -title T -j N NAME=CMD...` | progress, spinner, stopwatch |
| choose several | `ui pick -title T [-all] ITEM=DETAIL...` | Huh MultiSelect, filterable |
| choose one | `ui choose -title T ITEM=DETAIL...` | Huh Select |
| yes or no | `ui confirm [-yes] QUESTION` | Huh Confirm |
| a line of text, or a secret | `ui input [-secret] PROMPT` | Huh Input |
| several lines | `ui write PROMPT` | Huh Text (textarea) |
| browse records and pick one | `cmd \| ui table -title T` | bubbles table + textinput filter + help |

Questions draw on stderr and print the answer on stdout:
`parts=$(ui pick ...)`. Scripts call them through `tools/ui.sh`. In a repo with
its own Go CLI, you may either reuse this command set or add the equivalent
Bubble Tea screen directly in the existing module; keep one approach per repo.

## 4. Components by job

For a screen the helpers do not cover, pick by job. The `bubbletea-designer`
skill goes deeper on choosing and combining them.

| Job | Component |
|---|---|
| waiting, amount unknown | `bubbles/spinner` (`spinner.Dot`, pink) |
| waiting, amount known | `bubbles/progress` with `WithColors(purple, pink)`, `WithScaled(true)` |
| how long it has taken | `bubbles/stopwatch` (100 ms interval, shown as 2.3s) |
| how long is left | `bubbles/timer` |
| records in columns | `bubbles/table`; columns before rows (see §9) |
| a long list with search and pages | `bubbles/list` |
| long text, logs, a doc | `bubbles/viewport` (scrolls; pair with a file watcher for live logs) |
| one line of input | `bubbles/textinput`, or a Huh `Input` inside a form |
| several lines of input | `bubbles/textarea`, or a Huh `Text` |
| a form of several questions | `huh.NewForm(huh.NewGroup(...), ...)` in `huh.ThemeCharm` |
| pick a file | Huh `FilePicker`, or `bubbles/filepicker` |
| pages of anything | `bubbles/paginator` |
| key hints | `bubbles/help` + `bubbles/key` |
| static output (a report, a tree, a list) | Lip Gloss `table`, `tree`, `list`, printed with `lipgloss.Println` |

## 5. A table browser for records (inventory pattern)

A collection or inventory usually needs one screen: a searchable, navigable
table.

Shape:

- **Data source**: the repo's existing records (for toolbox, `tools/*.toml` +
  `data/facts.json` via the inventory loader; do not re-read the format in a
  second place).
- **Columns**: the few fields that decide a row: Name, Status, Category,
  Purpose, Stars/License, Source (starred/saved). Keep long text out of wide
  columns; show details in a viewport or on enter.
- **Navigation**: ↑/↓ (and j/k if you like) move, `/` filters across cells,
  `esc` clears the filter, `enter` opens/selects the row, `q`/`ctrl+c` quits.
  Bind `bubbles/help` so keys are visible.
- **Filters**: offer useful views for the case, e.g. all entries, starred repos
  (`source=github-star`), saved links, or by status (`using`, `planned`,
  `spotted`). A simple cycle key or arguments for `just tui --starred` is fine.
- **Result**: print the selected row, URL or a short summary to stdout after
  quitting, or open the URL via the repo's existing open helper. Never trap the
  user in the alt screen with no result.
- **No terminal**: print plain tab-separated/table rows, or exit 2 with a
  message pointing to `just list`; agents must not get a hung prompt.
- **Tests**: extract pure row/filter/format helpers and test them in Go; keep
  the model testable.

The provisioning template's `ui table` reads TSV from stdin and is a quick way
to browse records when you do not need an app-specific model:

```sh
just list --tsv | tools/ui.sh table -title "Saved links"
```

If the repo already has Go sources, prefer a `cmd/tui` model under the existing
module and call it from `just tui`.

## 6. Composing views

- One root model per command. Children (a table, a viewport, a form) are
  fields; the root routes each message to the child that owns it and lays them
  out with `lipgloss.JoinHorizontal` / `JoinVertical`.
- One child has focus at a time. Tab moves focus; the focused child gets the
  keys, the others get only what they need (ticks, sizes).
- Size children from `tea.WindowSizeMsg`, never from constants: subtract the
  header, the help line and the borders, then hand each child its share.
- Master and detail: a list or table on the left, the selected item's detail in
  a viewport on the right, when the terminal is wide enough (≥ 100 columns);
  one above the other otherwise.
- Keep state in the root model and pure functions that render it (`report`,
  `renderRow`, `card`). They are what the tests call.

## 7. Concurrency

- Every independent task is a `tea.Cmd`: a function that does the work and
  returns a message. `tea.Batch` starts them together; Bubble Tea runs each in
  its own goroutine. `Update` never blocks.
- Bound parallelism (`-j`, `JOBS`): start a task when a slot frees, on its done
  message, as `runModel.startNext` does.
- External commands run in their own process group (`Setpgid`), with
  `cmd.Cancel` killing the group and a `WaitDelay`, under a context that
  `q`/`ctrl+c` cancels. Stopping the screen stops everything it started.
- Stdin of a job is closed. Its output goes to a log file; the screen polls the
  last line every 200 ms (`tail()` keeps what a `\r` progress meter shows last).
  For a stream shown line by line, read the pipe in a goroutine and `p.Send`
  each line.
- Shared state is touched only in `Update`. A goroutine that is not a `tea.Cmd`
  talks to the model through `p.Send`, never by writing fields.
- Without a terminal the same work runs in plain goroutines with a
  `sync.WaitGroup` and a semaphore channel, printing a line as each ends.

## 8. Output, terminals and exit statuses

| | On a terminal | Not on a terminal (pipe, agent, cron) |
|---|---|---|
| doctor | live view, then cards and verdict | same cards without colours; `-plain` for check lines |
| run | live view, then one line per job | one line per job as it ends |
| questions | form on stderr, answer on stdout | exit 2 at once; name the setting that answers |
| table/browser | browser on stderr, chosen row on stdout | plain rows or exit 2 |

- Print results with `lipgloss.Println` / `lipgloss.Fprintln`: they drop colours
  an output cannot show and honour `NO_COLOR`.
- `TERM=dumb` counts as no terminal (`isTerminal` in `styles.go`).
- Exit statuses everywhere: 0 done, ready or yes; 1 something to fix, a failed
  job, no, or nothing chosen; 2 wrong usage or no terminal to ask on; 130
  interrupted.

## 9. Charm v2 notes

The provisioning template pins the newest v2 releases that build with Go 1.24
(Debian 13): bubbletea v2.0.2, bubbles v2.0.0, lipgloss v2.0.0, huh v2.0.0.
Later releases need Go 1.25 or 1.26; `scripts/charm-pins.sh [GO_VERSION]` lists
the newest that a given Go can build. Raise the pins when every host's Go can.

What trips people up coming from v1, or from memory:

- Imports are `charm.land/bubbletea/v2`, `charm.land/bubbles/v2/<pkg>`,
  `charm.land/lipgloss/v2`, `charm.land/huh/v2`.
- `View()` returns `tea.View`: `return tea.NewView(s)`. Alt screen, mouse and
  window title are fields of the view, not program options.
- Keys arrive as `tea.KeyPressMsg`; match with `msg.String()`. Space is
  `"space"`, not `" "`.
- v2 opens the TTY for input itself: a program can draw on stderr
  (`tea.WithOutput(os.Stderr)`) while stdin carries data.
- `lipgloss.Color("#7D56F4")` is a function returning `color.Color`; there is
  no renderer and no `AdaptiveColor` (use `compat`, or `LightDark(isDark)`).
- Bubbles use setters: `SetWidth`, `SetHeight`; `spinner.New(...)` and
  `m.spin.Tick` (a method value used as the first command).
- `progress.New(progress.WithColors(a, b), progress.WithScaled(true))`;
  `SetPercent` returns the command that animates; pass `progress.FrameMsg`
  back to `Update`; `IsAnimating()` says when it has settled.
- `stopwatch.New(stopwatch.WithInterval(d))`, started with `Start()`.
- `table.New(table.WithColumns(...), table.WithRows(...))`: columns first.
  Rows given before columns make it panic when it draws.
- `help.DefaultDarkStyles()` for the help line; `key.NewBinding(key.WithKeys
  (...), key.WithHelp(...))`.
- Huh: `.WithTheme(huh.ThemeFunc(huh.ThemeCharm))`, `.WithOutput(os.Stderr)`;
  `huh.ErrUserAborted` on ctrl+c; options with `huh.NewOption(label,
  value).Selected(true)`; `EchoMode(huh.EchoModePassword)` for secrets.

Check an API in the module source rather than from memory:
`$(go env GOMODCACHE)/charm.land/<module>@<version>/`, and its
`UPGRADE_GUIDE_V2.md`.

## 10. Adding a screen to an existing project

If the repo already has a Go module/CLI, extend it:

1. Read its patterns and package layout (`cmd/tool`, `internal/...`).
2. Add one command file (e.g. `cmd/tui/main.go`) or a subcommand wired into
   the dispatcher; reuse existing loaders/types. Do not fork the data format.
3. If starting a new UI in a provisioning repo, follow the template:
   one file per command in `tools/ui/<command>.go`, a `<command>Main(args
   []string) int` with its own `flag.FlagSet`, a line in `main.go`'s header,
   plain behavior without a terminal first, pure render functions tested in
   `ui_test.go`.
4. Wire it through a recipe (`just tui`, `just doctor`) and add the header,
   help comment, README/AGENTS entry and manual test.
5. `just check`, then look at it in a real terminal (80×24 and wide, with data
   that fails), then record the steps in `docs/manual-testing.md`.

## 11. Moving a repo from Charm v1

When a repo is already on Charm v1 and otherwise operable, move to v2 as its
own change. Follow the three `UPGRADE_GUIDE_V2.md` files (bubbletea, bubbles,
lipgloss) in the module cache. The usual edits: imports; `View() string` to
`View() tea.View`; `tea.KeyMsg` to `tea.KeyPressMsg`; `" "` to `"space"`; drop
`tea.WithInputTTY()`; `lipgloss.NewRenderer(...)` and `r.NewStyle()` to
`lipgloss.NewStyle()`, printing with `lipgloss.Println`; `.Width = n` to
`SetWidth(n)`; `progress.WithGradient` to `WithColors`. Compare a doctor/screen
run before and after in the same terminal.

## 12. A lab for screen experiments

When the owner wants to try other looks for a screen (bloodborne's `ui-lab/`):
a separate Go module with one numbered program per experiment, `ideas.md`
(ideas not tried yet), `ratings.md` (each feature tried with the owner's
verdict, `waiting`, `keep`, `drop` or `change`, in their own words), and sample
inputs for states the machine does not have. One idea per round, changed against
the original plus the features rated `keep`; one round at a time; only the owner
rates; replacing the original is the owner's decision.
