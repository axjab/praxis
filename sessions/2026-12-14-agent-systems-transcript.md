# Session excerpts on persistent role agents

December 14, 2026. The owner's central observation is quoted below. The rest condenses the discussion and captures questions for future Agent Architect and Agent Doctor development.

## Design the system around the result

> The way I see it, these three are NOT simple file trees, THEY ARE SYSTEMS.

A role agent has a purpose, inputs, state, a method for making decisions, outputs, and feedback. Its repository carries that system across sessions. Start with one representative run. Follow the evidence from intake through decisions and delivery, then ask what survives for the next run. Choose the files, modes, scripts, and integrations once that flow is clear.

The career assistant illustrated the point. It matches job requirements to specific evidence, identifies gaps, produces tailored material, and tracks outcomes. Source-backed facts stay distinguishable from generated stories. That boundary keeps a polished draft from becoming the source for a claim in a later session.

A recurring form provides a second design exercise. Collect evidence throughout the year, keep its source and context, and turn it into achievements that can be retrieved by question. Judge an answer on support, relevance, coverage, specificity, and fit with the form. Keep the submitted answer and any feedback so the following cycle can build on them. This was a proposed workflow.

## What the architect should model

- **Data and provenance.** Identify records, their stable identities, how they relate, what can change, and which source has authority. A form workflow could link a source to a claim, a claim to an achievement, and an achievement to an answer. Decide what happens to downstream answers when a source is corrected or withdrawn.
- **Contracts and validation.** At each consequential handoff, identify the producer, consumer, required fields, permitted writes, and failure behavior. Runtime checks can reject malformed input or an invalid state transition. Factual support still needs an evidence check.
- **User context.** Goals, preferences, voice samples, and source-backed facts have different uses and update rules. Identify which pieces each decision needs. A simple profile may be sufficient for a small agent.
- **Growth and correction.** Keep knowledge accumulation, output feedback, rule changes, and model training distinct. A correction may update a fact or preference. An outcome may help calibrate a rubric. A recurring failure may justify a new check. Sparse feedback from an annual workflow makes representative evaluation cases and human review a useful starting point.
- **Recovery.** Describe how a fresh session resumes, which records are trustworthy after a partial failure, and when a retry is safe. Bring conflicting claims back to the user with the evidence needed to decide.

## Questions to revisit with Agent Doctor

- Can a representative case expose an agent whose repository passes structural checks while its deliverable fails? One example is a believable answer that cites a prior draft for a claim the original evidence does not support.
- Which findings can be reproduced by checking code or running a fixture, and which require judging the output against a rubric? Can the assessment distinguish a written rule from a guarantee observed on the actual execution path?
- Can the same cases compare two implementations of a workflow? Check whether a change improves the deliverable, handles a missing or disputed input, or reduces repeated lookups per accepted result.
- Does a diagnostic command change state as a side effect? Check this before using it on live records. A disposable fixture can cover write paths and interrupted runs.

Agent Architect defines the intended behavior and gives Agent Doctor a representative case, the expected result, and the evidence to inspect. Agent Doctor can independently assess what happened and return the smallest case that makes a finding reproducible.
