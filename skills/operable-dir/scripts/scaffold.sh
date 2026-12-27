#!/usr/bin/env bash
# Copy an operable-dir starter into a directory, without overwriting anything
# that is already there.
#
#   scaffold.sh [--variant minimal|provisioning] DIR NAME ["PURPOSE"]
#
# minimal (default) creates a root justfile, a tiny interface check, README,
# AGENTS router and docs/manual-testing.md. provisioning adds the full machine
# setup starter (doctor, install, update, Charm UI, tests). NAME is the short
# name (badge, log folder); PURPOSE is the one line the justfile, README and
# AGENTS.md start with. Prints one line per file: "created", or "exists" for a
# file it left alone, which you merge by hand. Placeholders it cannot fill stay
# in CAPITALS (GOAL_DECISION, STATUS_LINE, DATE): search for them afterwards.
set -euo pipefail

readonly VARIANTS=(minimal provisioning)

main() {
    local variant=minimal
    if (($# >= 2)) && [[ $1 == --variant || $1 == -v ]]; then
        variant=$2
        shift 2
    fi
    if (($# < 2)) || (($# > 3)); then
        echo 'Usage: scaffold.sh [--variant minimal|provisioning] DIR NAME ["PURPOSE"]' >&2
        exit 2
    fi
    require_valid_variant "$variant"
    target=$1
    name=$2
    purpose=${3:-REPO_PURPOSE}
    require_valid_name "$name"
    templates=$(cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/../assets/templates/$variant" && pwd)
    mkdir -p "$target"
    copy_templates "$templates" "$target" "$name" "$purpose"
    report_placeholders "$target"
}

require_valid_variant() {
    local v
    for v in "${VARIANTS[@]}"; do
        if [[ $1 == "$v" ]]; then
            return
        fi
    done
    echo "Unknown variant \"$1\". Choose one of: ${VARIANTS[*]}" >&2
    exit 2
}

require_valid_name() {
    if [[ ! $1 =~ ^[a-z][a-z0-9-]*$ ]]; then
        echo "NAME must be lower case letters, digits and dashes, like bloodborne or host-config: not \"$1\"" >&2
        exit 2
    fi
}

copy_templates() {
    local templates=$1 target=$2 name=$3 purpose=$4 rel dest
    while IFS= read -r -d '' rel; do
        rel=${rel#./}
        dest=$target/$(published_path "$rel")
        if [[ -e $dest ]]; then
            echo "exists   ${dest#"$target"/}"
            continue
        fi
        mkdir -p "$(dirname "$dest")"
        fill_placeholders "$name" "$purpose" <"$templates/$rel" >"$dest"
        if [[ $dest == *.sh ]]; then
            chmod +x "$dest"
        fi
        echo "created  ${dest#"$target"/}"
    done < <(cd "$templates" && find . -type f -print0 | sort -z)
}

# The templates keep gitignore without its dot, so it does not apply to the skill itself.
published_path() {
    if [[ $1 == gitignore ]]; then
        echo .gitignore
    else
        echo "$1"
    fi
}

fill_placeholders() {
    local name=$1 purpose=$2 env title
    env=$(tr 'a-z-' 'A-Z_' <<<"$name")
    title=$(sed 's/-/ /g; s/^./\U&/' <<<"$name")
    sed -e "s|REPO_ENV|$env|g" -e "s|REPO_NAME|$name|g" -e "s|REPO_TITLE|$title|g" \
        -e "s|REPO_PURPOSE|$(escape "$purpose")|g"
}

escape() {
    sed 's/[|&\\]/\\&/g' <<<"$1"
}

report_placeholders() {
    local target=$1 left
    left=$(grep -rlE 'REPO_PURPOSE|GOAL_DECISION|STATUS_LINE|\bDATE\b' "$target" \
        --include='*.md' --include=justfile 2>/dev/null || true)
    if [[ -n $left ]]; then
        echo
        echo 'Fill these placeholders:'
        sed "s|^$target/|  |" <<<"$left"
    fi
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
