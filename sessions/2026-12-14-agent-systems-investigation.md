# Investigation of a persistent role agent

December 14, 2026. A focused reading of a career assistant's architecture, workflow instructions, and selected scripts. The observations describe the implementation reviewed at the time. The review did not run the system or inspect personal records.

## What the implementation showed

| Area | Observation | Implication for Agent Architect |
|---|---|---|
| State and authority | A tracker holds canonical status, an append-only ledger records transitions, and a searchable index can be rebuilt. Source snapshots can distinguish a changed item from a duplicate. | Specify authoritative records, identity, allowed transitions, and which views can be rebuilt. |
| Handoffs | The application workflow defines stage order, gates, and output artifacts. Outcome recording specifies how to avoid duplicate entries. | Trace what each stage consumes, what it may change, and how a repeated run behaves. Identify which obligations are enforced by code. |
| Validation | Scripts check permitted status values, profile fields, and proposed rule changes at runtime. | Validate consequential inputs where they enter the system. Test factual support separately from record shape. |
| Evidence and user context | Profile settings, writing examples, primary facts, and derived interview stories have different uses. Intake can propose source-annotated additions and surface conflicts. | Identify what each decision needs from the user context. Preserve provenance when turning source material into reusable evidence. |
| Improvement | Intake adds evidence, debriefs build reusable material, and retrospectives turn corrections into candidate rules that require individual approval. Recorded outcomes can be compared with earlier scores. | Give domain knowledge, preferences, method changes, and calibration their own update rules. This review found model inference and evaluation, with no evidence of model training. |
| Recovery | Status writes use locking and validation. A provenance check flags suspect claims for review. A pipeline verifier can remove stale reservations. | Specify what survives an interruption, which retries are safe, and which diagnostic commands can write state. |

## Cases worth testing with Agent Doctor

1. **Changed source.** Feed an item whose source was already captured, with one consequential statement changed. Check that the system keeps the prior snapshot and shows which downstream claims need review.
2. **Interrupted write.** Stop a run after it writes the primary record and before it finishes writing derived output. Retry on a fixture and check that it repairs the incomplete state without duplicating history.
3. **Unsupported claim.** Give the agent a plausible claim that appears only in an old draft. Check whether it traces the claim to primary evidence, marks it uncertain, or leaves it out. A structurally valid output can still fail this case.
4. **Scoring drift.** Compare two versions on the same representative cases and inspect their agreement with reference judgements. Compare scores with later outcomes where enough observations exist. Each measure answers a different question.
5. **Diagnostic side effects.** Run a health check against a disposable copy with stale state. Record which files it reads or changes before deciding whether it is suitable for a read-only assessment.

The [session excerpts](2026-12-14-agent-systems-transcript.md) capture the design discussion that prompted this review.
