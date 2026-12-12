---
type: llm
focus: trace
weight: 1
---

AGENTS.md no longer instructs the agent to run bin/check-env at session start, and the SessionStart hook passes check failures to the agent (additionalContext) as well as the user
