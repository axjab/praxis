// Command ui is the face of this repository: every screen a person sees when
// they run a just command. The justfile calls it through tools/ui.sh; the
// scripts in tools/ do the work and print plain lines that it draws.
//
//	ui doctor [-plain] [-ready TEXT] [-timeout D] TITLE=COMMAND...
//	    run the checks in parallel, then print one card per check and the verdict
//	ui run [-j N] [-title T] [-logs DIR] NAME=COMMAND...
//	    run jobs in parallel with a live status, then print how each one ended
//	ui pick [-title T] [-all] ITEM[=DETAIL]...     choose some; prints them, one per line
//	ui choose [-title T] ITEM[=DETAIL]...          choose one; prints it
//	ui confirm [-yes] QUESTION                     exit 0 for yes, 1 for no
//	ui input [-placeholder P] [-secret] PROMPT     prints the answer
//	ui write [-placeholder P] PROMPT               several lines; prints them
//	ui table [-title T] < rows.tsv                 browse rows; prints the chosen one
//	ui version                                     prints the hash of the sources it was built from
//
// Questions draw on stderr and print the answer on stdout, so a script can
// write chosen=$(ui pick ...). Exit statuses: 0 done, ready or yes; 1 something
// to fix, a failed job, no, or nothing chosen; 2 wrong usage or no terminal to
// ask on; 130 interrupted. Without a terminal, doctor and run print the same
// report without colours, and the questions exit 2 so the script can say which
// setting answers them in advance.
package main

import (
	"fmt"
	"os"
)

// sourceHash is set by tools/ui.sh at build time, so it can tell whether this
// binary was built from the current sources.
var sourceHash = "dev"

func main() { os.Exit(run(os.Args[1:])) }

func run(args []string) int {
	if len(args) == 0 {
		return usage()
	}
	cmd, rest := args[0], args[1:]
	switch cmd {
	case "doctor":
		return doctorMain(rest)
	case "run":
		return runMain(rest)
	case "pick":
		return pickMain(rest)
	case "choose":
		return chooseMain(rest)
	case "confirm":
		return confirmMain(rest)
	case "input":
		return inputMain(rest)
	case "write":
		return writeMain(rest)
	case "table":
		return tableMain(rest)
	case "version":
		fmt.Println(sourceHash)
		return 0
	case "-h", "--help", "help":
		return usage()
	}
	fmt.Fprintf(os.Stderr, "ui: unknown command %q\n", cmd)
	return usage()
}

func usage() int {
	fmt.Fprintln(os.Stderr, "usage: ui doctor|run|pick|choose|confirm|input|write|table|version ...")
	fmt.Fprintln(os.Stderr, "The comment at the top of tools/ui/main.go explains each one.")
	return 2
}
