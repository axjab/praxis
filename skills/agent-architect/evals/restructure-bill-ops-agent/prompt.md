---
tags: [agent-architect]
max_turns: 60
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

Fix bill-ops for me: drop the Penny persona, add approval before anything destructive (paying, cancelling, deleting), give it a profile for my budget and goals, move anything private that isn't really a cache out of local/, and let the hook handle the session-start check instead of AGENTS.md. Keep AGENTS.md lean.

Input files: bill-ops
