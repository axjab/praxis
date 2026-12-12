# {Advise}: {the role's judgement question, e.g. "what to do next" / "which offers to pursue"}

One job: answer {the question} with a short, ranked list of existing {role items}, weighted by the user's goals. This mode changes nothing.

## Inputs
- Working (this run): the user's question and any limits they give (time, budget, energy).
- Working (this run): fresh data from {system of record}, read in this run ({which queries or scripts}).
- Reference (every run): `${ROLE}_DATA_DIR/profile.md` (goals, preferences, constraints).

Do NOT load: session logs, sample exports, or other modes' working files.

## Process
1. Set the scope from the question. If it's missing, use {sensible default}.
2. Read the data in this run. Never answer from an earlier listing.
3. Rank by {hard constraints first: deadlines, blockers, expiry}, then {the system's own ranking, if it has one}, adjusted for the profile's goals. Fit to any limit the user gave.
4. Mention problems you noticed (overdue items, likely duplicates, conflicts) in one line each. Don't act on them.

## Outputs
- The reply: {3–5} items, each with its ID, name and one reason.

## Check
Every listed item came from {system of record} in this run and is still open. Nothing was written.
