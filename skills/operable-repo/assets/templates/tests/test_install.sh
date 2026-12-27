#!/usr/bin/env bash
# Offline test: install never waits for an answer nobody can give, and one
# part installs on its own.
set -euo pipefail

main() {
    cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/.."
    require_refusal_without_terminal
    require_unknown_part_refused
    require_one_part_installs
}

require_refusal_without_terminal() {
    local out code=0
    out=$(REPO_ENV_YES='' tools/install.sh </dev/null 2>&1) || code=$?
    if [[ $code != 2 || $out != *'No terminal to ask on'* ]]; then
        echo "install.sh without a terminal: exit $code, $out" >&2
        exit 1
    fi
}

require_unknown_part_refused() {
    local code=0
    tools/install.sh no-such-part </dev/null >/dev/null 2>&1 || code=$?
    if [[ $code != 2 ]]; then
        echo "install.sh no-such-part: exit $code, expected 2" >&2
        exit 1
    fi
}

require_one_part_installs() {
    if ! tools/install.sh --one example </dev/null >/dev/null; then
        echo 'install.sh --one example failed' >&2
        exit 1
    fi
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
