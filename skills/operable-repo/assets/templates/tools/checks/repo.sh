#!/usr/bin/env bash
# The "This repo" card of `just doctor`: whether this copy is current, and
# whether it has changes of its own. Read-only. Prints check lines.
set -euo pipefail

main() {
    cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/../.."
    if ! git rev-parse --git-dir >/dev/null 2>&1; then
        echo "warn: Updates: this copy was not made with git clone -- Clone it again with git to get updates"
        exit 0
    fi
    show_version
    check_updates
    show_local_changes
}

show_version() {
    echo "info: Version: $(git log -1 --format='%h, %cs' 2>/dev/null || echo unknown)"
}

check_updates() {
    local state
    if ! git rev-parse --abbrev-ref '@{upstream}' >/dev/null 2>&1; then
        echo "info: Updates: this branch follows no remote branch"
        return
    fi
    state=$(tools/update.sh status 2>/dev/null || echo unknown)
    case $state in
        current) echo "ok: Updates: current" ;;
        behind*) echo "warn: Updates: ${state#behind } new changes -- Run: just update" ;;
        *) echo "info: Updates: unknown (offline?)" ;;
    esac
}

show_local_changes() {
    local count
    count=$(git status --porcelain | wc -l)
    if ((count > 0)); then
        echo "info: Changes here: $count files differ from git"
    fi
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
