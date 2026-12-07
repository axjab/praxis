#!/usr/bin/env bash
# dispatch.sh <Event>: run the current project's drop-in hooks for one Claude Code event, as if each were registered
# on its own. Praxis ships this mechanism only; each project brings its own hooks.
#
# Drop-ins: every executable file in $CLAUDE_PROJECT_DIR/.agent/hook.d/<Event>/, in name order (10-..., 20-...).
# CLAUDE_PROJECT_DIR is the folder the session started in; it does not move when Claude changes directory. If it is
# unset, the event's cwd is used instead. A project without .agent/hook.d/ runs no hooks.
#
# The contract for a drop-in is the one Claude Code gives a hook: the event as JSON on stdin; exit 0 = fine,
# exit 2 = block (stderr goes to Claude), other = error (stderr shown, nothing blocked). On exit 0 it prints one JSON
# object or nothing. Claude Code accepts a single JSON object per hook, so this merges them: later keys win, except
# systemMessage and hookSpecificOutput.additionalContext, which are joined line by line so that no drop-in is lost.

#
# The convention: a folder with .agent/ is an agent workspace root. When a session starts (SessionStart, source
# startup) in a folder without .agent/, below one that has it, the person gets a one-line hint (after an empty line)
# that a workspace root is above. A hint, never a block: starting lower down is often intentional. $HOME is never a root.

# start_hint <project> <source>: print the hint, or nothing.
start_hint() {
  local start=$1 source=$2 dir levels=1 events
  [ "$source" = startup ] && [ ! -d "$start/.agent" ] || return 0
  dir=$(dirname "$start")
  while [ "$dir" != / ] && [ "$dir" != "$HOME" ]; do
    if [ -d "$dir/.agent" ]; then
      events=$(for e in "$dir/.agent/hook.d"/*/; do
                 [ -d "$e" ] && find "$e" -maxdepth 1 -type f -perm -u+x | grep -q . && basename "$e"
               done | sort | paste -sd, - | sed 's/,/, /g')
      printf '\n⚠️ .agent/ found %d level%s up at %s (%s). Is this intentional?' \
        "$levels" "$([ "$levels" -eq 1 ] || echo s)" "$dir" "${events:+hooks: }${events:-no hooks}"
      return 0
    fi
    dir=$(dirname "$dir")
    levels=$((levels + 1))
  done
}

event=${1:?usage: dispatch.sh <Event>}
if ! command -v jq >/dev/null 2>&1; then
  # jq reads the event and merges the outputs. Without it, stay silent unless this event has drop-ins to run.
  for hook in "${CLAUDE_PROJECT_DIR:-$PWD}/.agent/hook.d/$event"/*; do
    [[ -f $hook && -x $hook ]] || continue
    echo "hook.d: jq is required to run $hook; install jq (https://jqlang.org)" >&2
    exit 1
  done
  exit 0
fi
input=$(cat)                          # stdin can be read once; every drop-in gets the same copy
project=${CLAUDE_PROJECT_DIR:-$(jq -r '.cwd // empty' <<<"$input")}
[ -n "$project" ] || exit 0
dir="$project/.agent/hook.d/$event"

outputs=()
if [ "$event" = SessionStart ]; then
  hint=$(start_hint "$project" "$(jq -r '.source // empty' <<<"$input")" 2>/dev/null)
  [ -n "$hint" ] && outputs+=("$(jq -n --arg m "$hint" '{systemMessage: $m}')")
fi

errfile=$(mktemp)
trap 'rm -f "$errfile"' EXIT

for hook in "$dir"/*; do               # no hook.d: the glob stays literal and the test below skips it
  [[ -f $hook && -x $hook ]] || continue
  out=$(printf '%s' "$input" | "$hook" 2>"$errfile")
  rc=$?
  case $rc in
    0) ;;
    2) cat "$errfile" >&2; exit 2 ;;    # the first block wins; later drop-ins don't run
    *) { echo "hook.d: $hook exited $rc"; cat "$errfile"; } >&2; continue ;;
  esac
  cat "$errfile" >&2                    # exit 0 with stderr: keep it visible in debug output
  [ -n "$out" ] || continue
  if jq -e 'type == "object"' >/dev/null 2>&1 <<<"$out"; then
    outputs+=("$out")
  else
    echo "hook.d: $hook printed something that is not a JSON object; ignored" >&2
  fi
done

[ ${#outputs[@]} -gt 0 ] || exit 0
printf '%s\n' "${outputs[@]}" | jq -s '
  . as $all
  | reduce $all[] as $o ({}; . * $o)
  | ([$all[].systemMessage | strings]) as $sm
  | ([$all[].hookSpecificOutput.additionalContext? | strings]) as $ac
  | if ($sm | length) > 0 then .systemMessage = ($sm | join("\n")) else . end
  | if ($ac | length) > 0 then .hookSpecificOutput.additionalContext = ($ac | join("\n")) else . end'
