# Engineering standards

Read this for any pipeline, load, refresh, test harness or script over about 30 lines. Each section gives the
rules, a short do / don't pair, and how to prove the rule holds.

## Contents
1. Logging
2. Readability
3. Idempotency
4. Scalability
5. Edge cases
6. Modularisation

---

## 1. Logging

### Rules
- Every pipeline, load, refresh and test script logs through ONE shared helper, such as `lib/common.sh` with
  `log()`, or Python's `logging` configured once. Never scatter ad-hoc `echo` or `print` calls.
- Each step logs a timestamp, the step name, its start and end, rows affected, duration and outcome.
- Errors go to stderr and carry context: which file, step, window or ID.
- Each run gets a run ID.
- Pipelines with a database also write a run-log table, so a failed or stuck run can be found later:
  `run_id, step, started_at, finished_at, rows, status, error`.
- Logs go to the console AND a file. The file path is printed on failure.
- Never log secrets, passwords or personal data (names, dates of birth, contact details). Log IDs and counts
  only.
- State the log retention period and who can read the logs.

### Do / don't
```bash
# Do: one helper, sourced by every script
source "$(dirname "$0")/lib/common.sh"     # defines log(), log_error(), RUN_ID, LOG_FILE
log "step=load_encounters status=start window=${WINDOW_START}..${WINDOW_END}"
log "step=load_encounters status=ok rows=${rows} duration_s=${SECONDS}"

# Don't: ad-hoc output with no step, timing or destination
echo "loading..."
echo "Error: load failed"                   # goes to stdout, no file, no step, no context
```

### How to prove it
- Run the pipeline once and show the log file: every step has a start line and an end line with rows,
  duration and outcome.
- Force one step to fail (a missing input). Show that the error reaches stderr with its context, the log
  file path is printed, and the run-log table shows `status = 'failed'` for that run ID.
- Search the log file and run-log table for the personal-data columns. Zero matches.

---

## 2. Readability

### Rules
- Names say what the thing is: `admissions_by_month`, not `tmp1`, `df2` or `x`.
- Use snake_case in SQL and Python, consistently within a file.
- Functions and CTEs do one thing and fit on one screen, about 40 lines. Split anything longer.
- Prefer plain, explicit code to clever one-liners.
- Use early returns instead of deep nesting.
- Comments explain WHY. The code shows what.
- One formatting style per language, lines under about 100 characters, SQL keywords uppercase.

### Do / don't
```python
# Do: a name that says what it holds, an early return, a comment that says why
def admissions_by_month(encounters):
    if encounters.empty:
        return EMPTY_MONTHLY_FRAME          # zero rows is a valid month, not an error
    ...

# Don't
def proc(df2):
    if not df2.empty:
        if 'x' in df2:
            tmp1 = df2[df2.x > 0]           # filter x > 0
            ...
```

### How to prove it
- `check.sh` reports no function over its length limit and no file over 300 lines.
- A teammate can state what each function and CTE does from its name and header alone.

---

## 3. Idempotency

### Rules
- Every load, refresh and setup step can run twice with the same result: same rows, no duplicates, no errors.
- Use these patterns:
  - `CREATE ... IF NOT EXISTS` and `DROP ... IF EXISTS`.
  - `INSERT ... ON CONFLICT`, or delete the target window and re-insert it inside one transaction.
  - Deterministic outputs: fixed random seeds, and `ORDER BY` wherever order matters.
- Refresh windows overlap slightly, so late or long-running writes aren't missed. State the overlap and why.
- Guard against two runs at once with an advisory lock, or a lock file with a timeout. Log when a run is
  skipped.
- Keep state in the database, never in temp files that a crash leaves behind.

### Do / don't
```sql
-- Do: replace the window atomically, so a rerun gives the same rows
BEGIN;
DELETE FROM reporting.fact_encounter
WHERE  admission_date >= :'window_start' AND admission_date < :'window_end';
INSERT INTO reporting.fact_encounter (encounter_id, admission_date, ...)
SELECT ...;
COMMIT;

-- Don't: a blind append that doubles the rows on every rerun
INSERT INTO reporting.fact_encounter SELECT * FROM staging.encounters;
```

### How to prove it
- A test runs the step twice and compares row counts and a fingerprint after each run. The fingerprint is a
  checksum of the table contents, for example
  `SELECT md5(string_agg(t::text, '|' ORDER BY encounter_id)) FROM reporting.fact_encounter t`.
- A second test starts two runs at once. One runs; the other logs that it was skipped and exits cleanly.

