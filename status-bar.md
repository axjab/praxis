
Help me set up the status line for Claude Code.

  Split it into sections and use colors.
  Show my current session usage, current week usage, and the percentage of my budget that is left.
  Show any other useful information.
  Show the current path relative to $HOME, and the git branch if applicable.
  Keep it easy to read and not too wordy.
  Use progress bars but beware, terminal width is limited. (Vertical screen)

Examples (vertical screen)

```
  ~
  Opus 5.5 · medium · ctx 9% · +183 -11
  sess █░░░░░░░░░  11% ↻ 3h16m
  week █████░░░░░  51% ↻ 15h56m
  left 49% of budget
  ⏵⏵ auto mode on (shift+tab to cycle)
```

```
  ~/jobops/career-ops │ ⎇ 4347d4fb
  Opus 5.5 │ ctx ░░░░░░ 6% │ $0.51 30m
  sess █░░░░░░░░░  11% ↻3h15m
  week █████░░░░░  51% ↻15h55m
  left 49% of weekly budget
  ⏵⏵ auto mode on (shift+tab to cycle)
```
