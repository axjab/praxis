#!/usr/bin/env bash
# SessionStart hook: runs bin/init-check on every session start (startup, resume, clear, compact).
# Fails -> its output word for word, to the user (systemMessage) and to the agent (additionalContext),
# so the entry file needs no "run the check at session start" instruction.
# OK -> greeting on fresh launches (source=startup) only.
source=$(jq -r '.source // empty')     # event JSON on stdin

root="${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "$0")/../../.." && pwd)}"
if ! out="$("$root/bin/init-check" 2>&1)"; then
  jq -n --arg m "⚠️  $out" --arg c "bin/init-check failed: $out" \
    '{systemMessage: $m, hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $c}}'
  exit 0
fi
[ "$source" = startup ] || exit 0
jq -n --arg m "👋 {repo-name} online." '{systemMessage: $m}'
exit 0
