# Add bill

One job: turn a request into one approved bill in Ledger.

## Inputs
- Working (this run): the request.
- Reference (every run): Ledger API docs.

## Process
1. Clarify payee, amount, due day.
2. Run `bin/add-bill preview`, show it, get a yes.
3. Run `bin/add-bill create --token <token>`.

## Outputs
- The new bill's ID.

## Check
The user approved the preview.
