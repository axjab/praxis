#!/usr/bin/env bash
# Install the parts of REPO_NAME on this machine. `just install` runs it.
#
#   install.sh              pick the parts, then install them in parallel with a live status
#   install.sh PART...      install only those, without the picker
#   install.sh --one PART   install one part; this is what each parallel job runs
#
# Without a terminal it cannot ask: name the parts, or set REPO_ENV_YES=1 to
# install all of them. Reruns are safe: a part that is in place stays as it is.
set -euo pipefail

# Every part, as "name|what it adds|sudo if it needs root". Each has an
# install_<name> function below. Jobs run with stdin closed, so a part must
# never ask anything: the questions happen here, before the jobs start.
readonly PARTS=(
    "example|an example part to replace|"
)
readonly JOBS=${JOBS:-4}
SUDO=${SUDO:-sudo}

main() {
    root=$(cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/.." && pwd)
    ui=$root/tools/ui.sh
    if [[ ${1:-} == --one ]]; then
        install_one "${2:?install.sh --one needs a part}"
        exit
    fi
    chosen=$(choose_parts "$@")
    prepare_sudo "$chosen"
    run_installs "$chosen"
}

choose_parts() {
    local names part
    names=$(part_field 1)
    if (($#)); then
        for part in "$@"; do
            if ! grep -qx -- "$part" <<<"$names"; then
                echo "There is no part \"$part\". The parts are: ${names//$'\n'/ }" >&2
                exit 2
            fi
            echo "$part"
        done
    elif [[ ${REPO_ENV_YES:-} == 1 ]]; then
        echo "$names"
    elif [[ -t 2 ]]; then
        pick_parts
    else
        echo "No terminal to ask on: name the parts (just install $(head -n1 <<<"$names")), or set REPO_ENV_YES=1 for all of them." >&2
        exit 2
    fi
}

# part_field N prints field N of every part, one per line.
part_field() {
    printf '%s\n' "${PARTS[@]}" | cut -d'|' -f"$1"
}

pick_parts() {
    local items=() entry name what
    for entry in "${PARTS[@]}"; do
        IFS='|' read -r name what _ <<<"$entry"
        items+=("$name=$what")
    done
    "$ui" pick -all -title 'What should be installed?' "${items[@]}"
}

# Parts that need root run as jobs without a terminal, so sudo asks for the
# password once, here, and the jobs use the cached credentials.
prepare_sudo() {
    local entry name sudo
    for entry in "${PARTS[@]}"; do
        IFS='|' read -r name _ sudo <<<"$entry"
        if [[ $sudo == sudo ]] && grep -qx -- "$name" <<<"$1"; then
            "$SUDO" -v
            return
        fi
    done
}

run_installs() {
    local jobs=() part
    while read -r part; do
        jobs+=("$part=$(printf '%q --one %q' "$root/tools/install.sh" "$part")")
    done <<<"$1"
    exec "$ui" run -title install -j "$JOBS" "${jobs[@]}"
}

install_one() {
    if ! declare -F "install_$1" >/dev/null; then
        echo "No function install_$1 in tools/install.sh" >&2
        exit 2
    fi
    "install_$1"
}

install_example() {
    echo "Nothing to install yet: replace install_example in tools/install.sh"
}

# ---- Helpers shared by parts ------------------------------------------------
#
# install_file SRC DEST        copy a file and record it for uninstall
# remove_installed_file DEST   remove only a file recorded by install_file
# pkg_install PACKAGE...       apt-get or pacman, under one flock per repo
# download_verified URL DEST SHA256
#                              download a file and verify its checksum
#
# Use these in install_<part> functions so parallel jobs stay safe, reruns
# are idempotent, and uninstall removes only what this repo installed.

state_dir() {
    echo "${XDG_STATE_HOME:-$HOME/.local/state}/REPO_NAME"
}

state_file() {
    echo "$(state_dir)/installed-files"
}

install_file() {
    local src=$1 dest=$2 record
    if [[ ! -f $src ]]; then
        echo "install_file: no such file: $src" >&2
        exit 1
    fi
    record=$(state_file)
    mkdir -p "$(dirname "$dest")" "$(dirname "$record")"
    if [[ -e $dest ]] && ! grep -Fqx -- "$dest" "$record" 2>/dev/null; then
        echo "Refusing to replace $dest: it was not created by this repo. Move it aside first." >&2
        exit 1
    fi
    cp -- "$src" "$dest"
    if ! grep -Fqx -- "$dest" "$record" 2>/dev/null; then
        echo "$dest" >>"$record"
    fi
}

remove_installed_file() {
    local dest=$1 record
    record=$(state_file)
    if ! grep -Fqx -- "$dest" "$record" 2>/dev/null; then
        echo "Not removing $dest: it was not installed by this repo." >&2
        return 0
    fi
    rm -f -- "$dest"
    grep -Fvx -- "$dest" "$record" >"$record.tmp" || true
    mv -- "$record.tmp" "$record"
}

pkg_install() {
    local manager
    if command -v pacman >/dev/null; then
        manager=pacman
    elif command -v apt-get >/dev/null; then
        manager=apt-get
    else
        echo "No apt-get or pacman here; install by hand: $*" >&2
        exit 1
    fi
    mkdir -p "$(state_dir)"
    (
        flock 8
        if [[ $manager == pacman ]]; then
            "$SUDO" pacman -S --needed --noconfirm "$@"
        else
            "$SUDO" apt-get update -qq && "$SUDO" apt-get install -y "$@"
        fi
    ) 8>"$(state_dir)/packages.lock"
}

download_verified() {
    local url=$1 dest=$2 sha=$3 temp
    if ! command -v curl >/dev/null; then
        echo "download_verified needs curl: sudo apt install curl, or sudo pacman -S curl" >&2
        exit 1
    fi
    mkdir -p "$(dirname "$dest")"
    temp=$(mktemp "$(dirname "$dest")/.download.XXXXXX")
    if ! curl -fsSL --retry 2 --output "$temp" "$url"; then
        rm -f -- "$temp"
        echo "Download failed: $url" >&2
        exit 1
    fi
    if ! printf '%s  %s\n' "$sha" "$temp" | sha256sum --status -c -; then
        rm -f -- "$temp"
        echo "Checksum mismatch for $url; nothing was installed." >&2
        exit 1
    fi
    mv -- "$temp" "$dest"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
