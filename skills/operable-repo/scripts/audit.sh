#!/usr/bin/env bash
# Score a repository against the operable-repo standard. Read-only.
#
#   audit.sh DIR
#
# Prints check lines grouped by area (== Area, then ok:, warn:, fail: label:
# value -- advice), the same format as `ui doctor -plain`, and exits 1 when
# something fails. It finds what a script can see; judgement on the README's
# wording, the checks' usefulness and the screens' polish is left to the reader.
set -euo pipefail

readonly MAX_AGENTS_LINES=80
readonly MAX_RECIPE_LINES=12 # longer recipe bodies belong in a script under tools/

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
    audit_interface
    audit_doctor
    audit_ui
    audit_docs
    audit_scripts
    audit_safety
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

audit_interface() {
    local jf first
    echo '== Interface'
    if ! has_justfile; then
        if [[ -f Makefile ]]; then
            fail justfile 'none; Make is the interface' 'Convert the Makefile to a justfile (references/adopt.md)'
        else
            fail justfile 'none' 'Add one from the template (scripts/scaffold.sh)'
        fi
        return
    fi
    jf=$(justfile_path)
    first=$(just --justfile "$jf" --dump --dump-format json 2>/dev/null | grep -o '"first":"[^"]*"' | cut -d'"' -f4 || true)
    if [[ $first == help ]]; then ok 'First recipe' help; else fail 'First recipe' "${first:-none}" 'Make help the first recipe, so a bare just lists the commands'; fi
    expect_line "$jf" '^set dotenv-load' 'set dotenv-load' 'Add it, so private settings come from the ignored .env'
    expect_line "$jf" '^set shell.*bash.*pipefail' 'set shell (bash, strict)' 'Add: set shell := ["bash", "-euo", "pipefail", "-c"]'
    expect_line "$jf" 'no-exit-message' '[no-exit-message]' "Add it to recipes that call scripts, so the script's own error is the message"
    audit_header "$jf"
    audit_recipe_lengths "$jf"
    for want in doctor update check build; do
        if recipes | tr ' ' '\n' | grep -qx "$want"; then ok "just $want"; else fail "just $want" 'missing' "Add it (references/standard.md, The commands)"; fi
    done
    if recipes | tr ' ' '\n' | grep -qx install; then ok 'just install'; else warn 'just install' 'missing' 'Fine if nothing gets installed; otherwise add it'; fi
    if grep -qE '^_update-check:|^[[:space:]]+@?tools/update\.sh check' "$jf"; then
        ok 'Update check' 'on commands that act'
    else
        warn 'Update check' 'none' 'Add the private _update-check recipe and depend on it from commands that act'
    fi
    if grep -qE '^(doctor|check)([[:space:]][^:]*)?:.*_update-check' "$jf"; then
        fail 'Update check' 'doctor or check runs it' 'Keep doctor and check read-only and offline'
    fi
}

