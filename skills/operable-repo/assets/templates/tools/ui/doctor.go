package main

// doctor runs the checks in parallel and shows a spinner per check, then
// prints one card per check and the verdict as ordinary output, so it can be
// scrolled, copied or piped. A check is any command that prints one line per
// finding:
//
//	ok: Proton: 10.0-3
//	info: Local IP: 192.168.1.20
//	warn: Free space: 41 GB -- The game needs 35 GB; keep room for saves
//	fail: Nightwatch: not found -- Run: just install nightwatch
//
// The label ends at the first ": " and the advice starts at " -- ". Other
// lines are ignored, so a check may print what it likes on stderr. A check
// exits 0, or 1 when it found something to fix; any other status means the
// check itself broke, and that becomes a failed row too. `ui doctor -plain`
// prints the same lines back, grouped, so one doctor can be a check of another.

import (
	"bytes"
	"context"
	"errors"
	"flag"
	"fmt"
	"os"
	"os/exec"
	"os/signal"
	"strings"
	"sync"
	"syscall"
	"time"

	"charm.land/bubbles/v2/spinner"
	"charm.land/bubbles/v2/stopwatch"
	tea "charm.land/bubbletea/v2"
	"charm.land/lipgloss/v2"
	"github.com/charmbracelet/x/ansi"
)

// row is one finding. advice says what to do about a warn or bad one.
type row struct {
	st                   status
	label, value, advice string
}

type section struct {
	title, command string
	rows           []row
	done           bool
	took           time.Duration
}

func (s *section) worst() status {
	w := good
	for _, r := range s.rows {
		w = max(w, r.st)
	}
	return w
}

func doctorMain(args []string) int {
	fs := flag.NewFlagSet("doctor", flag.ContinueOnError)
	plain := fs.Bool("plain", false, "print the check lines, grouped, instead of cards")
	ready := fs.String("ready", "Nothing left to do.", "what the verdict says when nothing needs fixing")
	timeout := fs.Duration("timeout", 2*time.Minute, "how long one check may take")
	if fs.Parse(args) != nil {
		return 2
	}
	sections, err := parseSections(fs.Args())
	if err != nil {
		fmt.Fprintln(os.Stderr, "ui doctor:", err)
		return 2
	}

	if isTerminal(os.Stdout) && !*plain {
		ctx, cancel := context.WithCancel(context.Background())
		defer cancel()
		m := newDoctorModel(ctx, cancel, sections, *timeout)
		if _, err := tea.NewProgram(m).Run(); err != nil {
			fmt.Fprintln(os.Stderr, "ui doctor:", err)
			return 1
		}
		if m.interrupted {
			return 130
		}
	} else {
		ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
		defer stop()
		checkAll(ctx, sections, *timeout)
		if ctx.Err() != nil {
			return 130
		}
	}

	var ok bool
	if *plain {
		var text string
		text, ok = plainReport(sections)
		fmt.Print(text)
	} else {
		var text string
		text, ok = report(sections, *ready, width(os.Stdout))
		lipgloss.Println(text) // drops the colours the output cannot show
	}
	if !ok {
		return 1
	}
	return 0
}

// parseSections reads TITLE=COMMAND arguments, in the order the cards appear.
func parseSections(args []string) ([]*section, error) {
	if len(args) == 0 {
		return nil, errors.New("name at least one check: TITLE=COMMAND")
	}
	var out []*section
	for _, a := range args {
		title, command, ok := strings.Cut(a, "=")
		if !ok || strings.TrimSpace(title) == "" || strings.TrimSpace(command) == "" {
			return nil, fmt.Errorf("%q is not TITLE=COMMAND", a)
		}
		out = append(out, &section{title: strings.TrimSpace(title), command: command})
	}
	return out, nil
}

// parseLine reads one finding; ok is false for any other line.
func parseLine(line string) (r row, ok bool) {
	kind, rest, found := strings.Cut(strings.TrimSpace(line), ":")
	if !found {
		return row{}, false
	}
	switch strings.ToLower(kind) {
	case "ok":
		r.st = good
	case "info":
		r.st = info
	case "warn":
		r.st = warn
	case "fail":
		r.st = bad
	default:
		return row{}, false
	}
	rest, r.advice, _ = strings.Cut(strings.TrimSpace(rest), " -- ")
	if label, value, found := strings.Cut(rest, ": "); found {
		r.label, r.value = label, value
	} else {
		r.label = rest
	}
	r.label, r.value, r.advice = strings.TrimSpace(r.label), strings.TrimSpace(r.value), strings.TrimSpace(r.advice)
	return r, r.label != ""
}

