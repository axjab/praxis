# The UI: glamorous, polished, Charm v2

Every screen a person sees comes from `tools/ui`, one Go program built with
Bubble Tea, Bubbles, Lip Gloss and Huh. The owner loves pretty terminal UIs:
a screen that works but looks plain is not finished.

## Contents

1. The bar a screen must clear
2. The commands tools/ui already has
3. Components by job
4. Composing views
5. Concurrency
6. Output, terminals and exit statuses
7. Charm v2 notes
8. Adding a ui command
9. Moving a repo from Charm v1
10. A lab for screen experiments

## 1. The bar a screen must clear

- **The palette.** Purple `#7D56F4`, pink `#F25D94`, mint `#04B575`, amber
  `#FFB86C`, red `#FF5F5F`, gray `#767676`, cream `#FFFDF5`, from
  `styles.go`. No other colours. Every screen starts with the header badge:
  `[repo] command · detail`.
- **One set of marks**: ✓ good (mint), ! warn (amber), ✗ bad (red), · info
  (gray), and the Dot spinner (pink) while something runs.
- **Something always moves while work happens**: a spinner per task, a
  progress bar when the amount is known, a stopwatch when it takes more than
  a second. A frozen screen reads as a hang.
- **Fits the terminal.** Width between 32 and 84 columns; react to
  `tea.WindowSizeMsg`; cut long values with `…` instead of wrapping them
  into the next row; a view fits 24 lines or scrolls.
- **Rounded cards** with the title in the top border (`card()` in
  `styles.go`) for grouped results; tables with a pink header and a purple
  selection.
- **Key help on screen** for anything interactive (`bubbles/help` with
  `key.Binding`s), and `q`/`esc`/`ctrl+c` always get out.
- **What matters stays after quitting.** Results, fixes and summaries are
  printed into the normal scrollback, where they can be copied. Use the alt
  screen only for browsers whose result is printed afterwards.
- **Words are for people**: "3 of 5 done", "Nothing changed.", "Not ready
  yet · 2 things to fix", never a stack trace or a Go error alone.
- **Look at it for real.** A screen is done when it has been seen in a real
  terminal at 80×24 and at full width, with the samples that make it fail.

## 2. The commands tools/ui already has

| Need | Command | Built from |
|---|---|---|
| check a machine, show cards and a verdict | `ui doctor TITLE=CMD...` | spinner, stopwatch, Lip Gloss cards |
| run long tasks in parallel with live status | `ui run -title T -j N NAME=CMD...` | progress (animated blend), spinner, stopwatch |
| choose several | `ui pick -title T [-all] ITEM=DETAIL...` | Huh MultiSelect, filterable |
| choose one | `ui choose -title T ITEM=DETAIL...` | Huh Select |
| yes or no | `ui confirm [-yes] QUESTION` | Huh Confirm |
| a line of text, or a secret | `ui input [-secret] PROMPT` | Huh Input |
| several lines | `ui write PROMPT` | Huh Text (textarea) |
| browse records and pick one | `cmd | ui table -title T` | bubbles table + textinput filter + help |

The questions draw on stderr and print the answer on stdout:
`parts=$(ui pick ...)`. Scripts call them through `tools/ui.sh`, which
rebuilds the binary when its sources changed.

## 3. Components by job

For a screen the commands above do not cover, pick by job. The
bubbletea-designer skill goes deeper on choosing and combining them.

| Job | Component |
|---|---|
| waiting, amount unknown | `bubbles/spinner` (`spinner.Dot`, pink) |
| waiting, amount known | `bubbles/progress` with `WithColors(purple, pink)`, `WithScaled(true)` |
| how long it has taken | `bubbles/stopwatch` (100 ms interval, shown as 2.3s) |
| how long is left | `bubbles/timer` |
| records in columns | `bubbles/table`; columns before rows (see §7) |
| a long list with search and pages | `bubbles/list` |
| long text, logs, a doc | `bubbles/viewport` (scrolls; pair with a file watcher for live logs) |
| one line of input | `bubbles/textinput`, or a Huh `Input` inside a form |
| several lines of input | `bubbles/textarea`, or a Huh `Text` |
| a form of several questions | `huh.NewForm(huh.NewGroup(...), ...)` in `huh.ThemeCharm` |
| pick a file | Huh `FilePicker`, or `bubbles/filepicker` |
| pages of anything | `bubbles/paginator` |
| key hints | `bubbles/help` + `bubbles/key` |
| static output (a report, a tree, a list) | Lip Gloss `table`, `tree`, `list` subpackages, printed with `lipgloss.Println` |

## 4. Composing views

- One root model per command. Children (a table, a viewport, a form) are
  fields; the root routes each message to the child that owns it and lays
  them out with `lipgloss.JoinHorizontal` / `JoinVertical`.
- One child has focus at a time. Tab moves focus; the focused child gets
  the keys, the others get only what they need (ticks, sizes).
