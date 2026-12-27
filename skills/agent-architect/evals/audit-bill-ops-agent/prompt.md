---
tags: [agent-architect]
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

This is bill-ops, my bills and subscriptions assistant (Claude Code + a Ledger MCP server). I plan to rebuild how it handles recurring bills and savings advice. Give me a design for the affected routes, approval rules, startup, profile, and persistent state. Ground it in the current implementation, propose acceptance cases, and tell me what to hand over to Agent Doctor for independent assessment. Agent Doctor is still in development. Keep this to design and leave the repository as it is.

Input files: bill-ops
