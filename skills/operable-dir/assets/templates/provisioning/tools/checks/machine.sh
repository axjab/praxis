#!/usr/bin/env bash
# The "This machine" card of `just doctor`: the system and the commands this
# repo needs. Read-only. Prints check lines (see tools/ui/doctor.go).
set -euo pipefail

# Commands this repo needs, as "command|why". The install advice is worked
# out for this machine's package manager.
readonly NEEDED=(
    "just|runs every command of this repo"
    "git|gets updates of this repo"
)
# Free space this repo needs, as "folder|gigabytes"; empty for none.
readonly SPACE=""

main() {
    failed=0
    show_system
    check_commands
    check_space
    exit "$failed"
}

show_system() {
    local name=unknown
    if [[ -r /etc/os-release ]]; then
        name=$(. /etc/os-release && echo "${PRETTY_NAME:-$NAME}")
    fi
    echo "info: System: $name, $(uname -m)"
}

check_commands() {
    local entry command why
    for entry in "${NEEDED[@]}"; do
        IFS='|' read -r command why <<<"$entry"
        if command -v "$command" >/dev/null; then
            echo "ok: $command: $(version_of "$command")"
        else
            echo "fail: $command: missing; it $why -- $(install_advice "$command")"
            failed=1
        fi
    done
}

version_of() {
    "$1" --version 2>/dev/null | head -n1 || echo installed
}

install_advice() {
    if command -v pacman >/dev/null; then
        echo "Run: sudo pacman -S --needed $1"
    elif command -v apt-get >/dev/null; then
        echo "Run: sudo apt install $1"
    else
        echo "Install $1 with this system's package manager"
    fi
}

check_space() {
    local dir gb free
    if [[ -z $SPACE ]]; then
        return
    fi
    IFS='|' read -r dir gb <<<"$SPACE"
    free=$(df -P --block-size=1G "$dir" 2>/dev/null | awk 'NR==2 {print $4}')
    if [[ -z $free ]]; then
        echo "warn: Free space: unknown for $dir -- Create $dir, then run just doctor again"
    elif ((free < gb)); then
        echo "fail: Free space: $free GB in $dir -- This needs $gb GB; free some space"
        failed=1
    else
        echo "ok: Free space: $free GB in $dir"
    fi
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
