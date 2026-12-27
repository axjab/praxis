package main

// run starts jobs in parallel, at most -j at a time, each in its own process
// group with stdin closed and its output in a log file. On a terminal it
// shows a progress bar, a stopwatch and one line per job with its latest
// output; afterwards, and without a terminal, it prints one line per job and
// the end of the log of each one that failed. A line that starts with
// "warn:" in a job's output marks the job with "!".

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"syscall"
	"time"

	"charm.land/bubbles/v2/progress"
	"charm.land/bubbles/v2/spinner"
	"charm.land/bubbles/v2/stopwatch"
	tea "charm.land/bubbletea/v2"
	"charm.land/lipgloss/v2"
	"github.com/charmbracelet/x/ansi"
)

type jobState int

const (
	waiting jobState = iota
	running
	finished
)

type job struct {
	name, command, log string
	state              jobState
	start, end         time.Time
	code               int // exit status; -1 when it could not start or was killed
	last, warning      string
}

func (j *job) status() status {
	switch {
	case j.state != finished:
		return info
	case j.code != 0:
		return bad
	case j.warning != "":
		return warn
	}
	return good
}

func runMain(args []string) int {
	fs := flag.NewFlagSet("run", flag.ContinueOnError)
	jobs := fs.Int("j", 5, "how many jobs run at once")
	title := fs.String("title", "run", "what the jobs do, for the header and the log names, e.g. install")
	logs := fs.String("logs", defaultLogs(), "folder for one log file per job")
	if fs.Parse(args) != nil {
		return 2
	}
	if *jobs < 1 {
		fmt.Fprintln(os.Stderr, "ui run: -j must be at least 1")
		return 2
	}
	list, err := parseJobs(fs.Args(), *logs, *title)
	if err == nil {
		err = os.MkdirAll(*logs, 0o755)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, "ui run:", err)
		return 2
	}

	t0 := time.Now()
	if isTerminal(os.Stdout) {
		ctx, cancel := context.WithCancel(context.Background())
		defer cancel()
		m := newRunModel(ctx, cancel, *title, list, *jobs)
		if _, err := tea.NewProgram(m).Run(); err != nil {
			fmt.Fprintln(os.Stderr, "ui run:", err)
			return 1
		}
		if m.interrupted {
			fmt.Fprintln(os.Stderr, "Stopped. Logs: "+home(*logs))
			return 130
		}
		for _, j := range list {
			lipgloss.Println(summary(j, *title))
		}
	} else {
		ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
		defer stop()
		runPlain(ctx, list, *jobs, *title)
		if ctx.Err() != nil {
			return 130
		}
	}
	return total(list, time.Since(t0))
}

func defaultLogs() string {
	dir := os.Getenv("XDG_STATE_HOME")
	if !filepath.IsAbs(dir) {
		h, _ := os.UserHomeDir()
		dir = filepath.Join(h, ".local", "state")
	}
	return filepath.Join(dir, repoName, "logs")
}

var unsafeName = regexp.MustCompile(`[^A-Za-z0-9._-]+`)

func parseJobs(args []string, logs, title string) ([]*job, error) {
	if len(args) == 0 {
		return nil, errors.New("name at least one job: NAME=COMMAND")
	}
	var out []*job
	for _, a := range args {
		name, command, ok := strings.Cut(a, "=")
		if !ok || strings.TrimSpace(name) == "" || strings.TrimSpace(command) == "" {
			return nil, fmt.Errorf("%q is not NAME=COMMAND", a)
		}
		log := filepath.Join(logs, unsafeName.ReplaceAllString(title+"-"+name, "_")+".log")
		out = append(out, &job{name: strings.TrimSpace(name), command: command, log: log})
	}
	return out, nil
}

// startJob runs one job to the end and returns its exit status. Its stdin is
// closed: a job must never wait for an answer nobody can see.
func startJob(ctx context.Context, j *job) int {
	f, err := os.Create(j.log)
	if err != nil {
		j.last = err.Error()
		return -1
	}
	defer f.Close()
	cmd := exec.CommandContext(ctx, "bash", "-c", j.command)
	cmd.Stdout, cmd.Stderr = f, f
	cmd.SysProcAttr = &syscall.SysProcAttr{Setpgid: true}
	cmd.Cancel = func() error { return syscall.Kill(-cmd.Process.Pid, syscall.SIGTERM) }
	cmd.WaitDelay = 5 * time.Second
	err = cmd.Run()
	var exit *exec.ExitError
	switch {
	case err == nil:
		return 0
	case errors.As(err, &exit):
		return exit.ExitCode()
	}
	fmt.Fprintln(f, "ui run:", err)
	return -1
}

