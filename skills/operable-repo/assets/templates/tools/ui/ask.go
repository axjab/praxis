package main

// The questions: pick (some), choose (one), confirm, input and write. Each is
// a Huh form in the Charm theme, drawn on stderr with the answer on stdout.
// Without a terminal they exit 2 at once instead of waiting for an answer
// nobody can give: the script that asked names the setting that answers in
// advance, such as REPO_YES=1.

import (
	"errors"
	"flag"
	"fmt"
	"os"
	"strings"

	"charm.land/huh/v2"
	"charm.land/lipgloss/v2"
)

// ask shows one field under the header, and returns the exit status.
func ask(command, detail string, field huh.Field) int {
	if !isTerminal(os.Stderr) {
		return noTerminal(command)
	}
	lipgloss.Fprintln(os.Stderr, header(command, detail))
	err := huh.NewForm(huh.NewGroup(field)).
		WithTheme(huh.ThemeFunc(huh.ThemeCharm)).
		WithOutput(os.Stderr).
		WithShowHelp(true).
		Run()
	switch {
	case errors.Is(err, huh.ErrUserAborted):
		fmt.Fprintln(os.Stderr, "Cancelled. Nothing changed.")
		return 130
	case err != nil:
		fmt.Fprintf(os.Stderr, "ui %s: %v\n", command, err)
		return 2
	}
	return 0
}

// options turns ITEM[=DETAIL] arguments into options whose value is ITEM.
func options(args []string, selected bool) []huh.Option[string] {
	var out []huh.Option[string]
	for _, a := range args {
		item, detail, _ := strings.Cut(a, "=")
		label := item
		if detail != "" {
			label += " · " + detail
		}
		out = append(out, huh.NewOption(label, item).Selected(selected))
	}
	return out
}

func pickMain(args []string) int {
	fs := flag.NewFlagSet("pick", flag.ContinueOnError)
	title := fs.String("title", "Choose", "the question")
	all := fs.Bool("all", false, "start with every item chosen")
	if fs.Parse(args) != nil || fs.NArg() == 0 {
		fmt.Fprintln(os.Stderr, "usage: ui pick [-title T] [-all] ITEM[=DETAIL]...")
		return 2
	}
	var chosen []string
	field := huh.NewMultiSelect[string]().
		Title(*title).
		Options(options(fs.Args(), *all)...).
		Filterable(true).
		Value(&chosen)
	if fs.NArg() > 12 {
		field.Height(16)
	}
	if code := ask("pick", fmt.Sprintf("%d to choose from", fs.NArg()), field); code != 0 {
		return code
	}
	if len(chosen) == 0 {
		fmt.Fprintln(os.Stderr, "Nothing chosen. Nothing changed.")
		return 1
	}
	fmt.Println(strings.Join(chosen, "\n"))
	return 0
}

func chooseMain(args []string) int {
	fs := flag.NewFlagSet("choose", flag.ContinueOnError)
	title := fs.String("title", "Choose one", "the question")
	if fs.Parse(args) != nil || fs.NArg() == 0 {
		fmt.Fprintln(os.Stderr, "usage: ui choose [-title T] ITEM[=DETAIL]...")
		return 2
	}
	var choice string
	field := huh.NewSelect[string]().Title(*title).Options(options(fs.Args(), false)...).Value(&choice)
	if fs.NArg() > 12 {
		field.Height(16)
	}
	if code := ask("choose", fmt.Sprintf("%d to choose from", fs.NArg()), field); code != 0 {
		return code
	}
	fmt.Println(choice)
	return 0
}

func confirmMain(args []string) int {
	fs := flag.NewFlagSet("confirm", flag.ContinueOnError)
	yes := fs.Bool("yes", false, "start on Yes instead of No")
	if fs.Parse(args) != nil || fs.NArg() == 0 {
		fmt.Fprintln(os.Stderr, "usage: ui confirm [-yes] QUESTION")
		return 2
	}
	answer := *yes
	field := huh.NewConfirm().Title(strings.Join(fs.Args(), " ")).Affirmative("Yes").Negative("No").Value(&answer)
	if code := ask("confirm", "", field); code != 0 {
		return code
	}
	if !answer {
		fmt.Fprintln(os.Stderr, "Nothing changed.")
		return 1
	}
	return 0
}

func inputMain(args []string) int {
	fs := flag.NewFlagSet("input", flag.ContinueOnError)
	placeholder := fs.String("placeholder", "", "a faint example inside the empty field")
	secret := fs.Bool("secret", false, "hide what is typed, for passwords and tokens")
	if fs.Parse(args) != nil || fs.NArg() == 0 {
		fmt.Fprintln(os.Stderr, "usage: ui input [-placeholder P] [-secret] PROMPT")
		return 2
	}
	var value string
	field := huh.NewInput().Title(strings.Join(fs.Args(), " ")).Placeholder(*placeholder).Value(&value)
	if *secret {
		field.EchoMode(huh.EchoModePassword)
	}
	if code := ask("input", "", field); code != 0 {
		return code
	}
	fmt.Println(value)
	return 0
}

func writeMain(args []string) int {
	fs := flag.NewFlagSet("write", flag.ContinueOnError)
	placeholder := fs.String("placeholder", "", "a faint example inside the empty field")
	if fs.Parse(args) != nil || fs.NArg() == 0 {
		fmt.Fprintln(os.Stderr, "usage: ui write [-placeholder P] PROMPT")
		return 2
	}
	var value string
	field := huh.NewText().Title(strings.Join(fs.Args(), " ")).Placeholder(*placeholder).Lines(6).Value(&value)
	if code := ask("write", "alt+enter for a new line", field); code != 0 {
		return code
	}
	fmt.Println(value)
	return 0
}
