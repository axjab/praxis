---
name: bash-style
description: House style for Bash. Use whenever writing, editing, refactoring, or reviewing a Bash script, including entrypoints, installers, bootstrap scripts, and small utilities.
---

# Bash style

Write scripts that can be understood by reading `main` alone. Apply these
rules to every new Bash script and to the code you change in existing ones.
Instructions from the user or the project take precedence.

## Shape

Order every executable script like this:

1. Shebang, one comment saying what the script is for, `set -euo pipefail`.
2. Constants and user-editable settings, if any.
3. `main()`.
4. Functions, in the order `main` first calls them. A helper follows the
   function that uses it.
5. The source guard, so tests can load the functions without running them.

```bash
#!/usr/bin/env bash
# Start the notes service with its data directory ready.
set -euo pipefail

readonly DATA_DIR=/var/lib/notes
readonly CONFIG=/etc/notes/config.toml

main() {
    require_root
    require_config
    prepare_data_directory
    start_notes_server
}

require_root() {
    if [[ $(id -u) != 0 ]]; then
        echo 'Run this script as root.' >&2
        exit 1
    fi
}

require_config() {
    if [[ ! -s "$CONFIG" ]]; then
        echo "Missing or empty config: $CONFIG. Create it, then run again." >&2
        exit 1
    fi
}

prepare_data_directory() {
    # The service drops privileges, so it must own its data directory.
    install -d -m 0750 -o notes -g notes "$DATA_DIR"
}

start_notes_server() {
    exec notes-server --config "$CONFIG" --data "$DATA_DIR"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
```

## `main` reads as the plan

- `main` is a series of named function calls. Move tests, loops, pipelines,
  and heredocs into functions.
- Name each step with a verb and its object, so the list reads almost like
  English.

| Prefix | Meaning |
| --- | --- |
| `require_` | Stop unless a precondition holds |
| `validate_` | Check input or generated configuration |
| `prepare_` | Set up environment, directories, or ownership |
| `configure_` | Apply one piece of configuration |
| `create_missing_` | Create only what is absent |
| `start_`, `run_` | Launch a process |

- Use another verb when none of these fits. Avoid names that say nothing,
  such as `setup`, `handle`, `process`, or `do_stuff`.
- Do not let a step hide where the script ends. If a function may `exit` or
  `exec` in normal operation, say when in its name or branch in `main`.

```bash
main() {
    if wants_other_command "$@"; then
        run_other_command "$@"
    else
        start_server
    fi
}
```

## Functions

- One job each. If the honest name needs "and", split it.
- Wrap a single command only when the name explains something the command
  does not.
- Pass values as arguments to reusable helpers and declare them `local`.
- A step that cannot continue uses `exit`. A reusable helper uses `return`
  and lets the caller decide.

## Statements

- Write guards as `if` blocks. Do not use `test || { ...; }` or
  `test && command` chains.
- Quote expansions. Keep argument lists in arrays.
- Send errors to stderr. Say what was expected, which path or value failed,
  and how to fix it when that is known. Never print secrets.
- Comment the reason for a line, such as a security constraint or a
  non-obvious order. The function name already says what happens.
- Make reruns safe. Never overwrite or recursively `chown` existing user
  files without being asked.
- In a privileged script, set a fixed `PATH` before calling anything that a
  less privileged user could shadow.
- When the script's last job is a long-running process, start it with `exec`
  so that it receives signals.

## Strict mode traps

- `set -e` is ignored inside a function called from `if`, `&&`, `||`, or
  `!`. Check failures explicitly in functions used that way.
- `local value=$(command)` hides the command's exit status. Declare first,
  then assign.
- A failed command substitution inside `[[ ]]` does not stop the script.
  Assign it to a variable first when its failure matters.

## Refactoring an existing script

Change the structure only. Keep the order of side effects, messages, exit
statuses, and interface the same. Report bugs you find separately instead
of fixing them inside the refactor.

## Before finishing

Run `bash -n` and `shellcheck` on the script, then the project's tests.
Report what ran and what could not run.
