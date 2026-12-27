#!/usr/bin/env bash
# Print the newest Charm v2 releases that build with a given Go version, as
# go.mod require lines, so tools/ui can move forward without leaving a host
# behind.
#
#   charm-pins.sh [GO_VERSION]   default: the Go on this machine, e.g. 1.24.4
#
# Reads the module list and each release's go.mod from the Go module proxy.
set -euo pipefail

readonly MODULES=(charm.land/bubbletea/v2 charm.land/bubbles/v2 charm.land/lipgloss/v2 charm.land/huh/v2)
readonly PROXY=${GOPROXY_URL:-https://proxy.golang.org}

main() {
    local go_version module
    go_version=$(normalize_version "${1:-$(go env GOVERSION)}")
    if [[ ! $go_version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        echo "Use a Go version like 1.24.4 or 1.24 (got: ${1:-unknown})" >&2
        exit 2
    fi
    echo "// newest releases that build with Go $go_version"
    for module in "${MODULES[@]}"; do
        newest_buildable "$module" "$go_version"
    done
}

normalize_version() {
    local version=${1#go}
    version=${version#v}
    if [[ $version =~ ^[0-9]+\.[0-9]+$ ]]; then
        echo "$version.0"
    else
        echo "$version"
    fi
}

newest_buildable() {
    local module=$1 go_version=$2 version mod needs best=''
    for version in $(go list -m -versions "$module" | cut -d' ' -f2-); do
        if [[ $version == *-* ]]; then
            continue # alpha, beta and rc releases
        fi
        if ! mod=$(curl -fsS --connect-timeout 5 --max-time 20 "$PROXY/$module/@v/$version.mod"); then
            echo "Could not read $module $version from $PROXY" >&2
            exit 1
        fi
        needs=$(sed -n 's/^go //p' <<<"$mod" | head -n1)
        if version_le "$(normalize_version "${needs:-1.0}")" "$go_version"; then
            best=$version
        fi
    done
    echo "$module ${best:-none}"
}

version_le() {
    [[ $(printf '%s\n%s\n' "$1" "$2" | sort -V | head -n1) == "$1" ]]
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
