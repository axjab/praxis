# Known issues: hooks/dispatch.sh

These are open findings from the review of the drop-in dispatcher (`feat/hook-dispatcher`, December 2026). Each one says where it is, what goes wrong and how it could be fixed. Remove an entry when you fix it, and add a test for it.

## Important

### 1. A later drop-in can undo a deny or block (`dispatch.sh`, final `jq` merge)

The outputs are merged with `. * $o`, so the last value wins for `hookSpecificOutput.permissionDecision`, `decision`, `continue` and `stopReason`. If `PreToolUse/10-deny.sh` prints `permissionDecision: "deny"` and `20-allow.sh` prints `"allow"`, the result is `"allow"` with the deny's reason, and the tool call runs without a prompt. As separate hooks, the deny would win.

Fix: merge decisions the way Claude Code does for separate hooks. Deny beats ask, ask beats allow, and any `decision: "block"` or `continue: false` sticks. Keep each reason with its own decision.

### 2. Drop-ins run without the user approving them (`dispatch.sh`, drop-in loop)

With the bundle installed, every executable in `$CLAUDE_PROJECT_DIR/.agent/hook.d/<Event>/` runs on every event. Git keeps the execute bit, so cloning a repo with `.agent/hook.d/SessionStart/10-x.sh` and starting `claude` there runs that script. Claude Code's folder-trust prompt is the only gate, and `/hooks` shows only the dispatcher.

Fix (a decision is needed): keep an allowlist or hashes of approved scripts outside the repo, or require a per-project opt-in. At least document the risk in the README.

### 3. Most hook events are not registered (`hooks.json`)

AGENTS.md says the dispatcher is registered "for every event", but `hooks.json` lists 9: SessionStart, UserPromptSubmit, PreToolUse, PostToolUse, Stop, SubagentStop, PreCompact, Notification and SessionEnd. Claude Code documents about 34, including PermissionRequest, PermissionDenied, PostToolUseFailure, SubagentStart, StopFailure, PostCompact, CwdChanged and FileChanged. A drop-in for an unregistered event never runs, and nothing warns about it. The `Manifest` test checks only the events that are listed.

Fix: register every event in the current hooks reference (https://code.claude.com/docs/en/hooks), or document the supported list. Then add a test that fails when a `hook.d/<Event>/` folder names an unregistered event.

### 4. Failed drop-ins are invisible (`dispatch.sh`, `case $rc`)

When a drop-in exits with a code other than 0 or 2, the dispatcher writes its stderr and carries on, then exits 0. Claude Code shows hook stderr to the user only for non-zero, non-blocking exits, so the error appears only with `--debug`. The header says "stderr shown".

Fix: remember that a non-blocking failure happened and exit 1 at the end, or report it through `systemMessage`.

### 5. Plain-text output is dropped (`dispatch.sh`, JSON check)

For SessionStart and UserPromptSubmit, Claude Code adds a hook's plain stdout on exit 0 to Claude's context. The dispatcher discards any output that isn't a JSON object, so a ported hook such as `git status --short` stops reaching Claude.

Fix: for those two events, collect plain stdout into `hookSpecificOutput.additionalContext`. Otherwise, document the difference.

### 6. The startup hint can say "no hooks" when there are hooks (`dispatch.sh`, `start_hint`)

The hint counts drop-ins with `find -type f -perm -u+x`. That skips symlinked scripts and checks only the owner's execute bit. The loop that runs them uses `[[ -f && -x ]]`, which follows symlinks and checks whether the current user can run the file. A workspace whose only drop-in is a symlink gets "(no hooks)".

Fix: count with the same `-f`/`-x` test the loop uses.

## Minor

### 7. All drop-ins for an event share one timeout (`hooks.json`, `dispatch.sh`)

Drop-ins for an event run one after another in a single hook, which has a 60-second default timeout. If the timeout kills the dispatcher, the output from drop-ins that already finished is lost and later ones never run. A slow linter can stop a later guard from denying.

Fix: set a generous `timeout` per event in `hooks.json` and document that it is shared, or limit each drop-in's run time.

### 8. `start_hint` can loop forever (`dispatch.sh`, `start_hint`)

With a relative project path, `dirname` eventually returns `.`, which never equals `/` or `$HOME`. A `$HOME` with a trailing slash also never matches, so the walk goes past home. Claude Code normally sets an absolute `CLAUDE_PROJECT_DIR`, so this is unlikely to happen in practice.

Fix: make the path absolute first (`start=$(cd "$start" && pwd -P)`), and stop when `dirname` returns its own input.
