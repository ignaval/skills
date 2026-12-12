---
name: review-loop
description: >-
  Review and fix changes already made in the current conversation across
  one or more repositories, including session commits. Use for /review-loop.
  Supports low, medium and high intensity (default high).
---

# Review loop

Read `~/.claude/skills/implementation-loop/rounds.md` for the shared rules
before starting. If it is missing, stop and report the incomplete installation.

## Scope

Create a private scratch directory with `SCRATCH="$(mktemp -d -t rloop-XXXXXX)"`.
Use the conversation and Git history to identify each repo changed in this
session. Assign each an absolute path and a unique slug. Preserve earlier
dirty state. If edits overlap in the same hunk, review the combined hunk
and flag the limitation in the prompt and report.
If there are no session changes, report that and stop.

Record each repo's BASE, the HEAD before the first session commit, or
current HEAD if there were no session commits. For a first-ever commit
use the empty tree from `git hash-object -t tree /dev/null`. Skip the
committed span while HEAD remains unborn.

Summarize the intended behavior in one goal paragraph. Start
`$SCRATCH/ledger.md` with any deliberate design decisions. Run the shared
repository checks and fix regressions from this work.

## Review and fixes

Run the shared ladder, sweep and verification with the template below.
Match the session's commit policy throughout. If the user authorized
committing as you go, commit each round's fixes in the same style.
Otherwise leave fixes uncommitted.

For each round rebuild `$SCRATCH/diff-<slug>.patch` per repo. Include
`git diff --no-color --no-ext-diff --no-textconv --ignore-submodules=none "$BASE"..HEAD --`
from that repo when HEAD exists, then append
`~/.claude/skills/implementation-loop/collect-diff.sh <repo>` for staged,
unstaged and untracked changes. Check each exit status. A failed collection
leaves an incomplete patch, so stop and report it. Include committed fixes
in every later round.

Report what was reviewed per repo, any scope limitations and the shared
review results.

## Review prompt template (`$SCRATCH/review-prompt.md`)

```
You are a rigorous staff engineer reviewing a code DIFF.

GOAL / CONTEXT — what these changes are for:
<the session goal paragraph>

THE DIFF under review (review only this session's changes):
- <absolute $SCRATCH path>/diff-<slug-a>.patch
- <absolute $SCRATCH path>/diff-<slug-b>.patch
Full source for context is on disk:
- /absolute/path/to/repo-a
- /absolute/path/to/repo-b

<if the patch includes unrelated changes:>
OUT OF SCOPE — exclude the following unrelated changes from review:
<one-line summary>

Review for: correctness bugs, missing pieces, broken error handling, security
holes, data-integrity problems, race conditions, edge cases, regressions, and
anything that would fail the repo's own tests. Point to exact file:line.
Prefer real defects over style nits.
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
