package main

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"charm.land/bubbles/v2/table"
	"charm.land/lipgloss/v2"
	"github.com/charmbracelet/x/ansi"
)

func TestParseLine(t *testing.T) {
	cases := []struct {
		line string
		want row
		ok   bool
	}{
		{"ok: Proton: 10.0-3", row{good, "Proton", "10.0-3", ""}, true},
		{"fail: Nightwatch: not found -- Run: just install nightwatch", row{bad, "Nightwatch", "not found", "Run: just install nightwatch"}, true},
		{"warn: Free space: 41 GB -- keep room", row{warn, "Free space", "41 GB", "keep room"}, true},
		{"FAIL: ~/.config/x is missing; run 'just install'", row{bad, "~/.config/x is missing; run 'just install'", "", ""}, true},
		{"ok:   hx 24.07 at /usr/bin/hx", row{good, "hx 24.07 at /usr/bin/hx", "", ""}, true},
		{"info: Local IP: 192.168.1.20", row{info, "Local IP", "192.168.1.20", ""}, true},
		{"Downloading 3 packages", row{}, false},
		{"note: something", row{}, false},
		{"ok:", row{}, false},
		{"== This PC", row{}, false},
	}
	for _, c := range cases {
		got, ok := parseLine(c.line)
		if ok != c.ok || (ok && got != c.want) {
			t.Errorf("parseLine(%q) = %+v, %v; want %+v, %v", c.line, got, ok, c.want, c.ok)
		}
	}
}

func TestFormatLineRoundTrip(t *testing.T) {
	for _, r := range []row{
		{good, "Proton", "10.0-3", ""},
		{bad, "Nightwatch", "not found", "Run: just install"},
		{info, "Nothing to report", "", ""},
	} {
		got, ok := parseLine(formatLine(r))
		if !ok || got != r {
			t.Errorf("round trip of %+v gave %+v", r, got)
		}
	}
}

func TestRunCheckStatuses(t *testing.T) {
	ctx := context.Background()
	rows := runCheck(ctx, "echo 'ok: A: 1'; echo 'fail: B: 2 -- fix it'; exit 1", time.Minute)
	if len(rows) != 2 || rows[1].st != bad {
		t.Errorf("exit 1 with a fail row: %+v", rows)
	}
	rows = runCheck(ctx, "exit 1", time.Minute)
	if len(rows) != 1 || rows[0].st != bad || !strings.Contains(rows[0].value, "without saying why") {
		t.Errorf("exit 1 without rows: %+v", rows)
	}
	rows = runCheck(ctx, "echo broken >&2; exit 3", time.Minute)
	if len(rows) != 1 || rows[0].st != bad || !strings.Contains(rows[0].value, "broken") {
		t.Errorf("exit 3: %+v", rows)
	}
	rows = runCheck(ctx, "sleep 5", 100*time.Millisecond)
	if len(rows) != 1 || !strings.Contains(rows[0].value, "took longer") {
		t.Errorf("timeout: %+v", rows)
	}
	rows = runCheck(ctx, "true", time.Minute)
	if len(rows) != 1 || rows[0].st != info {
		t.Errorf("silent check: %+v", rows)
	}
}

func TestReportVerdict(t *testing.T) {
	ready := []*section{{title: "PC", rows: []row{{good, "Disk", "fine", ""}, {warn, "RAM", "8 GB", "16 GB is smoother"}}}}
	text, ok := report(ready, "Good hunt!", 60)
	if !ok || !strings.Contains(text, "✓ Ready") || strings.Contains(text, "Good hunt!") {
		t.Errorf("a warning alone keeps it ready and lists the note instead of the ready text:\n%s", text)
	}
	broken := append(ready, &section{title: "Game", rows: []row{{bad, "Files", "3 differ", "Run: just install"}}})
	text, ok = report(broken, "Good hunt!", 60)
	if ok || !strings.Contains(text, "1 thing to fix") || !strings.Contains(text, "Game · Files") {
		t.Errorf("a failure makes it not ready and names the card:\n%s", text)
	}
	for _, l := range strings.Split(text, "\n")[2:] {
		if w := lipgloss.Width(l); w != 60 {
			t.Errorf("line is %d columns, not 60: %q", w, ansi.Strip(l))
		}
	}
}

func TestPlainReport(t *testing.T) {
	text, ok := plainReport([]*section{{title: "PC", rows: []row{{bad, "Disk", "full", "free 10 GB"}}}})
	want := "== PC\nfail: Disk: full -- free 10 GB\n== not ready: 1 to fix\n"
	if ok || text != want {
		t.Errorf("plainReport = %q, %v; want %q, false", text, ok, want)
	}
}

func TestParseArguments(t *testing.T) {
	if _, err := parseSections([]string{"PC=true", "nope"}); err == nil {
		t.Error("parseSections accepted an argument without =")
	}
	if _, err := parseJobs([]string{"=true"}, "/tmp", "x"); err == nil {
		t.Error("parseJobs accepted an empty name")
	}
	jobs, err := parseJobs([]string{"my job=echo a=b"}, "/logs", "install")
	if err != nil || jobs[0].command != "echo a=b" || jobs[0].log != "/logs/install-my_job.log" {
		t.Errorf("parseJobs = %+v, %v", jobs[0], err)
	}
}

func TestTail(t *testing.T) {
	path := filepath.Join(t.TempDir(), "log")
	os.WriteFile(path, []byte("one\n\x1b[32mtwo\x1b[0m\n 10%\r 55%\r100%\n\n"), 0o644)
	if got := tail(path, 2); got != "two\n100%" {
		t.Errorf("tail = %q", got)
	}
}

func TestStartJobStatus(t *testing.T) {
	dir := t.TempDir()
	j := &job{name: "x", command: "echo warn: careful; exit 4", log: filepath.Join(dir, "x.log")}
	finish(j, startJob(context.Background(), j))
	if j.code != 4 || j.status() != bad || j.warning != "warn: careful" {
		t.Errorf("job = %+v", j)
	}
}

func TestReadTSVAndColumns(t *testing.T) {
	head, rows, err := readTSV(strings.NewReader("a\tb\n1\t" + strings.Repeat("x", 100) + "\n2\n"))
	if err != nil || len(head) != 2 || len(rows) != 2 || len(rows[1]) != 2 {
		t.Fatalf("readTSV = %v %v %v", head, rows, err)
	}
	cols := columns(head, rows, 40)
	total := 0
	for _, c := range cols {
		total += c.Width + 2
	}
	if total > 40 {
		t.Errorf("columns take %d of 40: %+v", total, cols)
	}
	if _, _, err := readTSV(strings.NewReader("")); err == nil {
		t.Error("readTSV accepted empty input")
	}
	_ = table.Row{}
}

func TestHomeShortening(t *testing.T) {
	t.Setenv("HOME", "/home/agent")
	for p, want := range map[string]string{
		"/home/agent/x":  "~/x",
		"/home/agent":    "~",
		"/home/agent2/x": "/home/agent2/x",
	} {
		if got := home(p); got != want {
			t.Errorf("home(%q) = %q, want %q", p, got, want)
		}
	}
}

func TestDurations(t *testing.T) {
	for d, want := range map[time.Duration]string{
		4 * time.Second:         "4s",
		65 * time.Second:        "1m05s",
		2300 * time.Millisecond: "2.3s",
	} {
		got := took(d)
		if d < 10*time.Second && d%time.Second != 0 {
			got = seconds(d)
		}
		if got != want {
			t.Errorf("%v gave %q, want %q", d, got, want)
		}
	}
}
