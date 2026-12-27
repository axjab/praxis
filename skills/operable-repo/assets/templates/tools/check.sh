#!/usr/bin/env bash
# The checks behind `just check`, one part at a time. They change nothing;
# the first UI build downloads its Go modules. Each part prints check lines
# (ok:, warn:, fail: label: value -- advice) for `ui doctor`, and exits 1 when
# something failed.
#
#   check.sh interface   every recipe is in the justfile header, the help and the README, and nothing stale is
#   check.sh scripts     bash -n and shellcheck on every script
#   check.sh ui          gofmt, go vet and go test on tools/ui; a committed bin/ui matches its sources
#   check.sh tests       every tests/*.sh passes
set -euo pipefail

readonly HELP_WIDTH=28 # longer recipe comments push `just` past 50 columns

main() {
    cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/.."
    failed=0
    case ${1:-} in
        interface) check_interface ;;
        scripts) check_scripts ;;
        ui) check_ui ;;
        tests) check_tests ;;
        *)
            echo 'Usage: check.sh interface|scripts|ui|tests' >&2
            exit 2
            ;;
    esac
    exit "$failed"
}

ok() { echo "ok: $1${2:+: $2}"; }
info() { echo "info: $1${2:+: $2}"; }
warn() { echo "warn: $1: $2${3:+ -- $3}"; }
fail() {
    echo "fail: $1: $2${3:+ -- $3}"
    failed=1
}

check_interface() {
    local recipe missing header readme names name
    header=$(justfile_header)
    readme=$(cat README.md 2>/dev/null || true)
    for recipe in $(just --summary); do
        missing=()
        if [[ $recipe != help ]] && ! grep -qE "^#[[:space:]]+$recipe([[:space:]]|$)" <<<"$header"; then
            missing+=('justfile header')
        fi
        if [[ $recipe != help ]] && ! grep -qE "just $recipe([^a-z0-9_-]|$)" <<<"$readme"; then
            missing+=(README)
        fi
        if [[ -z $(recipe_help "$recipe") ]]; then
            missing+=('help comment')
        fi
        if ((${#missing[@]})); then
            fail "$recipe" "missing from the $(join_words "${missing[@]}")" 'Describe it there in the same change'
        else
            ok "$recipe" 'in the header, the help and the README'
        fi
        check_help_width "$recipe"
    done
    names=" $(just --summary) $(sed -n 's/^alias \([a-z0-9_-]*\) .*/\1/p' justfile | tr '\n' ' ') "
    for name in $(grep -oE "just [a-z][a-z0-9_-]*" <<<"$readme" | cut -d' ' -f2 | sort -u); do
        if [[ $names != *" $name "* ]]; then
            fail "README" "names just $name, which does not exist" "Remove it, or add the recipe"
        fi
    done
    check_update_check
}

check_update_check() {
    if ! grep -qE '^_update-check:|^[[:space:]]+@?tools/update\.sh check' justfile; then
        warn 'Update check' 'none' 'Add the private _update-check recipe and depend on it from commands that act'
    elif grep -qE '^(doctor|check)([[:space:]][^:]*)?:.*_update-check' justfile; then
        fail 'Update check' 'doctor or check depends on it' 'Keep doctor and check read-only and offline'
    else
        ok 'Update check' 'on commands that act'
    fi
}

# The comment block at the top of the justfile, where every command is listed.
justfile_header() {
    sed -n '/^#/!q; p' justfile
}

recipe_help() {
    just --list --unsorted --no-aliases | sed -n "s/^    $1\( [^#]*\)\? # \(.*\)/\2/p"
}

check_help_width() {
    local text
    text=$(recipe_help "$1")
    if ((${#text} > HELP_WIDTH)); then
        warn "$1" "help is ${#text} characters" "Keep it within $HELP_WIDTH, so just --list fits 50 columns"
    fi
}

join_words() {
    local IFS=, words
    words="$*"
    echo "${words//,/, }"
}

check_scripts() {
    local f findings
    if ! command -v shellcheck >/dev/null; then
        warn shellcheck 'not installed, so scripts get only bash -n' 'sudo apt install shellcheck, or sudo pacman -S shellcheck'
    fi
    for f in tools/*.sh tools/*/*.sh tests/*.sh; do
        if [[ ! -f $f ]]; then
            continue
        fi
        if ! bash -n "$f" 2>/dev/null; then
            fail "$f" 'syntax error' "Run: bash -n $f"
        elif command -v shellcheck >/dev/null && ! findings=$(shellcheck -x -S warning -f gcc "$f" 2>&1); then
            fail "$f" "shellcheck: $(head -n1 <<<"$findings" | cut -d: -f4-)" "Run: shellcheck -x $f"
        else
            ok "$f"
        fi
    done
}

check_ui() {
    local out
    if [[ ! -d tools/ui ]]; then
        info 'No tools/ui'
        return
    fi
    if ! command -v go >/dev/null; then
        warn Go 'not installed, so tools/ui was not checked' 'sudo apt install golang-go, or sudo pacman -S go'
        return
    fi
    if out=$(gofmt -l tools/ui) && [[ -z $out ]]; then
        ok gofmt 'formatted'
    else
        fail gofmt "${out//$'\n'/ }" 'Run: gofmt -w tools/ui'
    fi
    if out=$(GOTOOLCHAIN=local go vet -C tools/ui ./... 2>&1); then
        ok 'go vet' 'clean'
    else
        fail 'go vet' "$(head -n1 <<<"$out")" 'Run: go vet -C tools/ui ./...'
    fi
    if out=$(GOTOOLCHAIN=local go test -C tools/ui -count=1 ./... 2>&1); then
        ok 'go test' 'pass'
    else
        fail 'go test' "$(grep -m1 -E 'FAIL|panic|error' <<<"$out" || head -n1 <<<"$out")" 'Run: go test -C tools/ui ./...'
    fi
    check_shipped_ui
}

check_shipped_ui() {
    if ! git ls-files --error-unmatch bin/ui >/dev/null 2>&1; then
        return
    fi
    if [[ $(bin/ui version 2>/dev/null) == "$(tools/ui.sh --hash)" ]]; then
        ok bin/ui 'built from the current sources'
    else
        fail bin/ui 'older than tools/ui' 'Run: just build, then commit bin/ui with the change'
    fi
}

check_tests() {
    local t out found=no
    for t in tests/*.sh; do
        if [[ ! -f $t ]]; then
            continue
        fi
        found=yes
        if out=$(bash "$t" </dev/null 2>&1); then
            ok "$t" 'pass'
        else
            # The test may print check lines itself; keep only what it says.
            fail "$t" "$(tail -n1 <<<"$out" | sed -E 's/^(ok|info|warn|fail): //; s/ -- .*//')" "Run: bash $t"
        fi
    done
    if [[ $found == no ]]; then
        warn tests 'none yet' 'Add offline tests as tests/<name>.sh'
    fi
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
