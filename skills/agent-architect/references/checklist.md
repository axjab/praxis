# Role-agent implementation checklist

Use the relevant checks when designing or changing a workflow. `scan.py` can supply mechanical observations about the repository. Agent Doctor owns comprehensive independent audits and quality measurement.

## Contents
1. Scope and identity
2. Routes and tools (data → scripts → inference)
3. Writes and safety
4. Data placement and configuration
5. Profile and memory
6. Hooks and lifecycle
7. Feedback and correction
8. Wording: contradictions, dead weight, context cost
9. Consistency outside the entry file

## 1. Scope and identity

- **Using vs. developing mixed together.** Objectives about building the agent ("Build the smartest...", "Check each piece of work against them") apply to every session, so a one-line user request gets weighed against development goals. *Fix:* a "Two kinds of work" section: role work follows routes; development work lives in a backlog (`TODO.md`) and is checked against objectives.
- **Responsibilities the routes don't cover.** The intro promises create/update/remove/research/insight, but routes exist for one or two jobs. *Fix:* see section 2. Drop the responsibilities list once routes cover it, because the routes are the real contract.
- **"Similar to X" objectives.** Undefined unless the agent reads X, which costs context in every development session. *Fix:* distill what to take from X into a local `SPEC.md` (or a backlog item to write one) and say not to research X until it exists.

## 2. Routes and tools

- **Unrouted recurring jobs** (judgement needed). Use the owner's examples, backlog, and any Agent Doctor findings to identify recurring jobs. *Fix:* define the route, any required stage contracts, and the result the user should get. A job with real steps gets a mode folder with `CONTEXT.md` (inputs, process, outputs, check). A one-step job stays a single route row.
- **Unrouted scripts** (scan). A script no route or mode names is a script the agent may never use. *Fix:* route it, fold it into a mode's process, or delete it.
- **Tool choice unstated.** MCP server vs. scripts vs. raw HTTP: if the entry file doesn't say which reaches the system of record, the agent picks differently each time. *Fix:* one line in "Where things live".
- **Mode contracts incomplete** (scan). Missing Inputs/Process/Outputs/Check. *Fix:* icm-architect's stage contract.

## 3. Writes and safety

- **No approval gate on destructive actions.** Often only "create" has a preview-and-yes. Delete, archive, cancel, bulk, overwrite, schedule rewrites, and anything that reaches outside (send, submit, pay, publish) have none. *Fix:* a change mode that classifies each write. Destructive writes get a before/after preview and an explicit yes. Non-destructive writes go straight through, because gating every edit trains the user to approve without reading.
- **Stale-view writes.** Writing from a listing made earlier in the session. *Fix:* re-read affected items right before writing; never retry an uncertain write without re-reading.
- **Verify alarming output before reporting it.** Tests or scripts that print "Created #42" may be mocked. Check the test before telling the user something was written to their real system.

## 4. Data placement and configuration

- **Records lack clear meaning or ownership.** A file layout alone leaves state transitions, provenance, and authority ambiguous. *Fix:* specify entities, stable identifiers, authoritative stores, and derived artifacts in the system spec. Add executable validation where invalid input could cross into downstream state or a consequential output.
- **No single map of where things live.** Keep one "Where things live" table and use the system spec for semantics and interfaces.
- **Persistent state in a cache folder.** A checkpoint or log in `local/` described as "cache" gets wiped one day. *Rule of thumb:* can a script rebuild it? Yes → `local/` (gitignored, disposable). No → `${ROLE}_DATA_DIR` (private, persistent). Session logs derived from Claude Code transcripts are not rebuildable for long: transcripts are cleaned up (30 days by default), so the log is the only copy.
- **Stale rules inside scripts** (scan). A startup check that enforces an old schema ("data dir must contain only sentinel.md") silently blocks the new placement. *Fix:* remove or update the rule in the script, and grep the backlog and README for mentions.
- **Hardcoded values** (scan). Absolute paths (`/home/...`, `/workspace/...`), service URLs and hostnames in tracked files. They break on another machine and leak private details once the repo is public. *Fix:* environment variables (`.mcp.json` takes `${VAR}`), relative paths, links for external projects.
- **Undocumented env vars** (scan). A variable used by scripts but missing from the README setup.
- **Borrowed jargon.** Terms copied from the inspiration project ("job stages", "pipeline") that mean nothing here. *Fix:* describe what is actually there.

