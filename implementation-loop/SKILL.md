---
name: implementation-loop
description: >-
  Plan and build a non-trivial change across one or more repositories, then
  run a bounded Codex review and fix loop. Use for /implementation-loop.
  Supports low, medium and high intensity (default high).
---

# Implementation loop

Read `~/.claude/skills/implementation-loop/rounds.md` for the shared rules
before starting. If it is missing, stop and report the incomplete installation.
Leave changes uncommitted unless asked.

## Scope and plan

Use the task from the arguments and conversation. Create a private scratch
directory with `SCRATCH="$(mktemp -d -t iloop-XXXXXX)"`. Record each repo's
absolute path, unique slug, starting HEAD (or unborn state) and required
checks. Before editing, save its baseline with
`~/.claude/skills/implementation-loop/collect-diff.sh <repo> > "$SCRATCH/baseline-<slug>.patch"`.
Check the status section because even a clean patch has headers. Preserve
pre-existing edits. Flag inseparable overlap in the prompt and report.
Stop on failed diff collection.

Read the relevant code and write `$SCRATCH/plan.md` for a reviewer outside
the conversation. Describe the goal, assumptions, completion criteria,
affected repos, approach, order dependencies and verification. Cover risks
such as backfills, reversibility, security and cross-repo consumers where
relevant. Put prior design decisions in `$SCRATCH/ledger.md`, initially
empty if there are none.

## Plan check

For money paths, schemas, migrations or external and cross-repo contracts,
run one medium-effort plan review unless the profile is low. Wrong contract
assumptions are expensive to undo after implementation. Use the plan
template below and the shared helper. Check the findings against the code,
revise the plan or record dismissal reasons in the ledger, then proceed.
Skip this pass for other work.

## Implementation and review

Implement the plan across the affected repos, directly or with optional
workers. Run the shared repository checks. Then run the shared ladder,
sweep and verification with the implementation review template below.

For every code review round, rebuild `$SCRATCH/diff-<slug>.patch` per repo.
If commits were made during the loop, first include the committed span from
the starting HEAD using
`git diff --no-color --no-ext-diff --no-textconv --ignore-submodules=none "$BASE"..HEAD --`
in that repo. Use `git hash-object -t tree /dev/null` for BASE if it started
unborn. Append the output of
`~/.claude/skills/implementation-loop/collect-diff.sh <repo>` even when the
committed span is empty. Check both exit statuses.

Report what changed per repo, the plan check outcome and the shared review
results. Include any overlap with pre-existing work.

### Plan-review template (`$SCRATCH/plan-review-prompt.md`)

```
You are a rigorous staff engineer reviewing an implementation PLAN (not code yet).

GOAL / TASK:
<one-paragraph statement of what is being built>

REPOS INVOLVED (read them from disk to sanity-check feasibility):
- /absolute/path/to/repo-a
- /absolute/path/to/repo-b

THE PLAN under review: <absolute $SCRATCH path>/plan.md

Find everything that would make this plan fail, ship incomplete, or cause a
correctness/security/data-integrity problem: wrong or missing files & APIs,
invalid assumptions about how the current code works, missing steps, bad
ordering or dependency mistakes, unhandled edge cases and failure modes,
migration/backfill gaps, cross-repo contract mismatches. Verify claims against
the actual code on disk. Report EVERY real problem you find, not only the most
important: each one left out comes back later as rework in the code.
Skip nitpicks.
The sandbox is read-only and nothing is built yet: do not run builds or test
suites; read the code.

Skip ledgered findings whose reasons still hold: <absolute $SCRATCH path>/ledger.md

OUTPUT: JSON matching the provided schema. If missing inputs, a tool failure
or the deadline prevent a complete review, include a blocker at location
"review-incomplete" explaining the gap and what would let you finish.
Only return empty findings for a complete review with no issues.
```

### Impl-review template (`$SCRATCH/impl-review-prompt.md`)

```
You are a rigorous staff engineer reviewing a code DIFF that implements a plan.

GOAL / TASK:
<one-paragraph statement of what was built>

THE PLAN it should satisfy: <absolute $SCRATCH path>/plan.md

REPOS INVOLVED (full source on disk, for context):
- /absolute/path/to/repo-a
- /absolute/path/to/repo-b

THE DIFF under review (full working-tree change per repo):
- <absolute $SCRATCH path>/diff-<slug-a>.patch
- <absolute $SCRATCH path>/diff-<slug-b>.patch

<if any baseline showed changes:>
OUT OF SCOPE — already modified before this task started (see
<absolute $SCRATCH path>/baseline-<slug>.patch); review only changes beyond them:
<one-line summary>

Review for: correctness bugs, deviations from the plan, missing pieces, broken
or missing error handling, security holes, data-integrity/migration problems,
edge cases, regressions, and anything that would fail the repo's own tests.
Point to exact file:line. Prefer real defects over style nits.
Report EVERY defect you find, not only the most important: each one left out
costs another full fix-and-review round.
Check results and baseline failures: <absolute $SCRATCH path>/checks.md
The sandbox is read-only. Read the code without running builds or test suites
that need writes. Distinguish regressions from documented baseline failures.

Skip ledgered findings whose reasons still hold: <absolute $SCRATCH path>/ledger.md

OUTPUT: JSON matching the provided schema. If missing inputs, a tool failure
or the deadline prevent a complete review, include a blocker at location
"review-incomplete" explaining the gap and what would let you finish.
Only return empty findings for a complete review with no issues.
```
