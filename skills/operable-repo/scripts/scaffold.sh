#!/usr/bin/env bash
# Copy the operable-repo templates into a repository, without overwriting
# anything that is already there.
#
#   scaffold.sh DIR NAME ["PURPOSE"]
#
# NAME is the repo's short name (the UI badge, the log folder); PURPOSE is the
# one line the justfile, README and AGENTS.md start with. Prints one line per
# file: "created", or "exists" for a file it left alone, which you merge by
# hand. Placeholders it cannot fill stay in CAPITALS (GOAL_DECISION, DATE,
# STATUS_LINE): search for them afterwards.
set -euo pipefail

main() {
    if (($# < 2)); then
        echo 'Usage: scaffold.sh DIR NAME ["PURPOSE"]' >&2
        exit 2
    fi
    templates=$(cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/../assets/templates" && pwd)
    target=$1
    name=$2
    purpose=${3:-REPO_PURPOSE}
    require_valid_name
    mkdir -p "$target"
    copy_templates
    report_placeholders
}

require_valid_name() {
    if [[ ! $name =~ ^[a-z][a-z0-9-]*$ ]]; then
        echo "NAME must be lower case letters, digits and dashes, like bloodborne or host-config: not \"$name\"" >&2
        exit 2
    fi
}

copy_templates() {
    local rel dest
    while IFS= read -r -d '' rel; do
        rel=${rel#./}
        dest=$target/$(published_path "$rel")
        if [[ -e $dest ]]; then
            echo "exists   ${dest#"$target"/}"
            continue
        fi
        mkdir -p "$(dirname "$dest")"
        fill_placeholders <"$templates/$rel" >"$dest"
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
    local env title
    env=$(tr 'a-z-' 'A-Z_' <<<"$name")
    title=$(sed 's/-/ /g; s/^./\U&/' <<<"$name")
    sed -e "s|REPO_ENV|$env|g" -e "s|REPO_NAME|$name|g" -e "s|REPO_TITLE|$title|g" \
        -e "s|REPO_PURPOSE|$(escape "$purpose")|g"
}

escape() {
    sed 's/[|&\\]/\\&/g' <<<"$1"
}

report_placeholders() {
    local left
    left=$(grep -rlE 'REPO_PURPOSE|GOAL_DECISION|STATUS_LINE|\bDATE\b' "$target" --include='*.md' --include=justfile 2>/dev/null || true)
    if [[ -n $left ]]; then
        echo
        echo 'Fill these placeholders:'
        sed "s|^$target/|  |" <<<"$left"
    fi
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
