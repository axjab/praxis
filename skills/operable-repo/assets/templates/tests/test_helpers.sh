#!/usr/bin/env bash
# Offline tests for the install helpers: recorded files, safe replacement,
# package manager locking, and checksum verification.
set -euo pipefail

main() {
    cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/.."
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    export HOME=$tmp/home XDG_STATE_HOME=$tmp/state
    source tools/install.sh
    test_install_and_remove_recorded
    test_refuses_unrecorded_file
    test_download_verified
    test_pkg_install
}

fail() {
    echo "test_helpers: $*" >&2
    exit 1
}

test_install_and_remove_recorded() {
    echo first >"$tmp/src"
    install_file "$tmp/src" "$tmp/dest"
    grep -qx first "$tmp/dest" || fail 'install_file did not copy the file'
    grep -Fqx -- "$tmp/dest" "$(state_file)" || fail 'install_file did not record the destination'
    echo second >"$tmp/src"
    install_file "$tmp/src" "$tmp/dest" || fail 'install_file did not replace a recorded file'
    remove_installed_file "$tmp/dest"
    [[ ! -e $tmp/dest ]] || fail 'remove_installed_file left the file'
    if grep -Fqx -- "$tmp/dest" "$(state_file)"; then
        fail 'remove_installed_file left the record'
    fi
    local out
    out=$( (remove_installed_file "$tmp/not-recorded") 2>&1 )
    [[ $out == *'was not installed by this repo'* ]] || fail 'remove_installed_file did not refuse an unknown file'
}

test_refuses_unrecorded_file() {
    echo mine >"$tmp/existing"
    echo theirs >"$tmp/src"
    local out code=0
    out=$( (install_file "$tmp/src" "$tmp/existing") 2>&1 ) || code=$?
    if [[ $code != 1 || $out != *'Refusing to replace'* ]]; then
        fail "install_file replaced an unrecorded file: exit $code, $out"
    fi
    grep -qx mine "$tmp/existing" || fail 'install_file changed the unrecorded file'
}

test_download_verified() {
    if ! command -v curl >/dev/null || ! command -v sha256sum >/dev/null; then
        return 0
    fi
    printf 'payload\n' >"$tmp/source"
    local sha out code=0
    sha=$(sha256sum "$tmp/source" | cut -d' ' -f1)
    download_verified "file://$tmp/source" "$tmp/downloaded" "$sha"
    cmp -s "$tmp/source" "$tmp/downloaded" || fail 'download_verified did not save the file'
    out=$( (download_verified "file://$tmp/source" "$tmp/bad" "0000000000000000000000000000000000000000000000000000000000000000") 2>&1 ) || code=$?
    if [[ $code != 1 || $out != *'Checksum mismatch'* || -e $tmp/bad ]]; then
        fail "download_verified accepted a bad checksum: exit $code, $out"
    fi
}

test_pkg_install() {
    mkdir -p "$tmp/bin"
    cat >"$tmp/bin/pacman" <<'EOF'
#!/bin/sh
echo "$@" >>"$PKG_LOG"
EOF
    chmod +x "$tmp/bin/pacman"
    local log=$tmp/pkg.log
    PATH="$tmp/bin:$PATH" PKG_LOG="$log" SUDO=command bash -c 'source tools/install.sh; pkg_install pkg-a pkg-b'
    grep -q -- '-S --needed --noconfirm pkg-a pkg-b' "$log" || fail 'pkg_install did not call pacman with the packages'
    [[ -e $(state_dir)/packages.lock ]] || fail 'pkg_install did not create its lock'
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
