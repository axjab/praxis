# Change: update, progress or remove existing {role items}

One job: apply a change the user asked for to existing {role items}. Destructive changes need approval first.

## Inputs
- Working (this run): the user's request.
- Working (this run): the current state of each affected item, read from {system of record} right before writing.
- Reference (every run): {API or data-model doc}.

Do NOT load: sample exports, session logs, or the profile unless the change depends on the user's goals.

## Process
1. Identify the items. If the request matches more than one item or none, show the candidates with their IDs, ask, and stop.
2. Classify the change:
   - **Destructive** (removes or replaces data, or reaches outside): {delete, archive, cancel, bulk operations, schedule rewrites, removing or replacing notes or links, sending, submitting, paying}.
   - **Non-destructive**: {field edits, status progress that can be undone, appending, adding links}.
3. Non-destructive: write it.
4. Destructive: show a preview listing each item's ID, name and its state before and after. Write only after an explicit yes to that preview. If the user changes anything, preview again.
5. Report what {system of record} returned. If a write's outcome is uncertain, re-read before retrying. Never retry blindly.

## Outputs
- The changed items in {system of record}.
- The reply: each item's ID and resulting state.

## Check
No destructive write happens without an explicit yes to the preview shown. Every result is confirmed from {system of record}'s response.