## 5. Profile and memory

- **No home for facts about the user.** Give goals, preferences and constraints a private home, such as `${ROLE}_DATA_DIR/profile.md`. Keep evidence with its sources and define which profile and evidence inputs each decision needs. Establish how user corrections update those inputs.
- **Memory rule unclear.** Decide with the owner: hard (nothing in Claude Code memory; enforce with `autoMemoryEnabled: false` in a *tracked* `.claude/settings.json`) or soft (memory allowed if a copy exists in the data dir or `local/`). State it in one sentence near the top. Either way, the test is the same: a fresh session must recover everything from files.
- **Settings conflicts** (scan). The same MCP server in both enabled and disabled lists; a memory setting in a gitignored file that clones won't get.

## 6. Hooks and lifecycle

- **Instructions for deterministic things.** "At session start, run X" in the entry file: the model can't reliably tell a session started (resume, clear, compact), and it costs a tool call every time. *Fix:* a SessionStart hook runs it on every source. On failure it sends `systemMessage` (user) and `additionalContext` (agent); the entry file keeps only a route for "failure message in context". See `assets/templates/session-start-hook.sh`.
- **Hook output the agent never sees** (scan). `systemMessage` alone reaches only the user.
- **Undetectable triggers.** "When the session ends, save a checkpoint." *Fix:* observable triggers ("the user says they're done for now, or asks to save").
- **Hidden dispatcher** (scan). Hook files that no settings file wires up mean a plugin runs them. *Fix:* put it in the README setup, or nothing gets logged or checked on a fresh machine.
- **Leftover demo hooks** (hello-world drop-ins). Delete.
- **Counts that lie.** A greeting that counts every file in the data dir as an item. *Fix:* count by a precise pattern (e.g. `[0-9]*.md` for `<id>.md` snapshots).

## 7. Feedback and correction

- **Feedback has no consumer.** Route supported new facts and user corrections into the appropriate record. Preserve outcomes against the output that preceded them. If Agent Doctor will evaluate traces, document useful events, access, and retention. Agent Doctor identifies recurring inference or tool use that merits a design change. Agent Architect implements changes within the owner's authorized scope.
- **Recovery cannot tell what succeeded.** Specify what remains valid after a partial failure, how to reconcile current state, and what makes a retry safe. For ambiguous factual corrections or irreversible actions, carry the evidence and decision back to the user.
- **Success is subjective or underspecified.** Give each important output a few criteria with examples of strong and weak results. Add deterministic checks for mechanically testable requirements and a rubric for the judgement calls. Give Agent Doctor representative cases and the expected observations.

## 8. Wording

- **Contradictions.** "Be proactive / offer insight" vs. "wait for instructions / never act unasked". *Fix:* "Act only when asked. Insight goes in your reply; changes wait for a request."
- **Dead weight.** A persona name or attribution that changes no behaviour (scan). "If ambiguous, ask", which the model does anyway. Descriptions of plumbing. Every line of the entry file is paid for on every turn.
- **Context traps.** Mentions that pull in unrelated context: a skill's name (it triggers the skill), a link to an external repo, "see the whole folder". Keep the *practice* (e.g. ICM structure) and drop the *trigger word*, unless the owner wants that skill used.
- **Terminology drift.** "Directory / workspace / repository / folder" for the same thing. Pick one.
- **Instructions a model can't follow.** For example "don't think about it". Replace with a mechanism (a hook) or a concrete rule.

## 9. Consistency outside the entry file

After any rename, removal or move, grep the whole repo: README, backlog, diagrams (SVG/HTML labels), hook messages, script comments and docstrings, and mode contracts. The usual leftovers: the old persona name in a greeting hook, old paths in the backlog, data-dir mentions in a script header, and a nested `.git` in a vendored skill (submodule it or drop it before publishing).