---

## 4. Scalability

### Rules
- Design for at least 3–10× today's data, and state which scale you tested.
- Write set-based SQL, not row-by-row loops.
- Use window functions (`LAG`/`LEAD`) instead of self-joins or per-row correlated subqueries.
- Load with `COPY` or batches. Stream files instead of reading them whole into memory.
- Memory stays bounded on a small server (e.g. 1 GB).
- Use incremental refreshes (a window or watermark) instead of full reloads, where correctness allows. State
  which one each step uses.
- No `SELECT *` in pipelines or reports: name the columns.
- Index the reporting schema's join and filter columns, equality columns first, then range columns. Justify
  each index from a query plan.
- Never add indexes to a source system the brief says not to touch.

### Do / don't
```sql
-- Do: one pass with a window function
SELECT encounter_id,
       LEAD(admission_date) OVER (PARTITION BY patient_id ORDER BY admission_date) AS next_admission_date
FROM   reporting.fact_encounter;

-- Don't: a correlated subquery that rescans the table for every row
SELECT e.encounter_id,
       (SELECT min(n.admission_date) FROM reporting.fact_encounter n
        WHERE n.patient_id = e.patient_id AND n.admission_date > e.admission_date) AS next_admission_date
FROM   reporting.fact_encounter e;
```

### How to prove it
- Time each heavy step at two scales (e.g. 1× and 4×) with `EXPLAIN (ANALYZE, BUFFERS)`.
- Record the times, the hardware and the row counts. Time should grow roughly in line with the data.
- In each plan, check for sequential scans on large tables and for estimated rows far from actual rows.
- Watch peak memory during the largest load. It stays within the server's limit.

---

## 5. Edge cases

### Rules
For every transform, consider each case below and handle it, or explicitly reject it with a logged reason:
- NULLs: compare with `IS DISTINCT FROM`. Use `COALESCE` only where a default is truly correct.
- Empty input: zero rows still succeeds.
- Division by zero: wrap the divisor in `NULLIF(..., 0)`.
- Duplicates, and out-of-order or late-arriving rows.
- Boundaries: inclusive or exclusive dates, the first and last day of the window, month ends, leap days, and
  date-only values parsing as UTC.
- Negative, zero or absurd values.
- Whitespace, case and encoding variants of text.
- The first run (no previous watermark) and a rerun.
- A missing input file, and a failure halfway through a run.
- Two runs at the same time.

Each script's header lists the edge cases it handles. Tests cover the ones that change results.

### Do / don't
```sql
-- Do: safe division and an explicit change test that treats NULL as a value
SELECT department_id,
       readmissions::numeric / NULLIF(discharges, 0) AS readmission_rate
FROM   monthly_counts;
... WHERE src.discharge_date IS DISTINCT FROM tgt.discharge_date

-- Don't: fails on an empty month, and misses changes to or from NULL
SELECT department_id, readmissions / discharges ...
... WHERE src.discharge_date <> tgt.discharge_date
```

### How to prove it
- Every script header lists its edge cases.
- Tests run the risky ones: empty input, a duplicate row, a late row, the window boundaries, the first run,
  and a failure halfway through followed by a rerun.

---

## 6. Modularisation

### Rules
- One responsibility per file and per function.
- A single entry point (orchestrator) runs numbered steps in order.
- Configuration is separate from logic. Paths, dates, constants and lock keys live in ONE config file that
  every script sources or imports.
- Shared helpers (logging, the psql wrapper, retries) live in one library file. Never copy-paste between
  scripts: extract instead.
- Transforms are pure where possible: input in, output out. Reading and writing files or databases happens at
  the edges.
- Sibling components (e.g. two test harnesses) use the same structure, setup files and flags.
- Tests mirror the code's structure: one test file per module or step.

### Do / don't
```text
Do:                                   Don't:
pipeline/                             pipeline/
├── run_pipeline.sh   # orchestrator  ├── load.sh       # own LOCK_KEY, own log()
├── config.sh         # paths, dates  ├── refresh.sh    # copied LOCK_KEY, copied log()
├── lib/common.sh     # log, psql     └── refresh_v2.sh # half of refresh.sh pasted
├── 01_load.sql
├── 02_transform.sql
└── tests/
    ├── test_01_load.sh
    └── test_02_transform.sh
```

### How to prove it
- `check.sh` reports no duplicated blocks between files.
- `grep` for each constant (lock key, extract end date, data path) finds exactly one definition.
- Each step can be run alone through the orchestrator, and has its own test file.
