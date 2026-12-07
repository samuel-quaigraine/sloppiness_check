---
name: quality-standards
description: Professional engineering standards for data engineering work, covering SQL, shell and Python pipelines, tests, and the docs that explain them. Use whenever writing or changing code, SQL, scripts, tests, READMEs, ADRs or memos, and before suggesting a commit. Covers readability, structure, correctness, reliability, data contracts, reproducibility, governance, documentation, logging, idempotency, scalability, edge cases and modularisation, and ships a static check script.
---

# Quality standards

Apply these standards every time you write or change a file. They describe well-engineered data work:
code a teammate can read, rerun, scale and trust, and docs where every claim traces back to evidence.

## Always-on habits

**Writing**
- One idea per sentence. Decisions go in bullet lists, one per bullet. No nested parentheticals.
- A number that appears in several places is identical everywhere and points to the file or check that
  produced it.
- No placeholders, unfinished sections, or absolute claims ("100%", "complete", "never") without evidence.
- Every metric states what is counted and its exact window, with inclusive or exclusive dates.

**SQL**
- Name sub-steps as CTEs. Compute each expression once and reuse it.
- Cast NULL literals in UNION branches. Generate IDs with identity columns, never `max(id) + 1`.

**Scripts and tests**
- Shell scripts start with `set -euo pipefail`. Capture expected failures with `cmd || rc=$?`.
- Judge success by exit status and output files, never by log wording. Fail loudly: no silent fallbacks.
- Tests assert invariants or values derived from the source, not pasted literals. Catch specific exceptions.
- Report timings with method and hardware. Never use a wall-clock time as a pass/fail threshold.

**Reproducibility and governance**
- Pin images and packages to exact versions. State the tool versions you actually measured.
- No secrets in commands, code or docs: read them from the environment.
- Outputs, logs and exports hold IDs and aggregates only, never personal data.
- Hardcoded dates and thresholds are named, and their source is stated.

**Engineering qualities**
- Logging: every step logs start, end, rows, duration and outcome through one shared helper, to console and file.
- Readability: names say what things are, functions do one thing in about 40 lines, and comments explain why.
- Idempotency: every load, refresh and setup step can run twice with the same result, and a test proves it.
- Scalability: set-based SQL, bounded memory and incremental refreshes, tested at two scales with the plan checked.
- Edge cases: NULLs, empty input, duplicates, boundaries, first run, rerun and concurrent runs are handled, or
  rejected with a logged reason.
- Modularisation: one responsibility per file, one orchestrator, config in one place, shared helpers in one library.

## Which reference to read
- Docs, READMEs, ADRs, memos and commit messages → `references/writing.md`
- Any `.sql` file → `references/sql.md`
- Shell or Python scripts, tests, Docker and dependency files, anything touching secrets or personal data
  → `references/scripts.md`
- Any pipeline, load, refresh, test harness or script over about 30 lines → also read
  `references/engineering.md`

## Static check
Run `bash ~/.claude/skills/quality-standards/scripts/check.sh <changed paths>` (default: the current folder).
- `ERROR` lines make it exit 1. Fix them.
- `WARN` lines are heuristics and don't change the exit code. Fix each one, or state why it's correct.
- `check.sh --list` prints every check with its severity.

The script finds patterns. It does not replace the self-check below.

## Final self-check
Before saying a task is done or suggesting a commit:
- [ ] `check.sh` reports no errors on the changed files, and each warning is fixed or explained.
- [ ] Every number in prose is recomputed and identical across files. Each claim links to its evidence.
- [ ] No placeholders, truncated tables, or status lines that overstate.
- [ ] No secrets or personal data in code, outputs, logs or docs.
- [ ] Versions, dates and thresholds are named and sourced.
- [ ] Logging: each step logs start, end, rows, duration and outcome to console and file, through the shared
  helper.
- [ ] Idempotency: rerun proven by a test.
- [ ] Scalability: tested at two scales, plan checked.
- [ ] Edge cases: listed in the header, with risky ones tested.
- [ ] Modularisation: config in one place, no duplicated helpers.
