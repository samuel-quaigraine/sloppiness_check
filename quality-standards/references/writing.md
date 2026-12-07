# Writing standards: docs, READMEs, ADRs, memos, commit messages

Documentation is written for the client and the team who will run and maintain the work.

## Sentences and layout
- One idea per sentence. Never chain several decisions with semicolons: use a bullet list, one decision per
  bullet.
- No nested parentheticals. A citation or aside gets its own clause or sentence.
- Markdown tables use compact pipe rows (`| a | b |`), with no padding to line up raw text.
- Alternative commands are labelled as alternatives (**Windows PowerShell:** / **macOS/Linux:**) so nobody
  runs all of them.
- Directory trees show one item per line, with `├──` for every item except the last and `└──` for the last.
- Binary deliverables (.pptx, .docx, .pdf, images) come with a text version in the repo, such as an outline or
  markdown, so their content can be read and diffed.

## Numbers and claims
- Prose matches code exactly. A comment, docstring or README that states a number or threshold uses the same
  value as the code.
- Recompute every ratio, percentage, difference and word count. State multipliers precisely ("about 3.9×",
  not "quadruple").
- A number stated in several files is identical everywhere: README, memos, ADRs and commit messages.
- Every claim points to its evidence: the check, script or output file that shows it.
- Every headline figure shows how it was computed and why that statistic was chosen (mean or median).
- Every business claim links to the measurement behind it.

## Status and completeness
- No unverifiable guarantees ("100% passing", "complete"). Link the evidence or drop the claim.
- Status lines state the real status.
- No placeholders: `<repository-url>`, TODO, "to come", or headings with nothing under them.
- No truncated files: every table has its rows, every section is finished, every referenced file exists.
- Date windows are exact: start and end dates, inclusive or exclusive.
- Docs describe the work for its users. They never map content to assessment criteria or weights.

## Governance in prose
- Compliance statements cite the concrete requirement, never a personal hedge ("as I understand…").
- No absolute claims without a mechanism. "Secrets are never committed" needs a pre-commit secret scan;
  otherwise write ".env is gitignored".
- Any audit or quality log states its retention period and who can read it.
