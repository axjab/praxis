#!/usr/bin/env bash
# Run the UI of this repo (tools/ui), building it first when its sources changed.
#
#   tools/ui.sh COMMAND ...   run it: doctor, run, pick, choose, confirm, input, write, table
#   tools/ui.sh --build       build it now; also refresh bin/ui when git tracks it
#   tools/ui.sh --hash        print the hash of its sources
#
# The build goes to .cache/bin/ui, which git ignores. A repo whose users may
# not have Go commits a static bin/ui as well: it runs when Go is missing.
set -euo pipefail

readonly GO_REQUIRED_FALLBACK=1.24.2 # tools/ui/go.mod needs this or newer

main() {
    root=$(cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/.." && pwd)
    src=$root/tools/ui
    cached=$root/.cache/bin/ui
    shipped=$root/bin/ui
    case ${1:-} in
        --hash)
            source_hash
            ;;
        --build)
            require_go
            build_ui
            ;;
        *)
            run_current_ui "$@"
            ;;
    esac
}

# Everything the binary is built from, tests aside.
source_hash() {
    find "$src" -maxdepth 1 -type f \( \( -name '*.go' ! -name '*_test.go' \) -o -name go.mod -o -name go.sum \) -print0 |
        sort -z | xargs -0 cat | sha256sum | cut -c1-12
}

require_go() {
	if ! has_go; then
		echo "The UI needs Go $(required_go) or newer (or a committed bin/ui): sudo apt install golang-go, or sudo pacman -S go." >&2
		exit 1
	fi
}

required_go() {
	local required
	required=$(sed -n 's/^go //p' "$root/tools/ui/go.mod" 2>/dev/null | head -n1)
	echo "${required:-$GO_REQUIRED_FALLBACK}"
}

# version_le A B is true when A is less than or equal to B.
version_le() {
	[[ $(printf '%s\n%s\n' "$1" "$2" | sort -V | head -n1) == "$1" ]]
}

has_go() {
	local version
	if ! version=$(go env GOVERSION 2>/dev/null); then
		return 1
	fi
	version=${version#go}
	[[ $version =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || return 1
	version_le "$(required_go)" "$version"
}

build_ui() {
    build_into "$cached"
    if git -C "$root" ls-files --error-unmatch bin/ui >/dev/null 2>&1; then
        build_into "$shipped"
        echo "Built bin/ui; commit it with the change to tools/ui." >&2
    fi
}

build_into() {
    local hash
    hash=$(source_hash)
    mkdir -p "$(dirname "$1")"
    # Static and stripped, so the binary runs on any Linux host of this architecture.
    CGO_ENABLED=0 GOTOOLCHAIN=local go build -C "$src" -trimpath -buildvcs=false \
        -ldflags="-s -w -X main.sourceHash=$hash" -o "$1" .
}

run_current_ui() {
    if is_current "$cached"; then
        exec "$cached" "$@"
    fi
    if has_go; then
        echo "Building the UI (the first build downloads its Charm modules)…" >&2
        build_into "$cached"
        exec "$cached" "$@"
    fi
    if [[ -x $shipped ]]; then
        if ! is_current "$shipped"; then
            echo "note: bin/ui is older than tools/ui; run just build on a machine with Go." >&2
        fi
        exec "$shipped" "$@"
    fi
    require_go
}

is_current() {
    [[ -x $1 && $("$1" version 2>/dev/null) == "$(source_hash)" ]]
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