// formatLine is parseLine backwards.
func formatLine(r row) string {
	kind := map[status]string{good: "ok", info: "info", warn: "warn", bad: "fail"}[r.st]
	s := kind + ": " + r.label
	if r.value != "" {
		s += ": " + r.value
	}
	if r.advice != "" {
		s += " -- " + r.advice
	}
	return s
}

// runCheck runs one check in its own process group, so that stopping doctor
// also stops whatever the check started.
func runCheck(ctx context.Context, command string, timeout time.Duration) []row {
	ctx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()
	var stdout, stderr bytes.Buffer
	cmd := exec.CommandContext(ctx, "bash", "-c", command)
	cmd.Stdout, cmd.Stderr = &stdout, &stderr
	cmd.SysProcAttr = &syscall.SysProcAttr{Setpgid: true}
	cmd.Cancel = func() error { return syscall.Kill(-cmd.Process.Pid, syscall.SIGTERM) }
	cmd.WaitDelay = 2 * time.Second
	err := cmd.Run()

	var rows []row
	failed := false
	for _, l := range strings.Split(stdout.String(), "\n") {
		if r, ok := parseLine(l); ok {
			rows = append(rows, r)
			failed = failed || r.st == bad
		}
	}
	again := "Run it alone to see why: " + command
	var exit *exec.ExitError
	switch {
	case errors.Is(ctx.Err(), context.DeadlineExceeded):
		rows = append(rows, row{bad, "Check", "took longer than " + took(timeout), again})
	case err == nil:
	case errors.As(err, &exit) && exit.ExitCode() == 1:
		if !failed {
			rows = append(rows, row{bad, "Check", "exited 1 without saying why", again})
		}
	default:
		rows = append(rows, row{bad, "Check", "broke: " + lastLine(stderr.String(), err.Error()), again})
	}
	if len(rows) == 0 {
		rows = append(rows, row{info, "Nothing to report", "", ""})
	}
	return rows
}

// lastLine is the last non-empty line of s without colours, or fallback.
func lastLine(s, fallback string) string {
	lines := strings.Split(strings.TrimSpace(ansi.Strip(s)), "\n")
	if l := strings.TrimSpace(lines[len(lines)-1]); l != "" {
		return l
	}
	return fallback
}

// checkAll runs every check at once, for output that is not a terminal.
func checkAll(ctx context.Context, sections []*section, timeout time.Duration) {
	var wg sync.WaitGroup
	for _, s := range sections {
		wg.Add(1)
		go func() {
			defer wg.Done()
			t0 := time.Now()
			s.rows = runCheck(ctx, s.command, timeout)
			s.took, s.done = time.Since(t0), true
		}()
	}
	wg.Wait()
}

type checkDone struct {
	i    int
	rows []row
	took time.Duration
}

// doctorModel is the live view: one line per check while they run. It clears
// itself at the end, because the report that follows can be taller than the
// terminal, and a live view would cut off its top.
type doctorModel struct {
	ctx         context.Context
	cancel      context.CancelFunc
	sections    []*section
	timeout     time.Duration
	spin        spinner.Model
	watch       stopwatch.Model
	left        int
	interrupted bool
}

func newDoctorModel(ctx context.Context, cancel context.CancelFunc, sections []*section, timeout time.Duration) *doctorModel {
	return &doctorModel{
		ctx: ctx, cancel: cancel, sections: sections, timeout: timeout, left: len(sections),
		spin:  spinner.New(spinner.WithSpinner(spinner.Dot), spinner.WithStyle(st.accent)),
		watch: stopwatch.New(stopwatch.WithInterval(100 * time.Millisecond)),
	}
}

func (m *doctorModel) Init() tea.Cmd {
	cmds := []tea.Cmd{m.spin.Tick, m.watch.Start()}
	for i, s := range m.sections {
		cmds = append(cmds, func() tea.Msg {
			t0 := time.Now()
			return checkDone{i, runCheck(m.ctx, s.command, m.timeout), time.Since(t0)}
		})
	}
	return tea.Batch(cmds...)
}

func (m *doctorModel) Update(msg tea.Msg) (tea.Model, tea.Cmd) {
	var cmd tea.Cmd
	switch msg := msg.(type) {
	case tea.KeyPressMsg:
		switch msg.String() {
		case "ctrl+c", "esc", "q":
			m.interrupted = true
			m.cancel()
			return m, tea.Quit
		}
	case checkDone:
		s := m.sections[msg.i]
		s.rows, s.took, s.done = msg.rows, msg.took, true
		if m.left--; m.left == 0 {
			return m, tea.Quit
		}
	case spinner.TickMsg:
		m.spin, cmd = m.spin.Update(msg)
	default:
		m.watch, cmd = m.watch.Update(msg)
	}
	return m, cmd
}

