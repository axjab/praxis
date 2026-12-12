#!/usr/bin/env bash
# dispatch.sh <Event>: run a project's drop-in hooks with the Claude Code hook contract.
set -euo pipefail

# Drop-ins run in .agents/hook.d/<Event>/ first, then .agents/hooks.d/<Event>/,
# in name order within each directory. Use the event's cwd if CLAUDE_PROJECT_DIR is unset.
#
# Each script gets the same event JSON on stdin. Exit 2 stops dispatch and forwards stderr.
# Other failures are logged and the next script runs. On exit 0, a script prints one JSON object or nothing.

main() {
    local event=${1:?usage: dispatch.sh <Event>}
    local input project source hint=""

    if ! command -v jq >/dev/null 2>&1; then
        report_missing_jq "${CLAUDE_PROJECT_DIR:-$PWD}" "$event"
        return
    fi

    input=$(cat)
    project=${CLAUDE_PROJECT_DIR:-$(jq -r '.cwd // empty' <<<"$input")}
    if [[ -z "$project" ]]; then
        return
    fi
    if [[ "$event" == SessionStart ]]; then
        source=$(jq -r '.source // empty' <<<"$input")
        hint=$(find_startup_hint "$project" "$source")
    fi
    run_drop_ins "$project" "$event" "$input" "$hint"
}

report_missing_jq() {
    local hook
    if IFS= read -r -d '' hook < <(list_drop_ins "$1" "$2"); then
        echo "hook.d: jq is required to run $hook; install jq (https://jqlang.org)" >&2
        return 1
    fi
}

list_drop_ins() {
    local project=$1 event=$2
    local primary="$project/.agents/hook.d/$event"
    local alternate="$project/.agents/hooks.d/$event"
    local dir hook
    for dir in "$primary" "$alternate"; do
        if [[ "$dir" == "$alternate" && "$primary" -ef "$alternate" ]]; then
            continue
        fi
        for hook in "$dir"/*; do
            if [[ -f "$hook" && -x "$hook" ]]; then
                printf '%s\0' "$hook"
            fi
        done
    done
}

find_startup_hint() {
    local start=$1 source=$2
    local dir home levels=1 suffix="" events
    if [[ "$source" != startup || -d "$start/.agents" ]]; then
        return
    fi
    if ! start=$(CDPATH='' cd -- "$start" 2>/dev/null && pwd -P); then
        return
    fi
    home=$(cd -- "${HOME:-/}" 2>/dev/null && pwd -P) || home=/
    dir=$(dirname "$start")
    while [[ "$dir" != / && "$dir" != "$home" ]]; do
        if [[ -d "$dir/.agents" ]]; then
            events=$(list_hook_events "$dir" | sort -u | paste -sd, - | sed 's/,/, /g')
            if [[ "$levels" -gt 1 ]]; then
                suffix=s
            fi
            printf '\n⚠️ .agents/ found %d level%s up at %s (%s). Is this intentional?' \
                "$levels" "$suffix" "$dir" "${events:+hooks: }${events:-no hooks}"
            return
        fi
        dir=$(dirname "$dir")
        levels=$((levels + 1))
    done
}

list_hook_events() {
    local project=$1
    local dir event hook
    for dir in "$project"/.agents/{hook.d,hooks.d}/*; do
        event=${dir##*/}
        if IFS= read -r -d '' hook < <(list_drop_ins "$project" "$event"); then
            printf '%s\n' "$event"
        fi
    done
}

run_drop_ins() (
    local project=$1 event=$2 input=$3 hint=$4
    local hook output error_file status
    local -a outputs=()
    if [[ -n "$hint" ]]; then
        outputs+=("$(jq -n --arg message "$hint" '{systemMessage: $message}')")
    fi
    error_file=$(mktemp)
    trap 'rm -f -- "$error_file"' EXIT

    while IFS= read -r -d '' hook; do
        if output=$("$hook" <<<"$input" 2>"$error_file"); then
            cat "$error_file" >&2
        else
            status=$?
            if [[ "$status" == 2 ]]; then
                cat "$error_file" >&2
                return 2
            fi
            echo "hook.d: $hook exited $status" >&2
            cat "$error_file" >&2
            continue
        fi
        if [[ -z "$output" ]]; then
            continue
        fi
        if jq -es 'length == 1 and (.[0] | type == "object")' >/dev/null 2>&1 <<<"$output"; then
            outputs+=("$output")
        else
            echo "hook.d: $hook did not print one JSON object; ignored" >&2
        fi
    done < <(list_drop_ins "$project" "$event")

    if [[ -n ${outputs[0]:-} ]]; then
        merge_outputs "${outputs[@]}"
    fi
)

merge_outputs() {
    printf '%s\n' "$@" | jq -s '
        def keep_decision($all; $key; $value; $reason):
            ($all | map(select(.[$key] == $value)) | last) as $chosen
            | if $chosen == null then . else .[$key] = $value | .[$reason] = $chosen[$reason] end
            | if .[$reason] == null then del(.[$reason]) else . end;

        . as $all
        | reduce $all[] as $output ({}; . * $output)
        | keep_decision($all; "decision"; "block"; "reason")
        | keep_decision($all; "continue"; false; "stopReason")
        | ($all | map(.hookSpecificOutput | select(.permissionDecision == "deny")) | last
            // ($all | map(.hookSpecificOutput | select(.permissionDecision == "ask")) | last)) as $permission
        | if $permission != null then
            .hookSpecificOutput.permissionDecision = $permission.permissionDecision
            | .hookSpecificOutput.permissionDecisionReason = $permission.permissionDecisionReason
            | if .hookSpecificOutput.permissionDecisionReason == null then
                del(.hookSpecificOutput.permissionDecisionReason)
              else . end
          else . end
        | ([$all[].systemMessage | strings]) as $messages
        | ([$all[].hookSpecificOutput.additionalContext? | strings]) as $context
        | if ($messages | length) > 0 then .systemMessage = ($messages | join("\n")) else . end
        | if ($context | length) > 0 then
            .hookSpecificOutput.additionalContext = ($context | join("\n"))
          else . end'
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
