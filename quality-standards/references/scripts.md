# Script, test, dependency and governance standards

## Shell
- Start with `set -euo pipefail`. Capture an expected failure with `cmd || rc=$?`, never `cmd; rc=$?`.
- Quote every expansion. Pass SQL to psql through a file or stdin, never by building `-c "$sql"` strings.
- Judge success by exit status and output files, never by matching log wording.
- Fail loudly. No silent fallback to synthetic or default data when a real input is missing.
- One source of truth for run order: a single orchestrator. Other files call it; none copy it.
- No copy-pasted repetition. Repeated runs go through a loop or a harness.
- Every artefact has one canonical location, documented once. Nothing probes several paths "just in case".

## Python
- Use `logging`, configured once, never `print` in modules.
- Catch specific exceptions. Never a bare `except:` or a swallowed `except Exception: pass`.
- Tests assert specific exceptions (`pytest.raises(ValueError)`), never a bare `Exception`.

## Tests and verification
- No magic numbers in assertions. Derive the expected value from its source (CSV line count minus header,
  the reconciliation table), or assert an invariant (A = B + C, a rate within a stated band).
- Timings are reported with method, hardware and row counts. They are never machine-dependent pass/fail
  checks; compare relative scaling instead.
- Every benchmark number cites the command and output file that produced it.

## Reproducibility
- Pin Docker images to the full version that `SELECT version()` reports, never a floating major tag.
- Pin every package exactly (`==`), or state that the script uses the standard library only.
- State the exact interpreter and tool versions used, measured on the machine, never guessed.

## Secrets and personal data
- No passwords in example commands or connection strings. Read them from `.env` or the environment.
- One canonical name for the env template (`.env.example`), identical everywhere it's mentioned.
- Committed logs, exports and outputs hold IDs and aggregates, never names, dates of birth or contact details.

See `engineering.md` for logging, readability, idempotency, scalability, edge cases and modularisation.
