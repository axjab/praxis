# Manual testing

Steps only a person can check: real screens, real machines, real keys. Each
step says what to run and what you should see. Add a step in the same change
that adds something a test cannot see.

## Screens

1. `just doctor` in a terminal of 80 columns: a spinner per card while the
   checks run, then the cards and the verdict. Nothing is cut off at the top.
2. `just doctor | cat`: the same cards, without colours.
3. `just install`: the picker shows every part, all chosen. Untick one, press
   enter: a progress bar, a stopwatch and one line per part; then one line
   per part and `N/N done`.
4. `just install` in a terminal of 24 lines: everything fits or scrolls.
5. Press ctrl+c during `just install`: everything stops, and the logs stay.
