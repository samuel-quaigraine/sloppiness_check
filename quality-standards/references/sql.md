# SQL standards

## Structure and readability
- Every file has a header block: purpose, inputs, outputs, run order and the edge cases it handles.
- Each statement and CTE has a short comment saying why it exists. The SQL shows what it does.
- No dense inline subqueries. Lift them into a named CTE (`next_log_id`, `sex_std`).
- Never write the same expression twice. Compute it once in a CTE and reuse it.
- Shared rules (a code mapping, a date fix) are defined once, in one included file or view, and every user
  references it.
- Cast NULL literals in UNION branches (`NULL::text`) so column types are obvious.
- Keywords uppercase, identifiers snake_case, lines under about 100 characters.

## Correctness and data contracts
- Every metric states its definition in the header: what is counted (visits or rows, charged or collected)
  and the exact window.
- Every threshold or cutoff is justified with evidence in a comment or ADR.
- Hardcoded dates are named (`extract_end = DATE '2026-08-31'`), with a comment saying where they come from.
- Never transform silently into a possibly wrong value. Quarantine or flag malformed input.
- Before a join, check key types and NULL keys, and state whether it is one-to-one.
- Reconciliation (input = kept + excluded) runs inside the pipeline as a hard gate, not only in tests.
- Expected counts are ranges or invariants, not fixed literals.
- Deliberate data decisions (keeping duplicates, a cutoff, an exclusion) are recorded in an ADR or the
  findings, not only in a comment.

## Concurrency
- Generate IDs with an identity column or sequence, never `max(id) + 1`.
- If a job assumes a single writer, say so and enforce it with an advisory lock.
- Long transactions log each step, or use savepoints, so a failure shows where it stopped.

See `engineering.md` for idempotency, scalability and edge-case standards.
