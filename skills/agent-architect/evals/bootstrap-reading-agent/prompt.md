---
tags: [agent-architect]
max_turns: 60
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

I want a new agent repo, reading-ops, for my reading list and paper notes. Zotero is the source of truth and there's a zotero-mcp server for it. Set up the skeleton in ./reading-ops. It should know what topics I care about, recommend what to read next, and never delete or merge things in Zotero without asking me.
