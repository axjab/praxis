package main

import (
	"fmt"
	"os"
	"strings"
	"time"

	"charm.land/lipgloss/v2"
	"github.com/charmbracelet/x/ansi"
	"github.com/charmbracelet/x/term"
)

// repoName is the badge at the top of every screen.
const repoName = "REPO_NAME"

// The Charm palette, shared by every repository of this shape. It is drawn
// for a dark background and needs no adaptive colours.
var (
	purple = lipgloss.Color("#7D56F4")
	pink   = lipgloss.Color("#F25D94")
	mint   = lipgloss.Color("#04B575")
	amber  = lipgloss.Color("#FFB86C")
	red    = lipgloss.Color("#FF5F5F")
	gray   = lipgloss.Color("#767676")
	cream  = lipgloss.Color("#FFFDF5")
)

const (
	maxWidth   = 84 // wider lines are harder to read
	minWidth   = 32
	labelWidth = 14
)

type styles struct {
	badge, accent, name, ok, warn, bad, faint lipgloss.Style
}

var st = styles{
	badge:  lipgloss.NewStyle().Bold(true).Foreground(cream).Background(purple).Padding(0, 1),
	accent: lipgloss.NewStyle().Bold(true).Foreground(pink),
	name:   lipgloss.NewStyle().Bold(true),
	ok:     lipgloss.NewStyle().Foreground(mint),
	warn:   lipgloss.NewStyle().Foreground(amber),
	bad:    lipgloss.NewStyle().Foreground(red),
	faint:  lipgloss.NewStyle().Foreground(gray),
}

// status is how a check row or a job ended. The order matters: worse is larger.
type status int

const (
	info status = iota // a fact with nothing to judge
	good
	warn
	bad
)

// header is the badge line above every screen: repo, command, detail.
func header(command, detail string) string {
	h := st.badge.Render(repoName) + " " + st.accent.Render(command)
	if detail != "" {
		h += st.faint.Render(" · " + detail)
	}
	return h
}

func mark(s status) string {
	switch s {
	case good:
		return st.ok.Render("✓")
	case warn:
		return st.warn.Render("!")
	case bad:
		return st.bad.Render("✗")
	}
	return st.faint.Render("·")
}

// card draws a rounded box with its title in the top border. Every line must
// already fit in width-4 columns: two borders and two spaces.
func card(title string, lines []string, width int, frame lipgloss.Style) string {
	title = ansi.Truncate(title, width-6, "…")
	fill := max(0, width-5-lipgloss.Width(title))
	out := []string{frame.Render("╭─") + " " + title + " " + frame.Render(strings.Repeat("─", fill)+"╮")}
	for _, l := range lines {
		out = append(out, frame.Render("│")+" "+pad(l, width-4)+" "+frame.Render("│"))
	}
	return strings.Join(append(out, frame.Render("╰"+strings.Repeat("─", width-2)+"╯")), "\n")
}

// pad fills s with spaces to n columns, counting what the terminal shows.
func pad(s string, n int) string {
	return s + strings.Repeat(" ", max(0, n-lipgloss.Width(s)))
}

// isTerminal is true when f is a terminal that can draw colours and redraws.
func isTerminal(f *os.File) bool {
	return term.IsTerminal(f.Fd()) && os.Getenv("TERM") != "dumb"
}

// width is the terminal width of f, clamped to what reads well.
func width(f *os.File) int {
	w := 80
	if isTerminal(f) {
		if tw, _, err := term.GetSize(f.Fd()); err == nil && tw > 0 {
			w = tw
		}
	}
	return clampWidth(w)
}

func clampWidth(w int) int { return max(minWidth, min(w, maxWidth)) }

// home writes a path under the home folder as ~/..., which also keeps the
// user name out of reports that get shared.
func home(p string) string {
	if h, err := os.UserHomeDir(); err == nil && h != "" && (p == h || strings.HasPrefix(p, h+string(os.PathSeparator))) {
		return "~" + p[len(h):]
	}
	return p
}

// took is a duration the way a person says it: 4s, 1m05s.
func took(d time.Duration) string {
	s := int(d.Round(time.Second) / time.Second)
	if s < 60 {
		return fmt.Sprintf("%ds", s)
	}
	return fmt.Sprintf("%dm%02ds", s/60, s%60)
}

// plural is "1 check" or "3 checks".
func plural(n int, thing string) string {
	if n == 1 {
		return "1 " + thing
	}
	return fmt.Sprintf("%d %ss", n, thing)
}

// noTerminal explains why a question cannot be asked, and exits 2, so the
// calling script can name the setting that answers it in advance.
func noTerminal(command string) int {
	fmt.Fprintf(os.Stderr, "ui %s: no terminal to ask on; answer in advance instead (see the command's help)\n", command)
	return 2
}
