#!/usr/bin/env bash
# Score a directory against the operable-dir contract. Read-only.
#
#   audit.sh DIR
#
# Prints check lines grouped by area (== Area, then ok:, info:, warn:, fail:
# label: value -- advice), the same format as `ui doctor -plain`, and exits 1
# when something fails. It checks what a script can see; inferring purpose,
# judging recipe relevance, generated-data rules and proposing a better tree
# are left to the reader (references/recipes.md, references/architecture.md).
set -euo pipefail

readonly MAX_RECIPE_LINES=12 # longer recipe bodies belong in a script under tools/
readonly MAX_AGENTS_LINES=100

main() {
    if (($# != 1)) || [[ ! -d $1 ]]; then
        echo 'Usage: audit.sh DIR' >&2
        exit 2
    fi
    cd "$1"
    if has_justfile && ! command -v just >/dev/null 2>&1; then
        echo 'audit.sh needs just to read this justfile: apt install just, or pacman -S just' >&2
        exit 2
    fi
    failed=0
    audit_purpose
    audit_interface
    audit_existing_interface
    audit_docs
    audit_checks
    audit_ui
    audit_safety
    audit_tree
    exit "$failed"
}

ok() { echo "ok: $1${2:+: $2}"; }
info() { echo "info: $1${2:+: $2}"; }
warn() { echo "warn: $1: $2${3:+ -- $3}"; }
fail() {
    echo "fail: $1: $2${3:+ -- $3}"
    failed=1
}

justfile_path() {
    local f
    for f in justfile Justfile .justfile; do
        if [[ -f $f ]]; then
            echo "$f"
            return
        fi
    done
    return 1
}

has_justfile() { justfile_path >/dev/null; }

recipes() {
    if has_justfile; then
        just --justfile "$(justfile_path)" --summary 2>/dev/null || true
    fi
}

has_recipe() {
    [[ " $(recipes) " == *" $1 "* ]]
}

audit_purpose() {
    echo '== Purpose'
    info 'Read README.md, AGENTS.md and the existing interface to state what this directory is for'
    if [[ -f README.md ]]; then
        local first
        first=$(grep -m1 -v '^[[:space:]]*$' README.md 2>/dev/null || true)
        if [[ -n $first ]]; then
            info 'README starts' "$first"
        fi
    fi
    if [[ -f AGENTS.md ]]; then
        info 'AGENTS.md' 'present; read its routes and rules'
    fi
}

audit_interface() {
    local jf first recipe missing
    echo '== Interface'
    if ! has_justfile; then
        if [[ -f Makefile ]]; then
            fail justfile 'none; Make is the interface' 'Add a root justfile that wraps the Make targets (references/adopt.md)'
        else
            fail justfile 'none' 'Add a root justfile; run scripts/scaffold.sh DIR NAME "PURPOSE"'
        fi
        return
    fi
    jf=$(justfile_path)
    first=$(just --justfile "$jf" --dump --dump-format json 2>/dev/null |
        grep -o '"first":"[^"]*"' | cut -d'"' -f4 || true)
    if [[ $first == help ]]; then
        ok 'First recipe' help
    else
        fail 'First recipe' "${first:-none}" 'Make help the first recipe, so a bare just lists the commands'
    fi
    if grep -qE '^set shell.*bash.*pipefail' "$jf"; then
        ok 'Shell' 'bash strict mode'
    else
        warn 'Shell' 'not set' 'Add: set shell := ["bash", "-euo", "pipefail", "-c"]'
    fi
    if grep -qE '^set dotenv-load' "$jf"; then
        if [[ -f .env ]]; then
            ok 'dotenv-load' 'loads .env'
        else
            info 'dotenv-load' 'set, but no .env is present'
        fi
    elif [[ -f .env ]]; then
        warn 'dotenv-load' 'not set, but .env exists' 'Add set dotenv-load, or remove .env if unused'
    fi
    audit_header "$jf"
    audit_recipe_help
    audit_recipe_lengths "$jf"
    if grep -qE '^_update-check:|^[[:space:]]+@?(tools|bin)/update(\.sh)? check' "$jf"; then
        if grep -qE '^(doctor|check)([[:space:]][^:]*)?:.*_update-check' "$jf"; then
            fail 'Update check' 'doctor or check runs it' 'Keep doctor and check read-only and offline'
        else
            ok 'Update check' 'present; doctor and check stay offline'
        fi
    else
        info 'Update check' 'none (fine unless the directory tracks upstream)'
    fi
    local list
    list=$(recipes)
    if [[ -n $list ]]; then
        info 'Recipes' "$list"
    fi
}

audit_header() {
    local jf=$1 header recipe missing=()
    header=$(sed -n '/^#/!q; p' "$jf")
    for recipe in $(recipes); do
        if [[ $recipe != help ]] && ! grep -qE "^#[[:space:]]+$recipe([[:space:]]|$)" <<<"$header"; then
            missing+=("$recipe")
        fi
    done
    if ((${#missing[@]})); then
        fail 'Justfile header' "does not list ${missing[*]}" 'List every command with one line each at the top of the justfile'
    else
        ok 'Justfile header' 'lists every command'
    fi
}

audit_recipe_help() {
    local recipe missing=()
    for recipe in $(recipes); do
        if [[ -z $(recipe_help "$recipe") ]]; then
            missing+=("$recipe")
        fi
    done
    if ((${#missing[@]})); then
        fail 'Help comments' "missing for ${missing[*]}" 'Add a short comment above each recipe; it is the help text'
    else
        ok 'Help comments' 'every recipe has one'
    fi
}

recipe_help() {
    just --list --unsorted --no-aliases 2>/dev/null |
        sed -n "s/^    $1\\( [^#]*\\)\\? # \\(.*\\)/\\2/p"
}

# Recipe bodies longer than a few lines hide logic that a script should hold.
audit_recipe_lengths() {
    local long
    long=$(awk -v max="$MAX_RECIPE_LINES" '
        /^[A-Za-z_][A-Za-z0-9_-]*( [^:=]*)?:([^=]|$)/ { name=$1; sub(/:.*/, "", name); n=0; next }
        /^    / && name != "" { n++; if (n == max + 1) print name; next }
        /^[^ ]/ { name="" }' "$1" | sort -u | tr '\n' ' ')
    if [[ -n $long ]]; then
        warn 'Thin recipes' "long bodies in: $long" 'Move the logic into a script under tools/ that the recipe calls'
    else
        ok 'Thin recipes' 'every body is short'
    fi
}

audit_existing_interface() {
    local cli
    echo '== Existing interface'
    if [[ -f Makefile ]]; then
        info Makefile 'present; keep parity or remove it only after just covers it'
    fi
    cli=
    if [[ -d bin ]]; then
        cli=$(find bin -maxdepth 1 -type f -perm -u+x -print | head -n5 || true)
    fi
    if [[ -n $cli ]]; then
        info 'Executables in bin/' "$(tr '\n' ' ' <<<"$cli")"
    fi
    if [[ -d cmd ]]; then
        info 'Commands in cmd/' 'wrap the existing CLI with recipes; do not fork its logic'
    fi
    if [[ -d tools && $(find tools -maxdepth 1 -type d | wc -l) -gt 1 ]]; then
        info 'Scripts' 'tools/ holds implementation; recipes should delegate to it'
    fi
}

audit_docs() {
    local lines
    echo '== Docs'
    if [[ -f README.md ]]; then
        if [[ -n $(readme_just_commands) ]] || grep -qE 'justfile|`just`' README.md; then
            ok README 'mentions just'
        else
            warn README 'never mentions just' 'Make the just recipes the documented entrypoint'
        fi
        if grep -q 'BEGIN INVENTORY' README.md; then
            info 'Generated README' 'contains a generated section; regenerate it through its tool'
        fi
        audit_readme_commands
    else
        warn README 'missing' 'Add a short README that states the purpose and how to run just help/check'
    fi
    if [[ -f AGENTS.md ]]; then
        lines=$(wc -l <AGENTS.md)
        if grep -qi 'just' AGENTS.md; then
            ok AGENTS.md 'routes through just'
        else
            warn AGENTS.md 'never mentions just' 'Point routes at the just recipes'
        fi
        if ((lines > MAX_AGENTS_LINES)); then
            warn 'AGENTS.md size' "$lines lines" 'Keep it a router: move content into docs/ and link it'
        else
            ok 'AGENTS.md size' "$lines lines"
        fi
    else
        warn AGENTS.md 'missing' 'Add an agent router with purpose, paths, routes and rules'
    fi
    if [[ -f CLAUDE.md && -f AGENTS.md ]]; then
        if grep -qx '@AGENTS.md' CLAUDE.md; then
            ok CLAUDE.md 'points at AGENTS.md'
        else
            warn CLAUDE.md 'not a pointer' 'Make it the single line @AGENTS.md'
        fi
    fi
    if [[ -f docs/manual-testing.md ]]; then
        ok 'Manual testing' 'docs/manual-testing.md present'
    else
        info 'Manual testing' 'none (add steps for screens or owner-only actions when present)'
    fi
}

# Just commands cited in the README: inline code spans and fenced code lines,
# not prose that happens to contain the word "just".
readme_just_commands() {
    grep -oE '`just [a-z][a-z0-9_-]*' README.md 2>/dev/null | sed 's/^`just //' || true
    awk '
        /^[[:space:]]*```/ { in_code = !in_code; next }
        in_code && /^[[:space:]]*just [a-z]/ { print $2 }
    ' README.md 2>/dev/null || true
}

audit_readme_commands() {
    local name names missing=()
    if ! has_justfile; then
        return
    fi
    names=" $(recipes) $(sed -n 's/^alias \([a-z0-9_-]*\) .*/\1/p' "$(justfile_path)" | tr '\n' ' ') "
    for name in $(readme_just_commands | sort -u); do
        if [[ $names != *" $name "* ]]; then
            missing+=("$name")
        fi
    done
    if ((${#missing[@]})); then
        fail 'README commands' "names missing recipes: ${missing[*]}" 'Remove the stale mention or add the recipe'
    else
        ok 'README commands' 'every cited recipe exists'
    fi
}

audit_checks() {
    local f strict=() guard=() found=no
    echo '== Checks'
    if has_recipe check; then
        ok 'just check' 'present'
    else
        warn 'just check' 'none' 'Add it when the directory has validation, tests or invariants to run'
    fi
    if [[ -d tests ]]; then
        info 'Tests' "$(find tests -maxdepth 1 -type f 2>/dev/null | wc -l) files"
    else
        info 'Tests' 'no tests/ directory'
    fi
    for f in tools/*.sh tools/*/*.sh scripts/*.sh tests/*.sh; do
        if [[ ! -f $f ]]; then
            continue
        fi
        found=yes
        if ! bash -n "$f" 2>/dev/null; then
            fail "$f" 'syntax error' "Run: bash -n $f"
        fi
        if ! grep -q 'set -euo pipefail' "$f"; then
            strict+=("$f")
        fi
        if ! grep -q 'BASH_SOURCE\[0\]} == "\$0"' "$f"; then
            guard+=("$f")
        fi
    done
    if [[ $found == no ]]; then
        info 'Scripts' 'no shell scripts found'
    else
        if ((${#strict[@]})); then
            warn 'Strict mode' "missing in ${strict[*]}" 'Start with set -euo pipefail (bash-style skill)'
        else
            ok 'Strict mode' 'every script'
        fi
        if ((${#guard[@]})); then
            warn 'Source guard' "missing in ${guard[*]}" 'End with the main guard, so tests can source the script'
        else
            ok 'Source guard' 'every script'
        fi
    fi
    if [[ -f go.mod ]] || compgen -G '*/go.mod' >/dev/null; then
        if command -v go >/dev/null; then
            info 'Go module' 'present; run its tests through just check when available'
        else
            warn Go 'not installed, so Go checks were not inspected' 'Install Go if this directory builds Go code'
        fi
    fi
}

audit_ui() {
    local mod
    echo '== UI / TUI'
    mod=$(grep -rlsE 'charm.land/bubbletea/v2|charmbracelet/bubbletea' --include=go.mod . 2>/dev/null | head -n1 || true)
    if [[ -z $mod ]]; then
        info 'Terminal UI' 'none (add a TUI only if browsing, selection or long jobs benefit)'
        return
    fi
    ok 'Go UI' "${mod%/go.mod}"
    if grep -q 'charm.land/bubbletea/v2' "$mod"; then
        ok 'Charm version' 'v2 (charm.land)'
    else
        warn 'Charm version' 'v1, which Charm deprecated' 'Move to charm.land v2 as its own change (references/ui.md)'
    fi
    if compgen -G "*_test.go" >/dev/null || find . -path '*_test.go' -print -quit | grep -q .; then
        ok 'UI tests' 'present'
    else
        warn 'UI tests' 'none' 'Add tests for pure render/filter helpers'
    fi
    if grep -rqsE 'read -r?p |read -p |select [a-z_]+ in |whiptail|dialog --' --include='*.sh' . 2>/dev/null; then
        warn 'Plain prompts' "$(grep -rlsE 'read -r?p |read -p |select [a-z_]+ in |whiptail|dialog --' --include='*.sh' . | head -n3 | tr '\n' ' ')" 'Ask through the TUI/UI when a human must choose'
    else
        ok 'Plain prompts' 'none'
    fi
    if git ls-files --error-unmatch bin/ui >/dev/null 2>&1 && [[ -x tools/ui.sh ]]; then
        if [[ -x bin/ui && $(bin/ui version 2>/dev/null) == "$(tools/ui.sh --hash 2>/dev/null)" ]]; then
            ok 'Shipped UI' 'matches tools/ui'
        else
            fail 'Shipped UI' 'older than tools/ui' 'Run: just build, then commit bin/ui with the change'
        fi
    fi
}

audit_safety() {
    echo '== Safety'
    if [[ -n $(git ls-files .env 2>/dev/null) ]]; then
        fail '.env' 'committed' 'Remove it from git and rotate anything secret in it'
    elif [[ -f .env ]]; then
        if grep -qsx '/\?\.env' .gitignore; then
            ok '.env' 'present and ignored by git'
        else
            warn '.env' 'present but not in .gitignore' 'Ignore it: private settings live there'
        fi
    else
        info '.env' 'none (fine when the directory holds no secrets)'
    fi
    if grep -qsE '^/?\.cache/?$' .gitignore; then
        ok '.cache/' 'ignored by git'
    elif [[ -d .cache ]]; then
        warn '.cache/' 'present but not ignored' 'Ignore the UI/cache build directory'
    else
        info '.cache/' 'unused'
    fi
    if [[ -f .gitignore ]] && grep -qE '^/?(local|\.cache)/' .gitignore; then
        info '.gitignore' 'ignores build/cache output'
    fi
}

audit_tree() {
    local components
    echo '== Tree'
    components=$(for f in */justfile; do if [[ -f $f ]]; then echo "${f%/justfile}"; fi; done | tr '\n' ' ')
    if [[ -n ${components// /} ]]; then
        info 'Component shelf' "child justfiles found in: ${components% }"
    fi
    if [[ -f justfile && -f Makefile ]]; then
        info 'Makefile' 'still beside the justfile; remove only after parity and doc/CI updates'
    fi
    info 'Architecture' 'propose a tree change only if it improves operability; wait for approval before moving (references/architecture.md)'
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
