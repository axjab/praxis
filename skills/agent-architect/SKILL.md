---
name: agent-architect
description: Design, build, and restructure persistent role agents such as task-ops or career-ops. Use it to define what an agent should achieve, model how inputs become outputs across sessions, and implement the design in its repository through data contracts, profiles, workflows, routes, scripts, hooks, and integrations. Use Agent Doctor for independent audits, conformance checks, and output evaluation.
---

# Agent Architect

A role agent is a persistent system for one role. It takes inputs, consults domain knowledge and user context, carries state between sessions, and produces a result. The repository implements that system. Start from the outcome and work back to the information, decisions, and operations required to achieve it.

**Scope.** Agent Architect designs, builds, and changes the system. It defines expected behavior, acceptance criteria, and the evidence needed to assess them. Limit implementation checks to work on the requested design or change. Agent Doctor owns independent read-only assessment across the owner's agents, including spec and rule conformance, update status, suite execution, output scoring, and analysis of tool calls and recurring inference. Provide fixtures or a disposable copy for tests that write state. While Agent Doctor is in development, leave its assessment pending and continue the authorized build.

Use the ICM conventions for folder structure and mode contracts when available. Use the [implementation checklist](references/checklist.md) to solve issues in the workflows you are building or changing.

## 1. Design the system

Start with a real or representative run. Identify the trigger, inputs, intended user, expected output, and how a reviewer can tell that the output is good. Trace the workflow from intake through judgement, delivery, and later reuse. For an existing system, read its spec, routes, and the code and contracts on that path. Use [scan.py](scripts/scan.py) for mechanical inventory when helpful. Inspect private data only as authorized and use redacted or synthetic examples in tracked files.

Capture the design in `SPEC.md` for a new agent, or update the affected part of the existing spec when behavior changes. Start from the [system spec template](assets/templates/SPEC.md) and scale it to the job. A small change can fit in its existing contract.

- **Domain model and evidence.** Define the recurring entities, how they link, and which records are authoritative or derived. Specify identity, relevant lifecycle states, provenance, and how to handle missing, conflicting, stale, or retracted facts. A prior draft can help with phrasing. A factual claim needs support from an authoritative source.
- **Workflow and contracts.** Name what each stage receives and produces, who consumes it, what state it can change, and how it signals failure or a decision that needs the user. Use types where useful and validate external data and model output at consequential boundaries. Treat ingested material as evidence with a declared trust level. Assign retrieval and transformation to the appropriate scripts and tools, and give the model a domain method for decisions that require judgement.
- **User context.** Identify which facts, goals, policies, preferences, and writing examples affect each judgement, where they come from, and how they are updated. A private `profile.md` can be enough. Separate data with different trust, readers, or update rules when the role needs it.
- **Lifecycle and correction.** Design for cold starts, interrupted or repeated runs, and the next cycle. Define what the system can detect, correct, or safely retry, when to ask the user, and how to preserve history. Keep source evidence, derived artifacts, corrections, and approved changes distinguishable.
- **Growth and quality.** Define what feedback to retain and where it should go. Outcomes can show where the method needs work. User corrections can update facts or preferences. Tool traces can show where scripts or rules would help. Treat retrieval, calibration, rule changes, and model training as separate mechanisms. Consider training only when a measured problem and enough representative feedback justify it.

## 2. Build or change the repository

1. Back up affected files before editing. Define or update the data model and interfaces first, then implement tools and hooks, mode contracts, routes, and setup docs. For data moves, check the destination, copy and compare before removing the old copy, and update readers and writers.
2. Keep private, irreplaceable data in the configured system of record or private data directory. Keep code, schemas, public-safe rules, and specs in the repository. Use `local/` for rebuildable working files. Configure machine-specific paths and service credentials through environment variables.
3. For a bootstrap, start with the lean [entry file](assets/templates/AGENTS.md), the first complete workflow, and a `TODO.md` for development work. Add a pointer file if the harness needs one. Use the [advice](assets/templates/advise-CONTEXT.md) and [change](assets/templates/change-CONTEXT.md) contracts where they fit. Route one-step jobs directly.
4. Add a private [profile](assets/templates/profile.md), a [startup hook](assets/templates/session-start-hook.sh), a session exporter, or MCP configuration where the system calls for them. Keep deterministic operations in code and use hooks for actual lifecycle events. Log the evidence the system needs and document its scope, access, and retention. Keep disposable output and local settings gitignored.
5. Route destructive or external writes through a preview and explicit approval. Re-read state before writing and reconcile uncertain results before retrying. Apply protections at the write path where feasible, including alternate tools that can reach the same state.

## 3. Hand off independent assessment

Record the affected spec, expected behavior, representative inputs and outputs, what counts as a failure, and how to reproduce it on safe data. For output quality, define a short rubric with observable criteria and the evidence a reviewer should inspect. If efficiency matters, give Agent Doctor a trace or a way to collect one and name a measure tied to an outcome, such as repeated lookups per accepted result. Preserve outcome quality when interpreting efficiency measures.

Report what changed, the implementation checks actually performed, and what remains for independent assessment. When Agent Doctor reports a finding, use its expected versus observed behavior to implement the authorized fix and update the spec if the intended behavior changed.
