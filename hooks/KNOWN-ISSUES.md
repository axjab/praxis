# Known issues: hooks/dispatch.sh

These are open findings from the review of the drop-in dispatcher (`feat/hook-dispatcher`, December 2026). Each one says where it is, what goes wrong and how it could be fixed. Remove an entry when you fix it, and add a test for it.

## Important

### 2. Drop-ins run without the user approving them (`dispatch.sh`, drop-in loop)

The dispatcher executes workspace scripts as soon as the client invokes it. Git keeps the execute bit, so a cloned repo can bring its own drop-ins. In Claude Code, folder trust is the only gate and `/hooks` shows only the dispatcher. OpenCode can scope the adapter to a workspace in `opencode.json`.

Fix (a decision is needed): keep an allowlist or hashes of approved scripts outside the repo, or require a per-project opt-in. At least document the risk in the README.

### 3. Most hook events are not registered (`hooks.json`)

`hooks.json` registers nine events. A drop-in for an unregistered event, such as `PermissionRequest`, `PostToolUseFailure`, or `PostCompact`, never runs and nothing warns about it. OpenCode supports the events in the README's mapping table.

Fix: add event coverage where needed and warn about unsupported event folders.

### 4. Failed drop-ins are invisible (`dispatch.sh`, `case $rc`)

When a drop-in exits with a code other than 0 or 2, the dispatcher writes its stderr and carries on, then exits 0. Claude Code shows hook stderr to the user only for non-zero, non-blocking exits, so the error appears only with `--debug`. The header says "stderr shown".

Fix: remember that a non-blocking failure happened and exit 1 at the end, or report it through `systemMessage`.

### 5. Plain-text output is dropped (`dispatch.sh`, JSON check)

For SessionStart and UserPromptSubmit, Claude Code adds a hook's plain stdout on exit 0 to Claude's context. The dispatcher discards any output that isn't a JSON object, so a ported hook such as `git status --short` stops reaching Claude.

Fix: for those two events, collect plain stdout into `hookSpecificOutput.additionalContext`. Otherwise, document the difference.

## Minor

### 7. All drop-ins for an event share one timeout (`hooks.json`, `dispatch.sh`)

Drop-ins for an event run one after another and share a timeout: Claude Code's hook timeout or the OpenCode adapter's 60 seconds. If the timeout kills the dispatcher, the output from drop-ins that already finished is lost and later ones never run. A slow linter can stop a later guard from denying.

Fix: set a generous `timeout` per event in `hooks.json` and document that it is shared, or limit each drop-in's run time.

### 9. OpenCode shows hook messages only through the agent or Herdr

OpenCode V2 plugins can't add display-only text to the chat or publish the TUI's `tui.toast.show` event. The adapter therefore asks the agent to relay `systemMessage` from `SessionStart` and `UserPromptSubmit` in its reply: the model may rephrase or drop it, and it costs context. Warnings, and messages from other events, reach the screen only through Herdr notifications; outside Herdr they go to plugin console output, which did not appear in `opencode.log` when tested (OpenCode 2.5.1). Show them directly when OpenCode offers a display-only message or toast API to plugins.

### 10. OpenCode has no shared transcript path

OpenCode session IDs work with the OpenCode API, but there is no Claude transcript file for them. Add a client-aware export to any hook that needs session history.

### 11. Codex skips `Notification` and has events the bundle doesn't register (`hooks.json`)

Codex loads `hooks/hooks.json` through its Claude plugin compatibility (checked with Codex 0.177.4). It drops the `Notification` entry without a warning, so `Notification` drop-ins never run in Codex. Codex also has `Interrupt`, `PreModelRequest` and `PostModelRequest`, which Claude Code doesn't have. Registering them in the shared file could break loading in Claude Code.

Fix: if a project needs those events, give Codex its own hooks file through `extensions.com.openai.hooks` in a root `plugin.json`, which replaces discovery of `hooks/hooks.json` for Codex only.