// finish records how a job ended, from its exit status and its log.
func finish(j *job, code int) {
	j.state, j.code, j.end = finished, code, time.Now()
	j.last = tail(j.log, 1)
	for _, l := range strings.Split(tail(j.log, 200), "\n") {
		if strings.HasPrefix(l, "warn:") {
			j.warning = l
			break
		}
	}
}

// tail is the last n non-empty lines of a log, without colours.
func tail(path string, n int) string {
	f, err := os.Open(path)
	if err != nil {
		return ""
	}
	defer f.Close()
	const chunk = 16 << 10
	if info, err := f.Stat(); err == nil && info.Size() > chunk {
		f.Seek(-chunk, io.SeekEnd)
	}
	data, _ := io.ReadAll(f)
	var lines []string
	for _, l := range strings.Split(ansi.Strip(string(data)), "\n") {
		// A progress meter rewrites its line with \r; keep what it shows last.
		if i := strings.LastIndex(l, "\r"); i >= 0 {
			l = l[i+1:]
		}
		if strings.TrimSpace(l) != "" {
			lines = append(lines, l)
		}
	}
	return strings.Join(lines[max(0, len(lines)-n):], "\n")
}

// runPlain is run without a terminal: a line per job as it ends.
func runPlain(ctx context.Context, list []*job, jobs int, title string) {
	var wg sync.WaitGroup
	var mu sync.Mutex
	slots := make(chan struct{}, jobs)
	for _, j := range list {
		wg.Add(1)
		go func() {
			defer wg.Done()
			slots <- struct{}{}
			defer func() { <-slots }()
			j.state, j.start = running, time.Now()
			code := startJob(ctx, j)
			mu.Lock()
			defer mu.Unlock()
			finish(j, code)
			lipgloss.Println(summary(j, title))
		}()
	}
	wg.Wait()
}

// summary is how one job ended; a failed one also shows the end of its log.
func summary(j *job, title string) string {
	line := fmt.Sprintf("%s %s %s %s", mark(j.status()), st.name.Render(pad(j.name, 12)), st.faint.Render(title), took(j.end.Sub(j.start)))
	switch j.status() {
	case warn:
		return line + "  " + st.warn.Render(j.warning)
	case bad:
		var b strings.Builder
		b.WriteString(fmt.Sprintf("%s %s %s", mark(bad), st.name.Render(pad(j.name, 12)), st.bad.Render("failed after "+took(j.end.Sub(j.start)))))
		for _, l := range strings.Split(tail(j.log, 10), "\n") {
			b.WriteString("\n    " + st.faint.Render(l))
		}
		b.WriteString("\n  log: " + home(j.log))
		return b.String()
	}
	return line
}

// total prints the last line and returns the exit status for all jobs.
func total(list []*job, d time.Duration) int {
	var failed []string
	for _, j := range list {
		if j.status() == bad {
			failed = append(failed, j.name)
		}
	}
	n := len(list)
	if len(failed) > 0 {
		lipgloss.Fprintln(os.Stderr, st.bad.Render(fmt.Sprintf("%d/%d done in %s; failed: %s", n-len(failed), n, took(d), strings.Join(failed, " "))))
		return 1
	}
	lipgloss.Println(st.ok.Render(fmt.Sprintf("%d/%d done in %s", n, n, took(d))))
	return 0
}

type jobDone struct{ i, code int }

type pollMsg struct{}

type quitMsg struct{}

type runModel struct {
	ctx                    context.Context
	cancel                 context.CancelFunc
	title                  string
	jobs                   []*job
	max, active, done      int
	spin                   spinner.Model
	bar                    progress.Model
	watch                  stopwatch.Model
	width, nameWidth       int
	interrupted, finishing bool
}