expect_line() { # file, pattern, label, advice
    if grep -qE "$2" "$1"; then ok "$3"; else fail "$3" 'missing' "$4"; fi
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

# Recipe bodies longer than a few lines hide logic that a script under tools/ should hold.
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

audit_doctor() {
    echo '== Doctor'
    if ! has_justfile || ! recipes | tr ' ' '\n' | grep -qx doctor; then
        fail doctor 'no just doctor' 'Add it: a read-only check of the machine with a verdict and fixes'
        return
    fi
    if grep -rqsE '^(ok|warn|fail|info):|echo "(ok|warn|fail|info): ' tools 2>/dev/null; then
        ok 'Check lines' 'scripts print ok/warn/fail lines'
    else
        warn 'Check lines' 'none found in tools/' 'Checks print "fail: label: value -- advice" lines for ui doctor'
    fi
    if grep -rqs 'ui.sh\"\? doctor\|ui }} doctor\|bin/doctor\|doctor \*args' justfile 2>/dev/null; then
        ok 'Doctor view' 'drawn by the UI'
    else
        warn 'Doctor view' 'not drawn by the Go UI' 'Run the checks through ui doctor for cards and a verdict'
    fi
}

audit_ui() {
    local mod
    echo '== UI'
    mod=$(grep -rlsE 'charm.land/bubbletea/v2|charmbracelet/bubbletea' --include=go.mod . 2>/dev/null | head -n1 || true)
    if [[ -z $mod ]]; then
        fail 'Go UI' 'none' 'Add tools/ui from the template: every screen goes through it'
        return
    fi
    ok 'Go UI' "${mod%/go.mod}"
    if grep -q 'charm.land/bubbletea/v2' "$mod"; then
        ok 'Charm version' 'v2 (charm.land)'
    else
        warn 'Charm version' 'v1, which Charm deprecated' 'Move to charm.land v2 as its own change (references/ui.md, Moving from v1)'
    fi
    if grep -q 'charm.land/huh/v2\|charmbracelet/huh' "$mod"; then ok 'Forms' 'Huh'; else warn 'Forms' 'no Huh' 'Questions (pick, confirm, input) use Huh forms through ui'; fi
    if grep -rqsE 'read -r?p |read -p |select [a-z_]+ in |whiptail|dialog --' --include='*.sh' . 2>/dev/null; then
        warn 'Plain prompts' "$(grep -rlsE 'read -r?p |read -p |select [a-z_]+ in |whiptail|dialog --' --include='*.sh' . | head -n3 | tr '\n' ' ')" 'Ask through ui pick, ui confirm or ui input instead'
    else
        ok 'Plain prompts' 'none'
    fi
    if compgen -G 'tools/ui/*_test.go' >/dev/null; then
        ok 'UI tests' 'present'
    else
        warn 'UI tests' 'none' 'Add tests for the UI render helpers in tools/ui/*_test.go'
    fi
    if git ls-files --error-unmatch bin/ui >/dev/null 2>&1 && [[ -x tools/ui.sh ]]; then
        if [[ -x bin/ui && $(bin/ui version 2>/dev/null) == "$(tools/ui.sh --hash 2>/dev/null)" ]]; then
            ok 'Shipped UI' 'matches tools/ui'
        else
            fail 'Shipped UI' 'older than tools/ui' 'Run: just build, then commit bin/ui with the change'
        fi
    fi
}

audit_docs() {
    local lines
    echo '== Docs'
    if [[ -f README.md ]]; then
        if grep -q 'just doctor' README.md; then ok 'README' 'tells how to run just doctor'; else fail 'README' 'never mentions just doctor' 'Add "Check your machine" near the top'; fi
        if grep -qiE '^(Goal|Status)' README.md; then ok 'README top' 'goal and status'; else warn 'README top' 'no Goal or Status line' 'Start with Goal, Decision and a dated Status'; fi
        audit_readme_commands
    else
        fail README 'missing' 'Add one from the template'
    fi
    if [[ -f AGENTS.md ]]; then
        lines=$(wc -l <AGENTS.md)
        if grep -qi 'where things live' AGENTS.md; then ok 'AGENTS.md' 'has Where things live'; else fail 'AGENTS.md' 'no Where things live table' 'Add the path | what table'; fi
        if grep -qi '^## Rules' AGENTS.md; then ok 'AGENTS.md rules' 'present'; else warn 'AGENTS.md rules' 'none' 'Add the rules from the template'; fi
        if ((lines > MAX_AGENTS_LINES)); then warn 'AGENTS.md size' "$lines lines" 'Keep it a router: move content into docs/ and link it'; fi
    else
        fail AGENTS.md 'missing' 'Add one from the template'
    fi
    if [[ ! -f CLAUDE.md ]]; then
        warn CLAUDE.md 'missing' 'Add it as the single line @AGENTS.md, so Claude Code reads the same file'
    elif grep -qx '@AGENTS.md' CLAUDE.md; then
        ok CLAUDE.md 'points at AGENTS.md'
    else
        warn CLAUDE.md 'not a pointer' 'Make it the single line @AGENTS.md'
    fi
    if [[ -f docs/manual-testing.md ]]; then
        ok 'Manual testing' 'docs/manual-testing.md present'
    else
        warn 'Manual testing' 'docs/manual-testing.md missing' 'List the steps only a person can check'
    fi
}

audit_readme_commands() {
    local missing=() recipe
    if ! has_justfile; then
        return
    fi
    for recipe in $(recipes); do
        if [[ $recipe != help ]] && ! grep -qE "just $recipe([^a-z0-9_-]|$)" README.md; then
            missing+=("$recipe")
        fi
    done
    if ((${#missing[@]})); then
        fail 'README commands' "missing ${missing[*]}" 'Every command appears in a README table'
    else
        ok 'README commands' 'every command is there'
    fi
}

audit_scripts() {
    local f strict=() guard=()
    echo '== Scripts'
    for f in tools/*.sh tools/*/*.sh; do
        if [[ ! -f $f ]]; then
            continue
        fi
        if ! grep -q 'set -euo pipefail' "$f"; then strict+=("$f"); fi
        if ! grep -q 'BASH_SOURCE\[0\]} == "\$0"' "$f"; then guard+=("$f"); fi
    done
    if ((${#strict[@]})); then warn 'Strict mode' "missing in ${strict[*]}" 'Start with set -euo pipefail (bash-style skill)'; else ok 'Strict mode' 'every script'; fi
    if ((${#guard[@]})); then warn 'Source guard' "missing in ${guard[*]}" 'End with the main guard, so tests can source the script'; else ok 'Source guard' 'every script'; fi
    if [[ -d tests ]]; then ok 'Tests' "$(find tests -maxdepth 1 -type f | wc -l) files"; else warn 'Tests' 'no tests/' 'Add offline tests behind just check'; fi
}

audit_safety() {
    echo '== Safety'
    if grep -qsx '/\?\.env' .gitignore; then ok '.env' 'ignored by git'; else fail '.env' 'not in .gitignore' 'Ignore it: private settings live there'; fi
    if [[ -n $(git ls-files .env 2>/dev/null) ]]; then fail '.env' 'committed' 'Remove it from git and rotate anything secret in it'; fi
    if grep -qsE '^/?\.cache/?$' .gitignore; then ok '.cache/' 'ignored by git'; else warn '.cache/' 'not in .gitignore' 'Ignore it: the UI builds into .cache/bin'; fi
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
