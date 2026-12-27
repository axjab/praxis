# {Agent name} system specification

## Purpose

{Who uses this system, which recurring outcome it produces, and when. State the constraints on the result, including any action that requires the user's decision.}

## One complete run

{Walk through a representative request from input to final artifact or action. Include what the system saves for the next cycle and what happens when a required input is missing. Replace this note and any sections that do not apply.}

| Stage | Inputs and authority | Processing and decisions | Output and consumer | Failure or stop condition |
|---|---|---|---|---|
| {Stage} | {Shape, source, and prerequisites} | {Script, service, or judgement method} | {Shape, any state change, and next stage} | {Flag, recover, ask, or stop} |

## Domain model and user context

| Record | Identity and relationships | Authority and provenance | Lifecycle and storage |
|---|---|---|---|
| {Record type} | {Stable ID, links, and required fields} | {Canonical source or derived view and supporting evidence} | {States, allowed transitions, owners, retention} |

{Describe which parts of the user profile influence each decision. Distinguish verified facts, preferences, writing examples, and derived content if they follow different rules. Define what changes when evidence is corrected, expired, or disputed. Link to schemas where code validates an interface.}

## Recovery and improvement

{Describe how a fresh session picks up the work, what survives an interruption, and what can safely be retried. Name the checks that detect a bad record or output and what the workflow does with the result. Say which feedback becomes a user fact, a preference, a change proposal, or evidence for later evaluation.}

## Acceptance and Agent Doctor handoff

| Criterion | Representative case and expected result | How to check |
|---|---|---|
| {A measurable or reviewable behavior} | {Input or fixture, observable pass condition, and material failures} | {Evidence, script, or anchored review rubric} |

{Include a normal run and a failure case for the most consequential workflow. For judged outputs, define concrete examples of strong and weak results. Give the reviewer the commands or artifact locations, using safe fixtures and redacted traces. Record the spec or version evaluated and distinguish observed results from checks still pending.}
