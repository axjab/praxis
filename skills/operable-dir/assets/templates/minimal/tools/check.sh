#!/usr/bin/env bash
# The checks behind `just check`: every recipe is in the justfile header and the
# README, every recipe has a help comment, and shell scripts parse. Read-only.
# Each finding is a check line (ok:, warn:, fail: label: value -- advice).
set -euo pipefail

main() {
    cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/.."
    failed=0
    check_interface
    check_scripts
    exit "$failed"
}

ok() { echo "ok: $1${2:+: $2}"; }
warn() { echo "warn: $1: $2${3:+ -- $3}"; }
fail() {
    echo "fail: $1: $2${3:+ -- $3}"
    failed=1
}

check_interface() {
    local recipe missing header readme names name
    header=$(sed -n '/^#/!q; p' justfile)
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
            fail "$recipe" "missing from the $(join_words "${missing[@]}")" \
                'Describe it there in the same change'
        else
            ok "$recipe" 'in the header, the help and the README'
        fi
    done
    names=" $(just --summary) $(sed -n 's/^alias \([a-z0-9_-]*\) .*/\1/p' justfile | tr '\n' ' ') "
    for name in $(readme_just_commands | sort -u); do
        if [[ $names != *" $name "* ]]; then
            fail README "names just $name, which does not exist" 'Remove it, or add the recipe'
        fi
    done
}

# Inline code spans and fenced code lines, not prose containing the word "just".
readme_just_commands() {
    grep -oE '`just [a-z][a-z0-9_-]*' README.md 2>/dev/null | sed 's/^`just //' || true
    awk '
        /^[[:space:]]*```/ { in_code = !in_code; next }
        in_code && /^[[:space:]]*just [a-z]/ { print $2 }
    ' README.md 2>/dev/null || true
}

recipe_help() {
    just --list --unsorted --no-aliases | sed -n "s/^    $1\( [^#]*\)\? # \(.*\)/\2/p"
}

join_words() {
    local IFS=, words
    words="$*"
    echo "${words//,/, }"
}

check_scripts() {
    local f
    for f in tools/*.sh tests/*.sh; do
        if [[ ! -f $f ]]; then
            continue
        fi
        if bash -n "$f" 2>/dev/null; then
            ok "$f"
        else
            fail "$f" 'syntax error' "Run: bash -n $f"
        fi
    done
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