func (m *doctorModel) View() tea.View {
	if m.left == 0 || m.interrupted {
		return tea.NewView("")
	}
	var b strings.Builder
	done := len(m.sections) - m.left
	b.WriteString(header("doctor", fmt.Sprintf("%d of %d checks · %s", done, len(m.sections), seconds(m.watch.Elapsed()))) + "\n\n")
	for _, s := range m.sections {
		if s.done {
			b.WriteString("  " + mark(s.worst()) + " " + st.name.Render(s.title) + st.faint.Render(" "+seconds(s.took)) + "\n")
		} else {
			b.WriteString("  " + m.spin.View() + st.name.Render(s.title) + "\n")
		}
	}
	b.WriteString("\n" + st.faint.Render("  q stops"))
	return tea.NewView(b.String())
}

// seconds is a running time with tenths: 2.3s, then 1m05s.
func seconds(d time.Duration) string {
	if d < time.Minute {
		return fmt.Sprintf("%.1fs", d.Seconds())
	}
	return took(d)
}

// report renders one card per check, then the verdict with everything there
// is to do. ready is false when something must be fixed.
func report(sections []*section, readyText string, w int) (text string, ready bool) {
	var fixes, notes []row
	out := []string{header("doctor", plural(len(sections), "check")), ""}
	for _, s := range sections {
		var lines []string
		for _, r := range s.rows {
			lines = append(lines, renderRow(r, w-4))
			r.label = s.title + " · " + r.label // the to-do list names the card
			switch r.st {
			case bad:
				fixes = append(fixes, r)
			case warn:
				notes = append(notes, r)
			}
		}
		out = append(out, card(st.name.Render(s.title), lines, w, st.faint))
	}
	return strings.Join(append(out, verdict(fixes, notes, readyText, w)), "\n"), len(fixes) == 0
}

// renderRow is a mark, a label and a value on one line, cut to fit.
func renderRow(r row, w int) string {
	if r.value == "" {
		return ansi.Truncate(mark(r.st)+" "+r.label, w, "…")
	}
	value := r.value
	switch r.st {
	case warn:
		value = st.warn.Render(value)
	case bad:
		value = st.bad.Render(value)
	}
	return ansi.Truncate(mark(r.st)+" "+st.faint.Render(pad(r.label, labelWidth))+" "+value, w, "…")
}

func verdict(fixes, notes []row, readyText string, w int) string {
	title, frame := st.ok.Bold(true).Render("✓ Ready"), st.ok
	if n := len(fixes); n > 0 {
		things := "things"
		if n == 1 {
			things = "thing"
		}
		title, frame = st.bad.Bold(true).Render(fmt.Sprintf("✗ Not ready yet · %d %s to fix", n, things)), st.bad
	}
	var lines []string
	for i, r := range fixes {
		lines = append(lines, todo(st.bad.Render(fmt.Sprintf("%d.", i+1)), r, w-4)...)
	}
	if len(fixes) > 0 && len(notes) > 0 {
		lines = append(lines, "")
	}
	for _, r := range notes {
		lines = append(lines, todo(st.warn.Render("! "), r, w-4)...)
	}
	if len(lines) == 0 {
		lines = []string{readyText}
	}
	return card(title, lines, w, frame)
}

// todo is a bold label with its advice wrapped underneath.
func todo(prefix string, r row, w int) []string {
	label := r.label
	if r.value != "" {
		label += ": " + r.value
	}
	lines := []string{ansi.Truncate(prefix+" "+st.name.Render(label), w, "…")}
	if r.advice == "" {
		return lines
	}
	for _, l := range strings.Split(ansi.Wrap(r.advice, w-3, ""), "\n") {
		lines = append(lines, "   "+l)
	}
	return lines
}

// plainReport prints the findings back as check lines, a group per check,
// then the verdict: easy to read for a script, an agent or another doctor.
func plainReport(sections []*section) (text string, ready bool) {
	var b strings.Builder
	fixes := 0
	for _, s := range sections {
		fmt.Fprintf(&b, "== %s\n", s.title)
		for _, r := range s.rows {
			b.WriteString(formatLine(r) + "\n")
			if r.st == bad {
				fixes++
			}
		}
	}
	if fixes == 0 {
		b.WriteString("== ready\n")
	} else {
		fmt.Fprintf(&b, "== not ready: %d to fix\n", fixes)
	}
	return b.String(), fixes == 0
}
