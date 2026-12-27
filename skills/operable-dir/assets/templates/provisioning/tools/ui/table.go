package main

// table shows tab-separated rows from stdin (the first line holds the column
// names) as a table to move through and filter, and prints the chosen row on
// stdout, tab-separated. Scripts use it to let a person browse records, logs
// or components and pick one: line=$(list_things | ui table -title Things).

import (
	"bufio"
	"flag"
	"fmt"
	"io"
	"os"
	"strings"

	"charm.land/bubbles/v2/help"
	"charm.land/bubbles/v2/key"
	"charm.land/bubbles/v2/table"
	"charm.land/bubbles/v2/textinput"
	tea "charm.land/bubbletea/v2"
	"charm.land/lipgloss/v2"
	"github.com/charmbracelet/x/term"
)

const maxColumn = 40

func tableMain(args []string) int {
	fs := flag.NewFlagSet("table", flag.ContinueOnError)
	title := fs.String("title", "Rows", "what the rows are")
	if fs.Parse(args) != nil || fs.NArg() > 0 {
		fmt.Fprintln(os.Stderr, "usage: list-something | ui table [-title T]")
		return 2
	}
	if term.IsTerminal(os.Stdin.Fd()) {
		fmt.Fprintln(os.Stderr, "ui table: pipe tab-separated rows into it; the first line names the columns")
		return 2
	}
	head, rows, err := readTSV(os.Stdin)
	if err != nil {
		fmt.Fprintln(os.Stderr, "ui table:", err)
		return 2
	}
	if len(rows) == 0 {
		fmt.Fprintln(os.Stderr, "Nothing to show.")
		return 1
	}
	if !isTerminal(os.Stderr) {
		return noTerminal("table")
	}
	m := newTableModel(*title, head, rows)
	if _, err := tea.NewProgram(m, tea.WithOutput(os.Stderr)).Run(); err != nil {
		fmt.Fprintln(os.Stderr, "ui table:", err)
		return 1
	}
	switch {
	case m.interrupted:
		return 130
	case m.chosen == nil:
		return 1
	}
	fmt.Println(strings.Join(m.chosen, "\t"))
	return 0
}

func readTSV(r io.Reader) (head []string, rows []table.Row, err error) {
	sc := bufio.NewScanner(r)
	sc.Buffer(make([]byte, 64<<10), 4<<20)
	for sc.Scan() {
		cells := strings.Split(strings.TrimRight(sc.Text(), "\r"), "\t")
		if head == nil {
			head = cells
			continue
		}
		for len(cells) < len(head) {
			cells = append(cells, "")
		}
		rows = append(rows, table.Row(cells[:len(head)]))
	}
	if head == nil && sc.Err() == nil {
		return nil, nil, fmt.Errorf("no input: the first line must name the columns")
	}
	return head, rows, sc.Err()
}

type tableKeys struct {
	move, filter, choose, clear, quit key.Binding
}

func (k tableKeys) ShortHelp() []key.Binding {
	return []key.Binding{k.move, k.filter, k.choose, k.clear, k.quit}
}

func (k tableKeys) FullHelp() [][]key.Binding { return [][]key.Binding{k.ShortHelp()} }

type tableModel struct {
	title       string
	head        []string
	all         []table.Row
	t           table.Model
	filter      textinput.Model
	filtering   bool
	help        help.Model
	keys        tableKeys
	chosen      table.Row
	interrupted bool
	width       int
	height      int
}

func newTableModel(title string, head []string, rows []table.Row) *tableModel {
	s := table.DefaultStyles()
	s.Header = s.Header.Foreground(pink).BorderStyle(lipgloss.NormalBorder()).BorderBottom(true).BorderForeground(gray)
	s.Selected = s.Selected.Foreground(cream).Background(purple)
	f := textinput.New()
	f.Prompt = "/ "
	f.Placeholder = "type to filter"
	h := help.New()
	h.Styles = help.DefaultDarkStyles()
	m := &tableModel{
		title: title, head: head, all: rows, filter: f, help: h,
		// Columns before rows: the table draws its rows as soon as it has them.
		t: table.New(table.WithColumns(columns(head, rows, width(os.Stderr))), table.WithRows(rows),
			table.WithFocused(true), table.WithStyles(s)),
		keys: tableKeys{
			move:   key.NewBinding(key.WithKeys("up", "down"), key.WithHelp("↑/↓", "move")),
			filter: key.NewBinding(key.WithKeys("/"), key.WithHelp("/", "filter")),
			choose: key.NewBinding(key.WithKeys("enter"), key.WithHelp("enter", "choose")),
			clear:  key.NewBinding(key.WithKeys("esc"), key.WithHelp("esc", "clear filter")),
			quit:   key.NewBinding(key.WithKeys("q", "ctrl+c"), key.WithHelp("q", "quit")),
		},
		width: width(os.Stderr), height: 24,
	}
	m.layout()
	return m
}