func newRunModel(ctx context.Context, cancel context.CancelFunc, title string, list []*job, jobs int) *runModel {
	m := &runModel{
		ctx: ctx, cancel: cancel, title: title, jobs: list, max: jobs, width: width(os.Stdout),
		spin: spinner.New(spinner.WithSpinner(spinner.Dot), spinner.WithStyle(st.accent)),
		// A quicker spring than the default, so the bar settles before anyone waits for it.
		bar:   progress.New(progress.WithColors(purple, pink), progress.WithScaled(true), progress.WithSpringOptions(40, 1)),
		watch: stopwatch.New(stopwatch.WithInterval(100 * time.Millisecond)),
	}
	for _, j := range list {
		m.nameWidth = max(m.nameWidth, min(lipgloss.Width(j.name), 16))
	}
	m.bar.SetWidth(m.width - 4)
	return m
}

func poll() tea.Cmd {
	return tea.Tick(200*time.Millisecond, func(time.Time) tea.Msg { return pollMsg{} })
}

func (m *runModel) Init() tea.Cmd {
	return tea.Batch(append(m.startNext(), m.spin.Tick, m.watch.Start(), poll())...)
}

// startNext fills the free slots with waiting jobs.
func (m *runModel) startNext() []tea.Cmd {
	var cmds []tea.Cmd
	for i, j := range m.jobs {
		if m.active >= m.max {
			break
		}
		if j.state != waiting {
			continue
		}
		j.state, j.start = running, time.Now()
		m.active++
		cmds = append(cmds, func() tea.Msg { return jobDone{i, startJob(m.ctx, j)} })
	}
	return cmds
}

func (m *runModel) Update(msg tea.Msg) (tea.Model, tea.Cmd) {
	var cmd tea.Cmd
	switch msg := msg.(type) {
	case tea.KeyPressMsg:
		if msg.String() == "ctrl+c" {
			m.interrupted = true
			m.cancel()
			return m, tea.Quit
		}
	case tea.WindowSizeMsg:
		m.width = clampWidth(msg.Width)
		m.bar.SetWidth(m.width - 4)
	case jobDone:
		finish(m.jobs[msg.i], msg.code)
		m.active--
		m.done++
		cmds := append(m.startNext(), m.bar.SetPercent(float64(m.done)/float64(len(m.jobs))))
		if m.done == len(m.jobs) {
			// Let the bar settle at 100% before the summary replaces it.
			m.finishing = true
			cmds = append(cmds, tea.Tick(1500*time.Millisecond, func(time.Time) tea.Msg { return quitMsg{} }))
		}
		return m, tea.Batch(cmds...)
	case progress.FrameMsg:
		m.bar, cmd = m.bar.Update(msg)
		if m.finishing && !m.bar.IsAnimating() {
			return m, tea.Quit
		}
	case quitMsg:
		return m, tea.Quit
	case pollMsg:
		for _, j := range m.jobs {
			if j.state == running {
				j.last = tail(j.log, 1)
			}
		}
		return m, poll()
	case spinner.TickMsg:
		m.spin, cmd = m.spin.Update(msg)
	default:
		m.watch, cmd = m.watch.Update(msg)
	}
	return m, cmd
}

func (m *runModel) View() tea.View {
	if m.interrupted || (m.finishing && !m.bar.IsAnimating()) {
		return tea.NewView("")
	}
	var b strings.Builder
	detail := fmt.Sprintf("%d of %d done · %s", m.done, len(m.jobs), seconds(m.watch.Elapsed()))
	b.WriteString(header(m.title, detail) + "\n\n  " + m.bar.View() + "\n\n")
	for _, j := range m.jobs {
		name := st.name.Render(pad(ansi.Truncate(j.name, m.nameWidth, "…"), m.nameWidth))
		var line string
		switch j.state {
		case waiting:
			line = "  " + mark(info) + " " + name + "  " + st.faint.Render("waiting")
		case running:
			line = "  " + m.spin.View() + name + "  " + seconds(time.Since(j.start)) + "  " + st.faint.Render(j.last)
		default:
			line = "  " + mark(j.status()) + " " + name + "  " + st.faint.Render(took(j.end.Sub(j.start)))
			if j.status() == bad {
				line += "  " + st.bad.Render("failed")
			}
		}
		b.WriteString(ansi.Truncate(line, m.width, "…") + "\n")
	}
	b.WriteString("\n" + st.faint.Render(fmt.Sprintf("  %d at a time · ctrl+c stops all", m.max)))
	return tea.NewView(b.String())
}