- Size children from `tea.WindowSizeMsg`, never from constants: subtract the
  header, the help line and the borders, then hand each child its share.
- Master and detail: a list or table on the left, the selected item's
  detail in a viewport on the right, when the terminal is wide enough (≥ 100
  columns); one above the other otherwise.
- Keep the state in the root model and pure functions that render it
  (`report`, `renderRow`, `card`). They are what the tests call.

## 5. Concurrency

- Every independent task is a `tea.Cmd`: a function that does the work and
  returns a message. `tea.Batch` starts them together; Bubble Tea runs each
  in its own goroutine. `Update` never blocks.
- Bound the parallelism (`-j`, `JOBS`): start a task when a slot frees, on
  its done message, as `runModel.startNext` does.
- External commands run in their own process group (`Setpgid`), with
  `cmd.Cancel` killing the group and a `WaitDelay`, under a context that
  `q`/`ctrl+c` cancels. Stopping the screen stops everything it started.
- Stdin of a job is closed. Its output goes to a log file; the screen polls
  the last line every 200 ms (`tail()` keeps what a `\r` progress meter
  shows last). For a stream that must be shown line by line, read the pipe
  in a goroutine and `p.Send` each line.
- Shared state is touched only in `Update`. A goroutine that is not a
  `tea.Cmd` talks to the model through `p.Send`, never by writing fields.
- Without a terminal the same work runs in plain goroutines with a
  `sync.WaitGroup` and a semaphore channel, printing a line as each ends.

## 6. Output, terminals and exit statuses

| | On a terminal | Not on a terminal (pipe, agent, cron) |
|---|---|---|
| doctor | live view, then cards and verdict | the same cards without colours; `-plain` for check lines |
| run | live view, then one line per job | one line per job as it ends |
| questions | the form on stderr, answer on stdout | exit 2 at once; the script names the setting that answers |
| table | the browser on stderr, the row on stdout | exit 2 |

- Print results with `lipgloss.Println` / `lipgloss.Fprintln`: they drop the
  colours an output cannot show, and honour `NO_COLOR`.
- `TERM=dumb` counts as no terminal (`isTerminal` in `styles.go`).
- Exit statuses everywhere: 0 done, ready or yes; 1 something to fix, a
  failed job, no, or nothing chosen; 2 wrong usage or no terminal to ask on;
  130 interrupted.

## 7. Charm v2 notes

The template pins the newest v2 releases that build with Go 1.24 (Debian 13):
bubbletea v2.0.2, bubbles v2.0.0, lipgloss v2.0.0, huh v2.0.0. Later releases
need Go 1.25 or 1.26; `scripts/charm-pins.sh [GO_VERSION]` lists the newest
that a given Go can build. Raise the pins when every host's Go can.

What trips people up coming from v1, or from memory:

- Imports are `charm.land/bubbletea/v2`, `charm.land/bubbles/v2/<pkg>`,
  `charm.land/lipgloss/v2`, `charm.land/huh/v2`.
- `View()` returns `tea.View`: `return tea.NewView(s)`. Alt screen, mouse
  and window title are fields of the view, not program options.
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

## 8. Adding a ui command

1. One file per command in `tools/ui/` (`<command>.go`), with a comment at
   the top saying what it shows and how it ends.
2. A `<command>Main(args []string) int` with its own `flag.FlagSet`, wired
   into the switch in `main.go`, and a line in `main.go`'s header.
3. Behaviour without a terminal first (plain output or exit 2), then the
   live view.
4. Pure render functions, and tests for them in `ui_test.go`.
5. `just check`, then look at it in a real terminal (80×24 and wide, with
   data that fails), then a line in `docs/manual-testing.md`.

## 9. Moving a repo from Charm v1

Its own change, after the repo otherwise follows the standard. Follow the
three `UPGRADE_GUIDE_V2.md` files (bubbletea, bubbles, lipgloss) in the
module cache. The usual edits: imports; `View() string` to `View() tea.View`;
`tea.KeyMsg` to `tea.KeyPressMsg`; `" "` to `"space"`; drop
`tea.WithInputTTY()`; `lipgloss.NewRenderer(...)` and `r.NewStyle()` to
`lipgloss.NewStyle()`, printing with `lipgloss.Println`; `.Width = n` to
`SetWidth(n)`; `progress.WithGradient` to `WithColors`. Then the same look
must come out: compare a doctor run before and after, in the same terminal.

## 10. A lab for screen experiments

When the owner wants to try other looks for a screen (bloodborne's
`ui-lab/`): a separate Go module with one numbered program per experiment,
`ideas.md` (ideas not tried yet), `ratings.md` (each feature tried with the
owner's verdict, `waiting`, `keep`, `drop` or `change`, in their own words),
and sample inputs for states the machine does not have. One idea per round,
changed against the original plus the features rated `keep`; one round at a
time; only the owner rates; replacing the original is the owner's decision.