// layout fits the columns and the table to the terminal.
func (m *tableModel) layout() {
	m.t.SetColumns(columns(m.head, m.all, m.width))
	m.t.SetWidth(m.width)
	m.t.SetHeight(max(3, min(len(m.all)+2, m.height-8, 17)))
}

// columns sizes each column to its content, then narrows the widest ones
// until the table fits in w columns.
func columns(head []string, rows []table.Row, w int) []table.Column {
	widths := make([]int, len(head))
	for i, h := range head {
		widths[i] = lipgloss.Width(h)
	}
	for _, r := range rows {
		for i, c := range r {
			widths[i] = max(widths[i], min(lipgloss.Width(c), maxColumn))
		}
	}
	room := w - 2*len(widths) // one space of padding on both sides of each cell
	for sum(widths) > room {
		widest := 0
		for i := range widths {
			if widths[i] > widths[widest] {
				widest = i
			}
		}
		if widths[widest] <= 4 {
			break
		}
		widths[widest]--
	}
	cols := make([]table.Column, len(head))
	for i, h := range head {
		cols[i] = table.Column{Title: h, Width: widths[i]}
	}
	return cols
}

func sum(xs []int) int {
	n := 0
	for _, x := range xs {
		n += x
	}
	return n
}

// applyFilter keeps the rows with the filter text in any cell.
func (m *tableModel) applyFilter() {
	q := strings.ToLower(strings.TrimSpace(m.filter.Value()))
	if q == "" {
		m.t.SetRows(m.all)
		return
	}
	var rows []table.Row
	for _, r := range m.all {
		if strings.Contains(strings.ToLower(strings.Join(r, "\t")), q) {
			rows = append(rows, r)
		}
	}
	m.t.SetRows(rows)
	m.t.SetCursor(0)
}

func (m *tableModel) Init() tea.Cmd { return nil }

func (m *tableModel) Update(msg tea.Msg) (tea.Model, tea.Cmd) {
	var cmd tea.Cmd
	switch msg := msg.(type) {
	case tea.WindowSizeMsg:
		m.width, m.height = clampWidth(msg.Width), msg.Height
		m.layout()
		return m, nil
	case tea.KeyPressMsg:
		switch msg.String() {
		case "ctrl+c":
			m.interrupted = true
			return m, tea.Quit
		case "enter":
			if len(m.t.Rows()) > 0 {
				m.chosen = m.t.SelectedRow()
				return m, tea.Quit
			}
			return m, nil
		case "esc":
			if m.filtering || m.filter.Value() != "" {
				m.filtering = false
				m.filter.Blur()
				m.filter.SetValue("")
				m.applyFilter()
				m.t.Focus()
				return m, nil
			}
			return m, tea.Quit
		}
		if m.filtering {
			m.filter, cmd = m.filter.Update(msg)
			m.applyFilter()
			return m, cmd
		}
		switch msg.String() {
		case "q":
			return m, tea.Quit
		case "/":
			m.filtering = true
			m.t.Blur()
			return m, m.filter.Focus()
		}
	}
	m.t, cmd = m.t.Update(msg)
	return m, cmd
}

func (m *tableModel) View() tea.View {
	if m.chosen != nil || m.interrupted {
		return tea.NewView("")
	}
	shown, all := len(m.t.Rows()), len(m.all)
	detail := fmt.Sprintf("%s · %d rows", m.title, all)
	if shown != all {
		detail = fmt.Sprintf("%s · %d of %d rows", m.title, shown, all)
	}
	var b strings.Builder
	b.WriteString(header("table", detail) + "\n\n")
	b.WriteString(m.t.View() + "\n\n")
	if m.filtering || m.filter.Value() != "" {
		b.WriteString("  " + m.filter.View() + "\n")
	}
	b.WriteString("  " + m.help.View(m.keys))
	return tea.NewView(b.String())
}
