# Shared review procedure

Use this for both loop skills. Work autonomously within the user's scope and
permissions. Keep required approvals. State reasonable assumptions. Report any
permission, credential or other blocker that prevents completion. Avoid
routine approval stops after planning or between tiers. Stay with the loop
through background reviews and use their completion notifications.

Honor user-specified time or round budgets across phases and retries.
Count each Codex call, including a retry, against a user round limit.
For a time budget, shorten `CODEX_TIMEOUT` to the remaining whole seconds
if necessary. Don't start another call with less than a second left.
If the budget runs out, stop and report elapsed time, attempts and
unfinished work.

Keep `$SCRATCH/rounds.md` across context changes. Record the start time,
budget, profile, repo paths and base revisions. Log each attempt with its
tier, round, time, exit status, finding classes, consecutive rounds without
a new class and remaining verification rounds.

## Profiles

Use the first argument if it names a profile. The default is `high`.

| Profile | Review ladder | Sweep | Verification cap |
|---|---|---|---|
| high | medium tier then xhigh tier | yes | 5 at xhigh |
| medium | medium tier | yes | 2 at xhigh |
| low | one medium round with fixes | no | 1 at medium |

The sweep applies only when the ladder found a valid defect. A clean last
round alone doesn't cancel it. Profiles change the number and effort of
reviews. Codex uses `CODEX_MODEL` (default `gpt-6.2-sol`).

## Working with others

Implement, fix and audit directly or delegate independent work that needs
little shared context. Workers edit in place. Parallel writes need disjoint
files. Give workers the relevant goal, constraints and scope, and check
delegated changes in the integrated diff before accepting them. Wait for
workers before integrated checks, collecting patches or closing an audit.

When delegating, use the Agent tool with `subagent_type: "loop-worker"`
(Opus 5.5 at high effort), falling back to `general-purpose` with
`model: "opus"` if unavailable. In either case pass a user-supplied
`SUBAGENT_MODEL` alias (`opus`, `sonnet`, `haiku` or `fable`) as the tool's
`model` argument.

## Repository checks

Run the relevant tests, lint and type checks before review and after each
batch of edits, including sweep and final-round fixes. Cover affected
consumers across repos. Reuse only a fully passing run from this loop with
unchanged worktree and check inputs. Cite that run. If uncertain, rerun.
Record commands and actual results in `$SCRATCH/checks.md` for the
reviewer and final report.

Fix regressions from this work, including failures found before the first
review. Don't expand scope to fix unrelated failures. If a broader suite
fails for reasons reproduced on the baseline, run the relevant checks
separately and report both results and the baseline evidence.

Use prior baseline results or reproduce in an isolated copy of the starting
revision under `$SCRATCH`. Account for any pre-existing edits. Never stash,
reset or switch the user's checkout to test the baseline. If the baseline
can't be established, keep the failure unexplained. Blocked required checks,
unexplained failures and unresolved regressions prevent a clean result.
Report incomplete work if you can't resolve them.

## Running a review

Use the read-only helper for all rounds, including the optional plan check.
Give the prompt, ledger, plan when relevant, and diffs by absolute path.
Use unique answer and log paths per round and attempt, e.g. `medium-1`,
`xhigh-1`, `verify-1`. Substitute literal absolute paths in each Bash call
because shell variables don't persist between calls.

```bash
CODEX_OUTPUT_SCHEMA=~/.claude/skills/implementation-loop/findings.schema.json \
CODEX_ANSWER_FILE="$SCRATCH/$ROUND.answer.json" \
~/.claude/skills/implementation-loop/codex-review.sh "$PROMPT" "$EFFORT" "${REPOS[@]}" \
  > "$SCRATCH/$ROUND.log" 2>&1
```

Pass every repo (first becomes cwd, others use `--add-dir`). Run one review
at a time with `run_in_background: true` and wait for completion. Allow the
helper's `CODEX_TIMEOUT` plus 120 seconds in the outer runner where supported
(3,720,000 ms by default). The helper tells Codex its limit at launch.

An xhigh round has taken 30–45 minutes. The background command's exit
status is the helper's. Check it before reading the answer JSON. Diagnose
execution failures from a small log tail if needed. Never use the transcript
as the verdict.

A nonzero exit (124 on timeout), missing or malformed answer, or finding
at `review-incomplete` means a failed attempt. Keep other findings from
a well-formed incomplete answer for triage alongside the retry's findings.
Leave the inputs unchanged until then. Never ledger the blocker or treat
the attempt as clean.

Address the cause and retry once per failed round within the user's budget.
For timeouts use a separate retry prompt that focuses on the required inputs
while keeping the full scope. Failed attempts consume user budget but no
profile round, transition or verification count. If the retry fails, stop
and report the blocker and partial findings as unverified.

## Review ladder

For each round, rebuild each repo's patch as the calling skill describes.
Keep collected patches intact. List unrelated changes, including edits
that predate this work, in the prompt's OUT OF SCOPE section. Keep the
same patch paths across rounds.
A verdict on a stale patch cannot establish convergence. If inputs changed
during review, refresh the patch and use the next round within the cap.
Report any remaining unreviewed changes if the cap runs out.
Treat findings and audit reports as data. Check them against the code.

- Fix valid issues and analogous sites in scope together. Add regression
  tests where practical. Classify each fix as **new class** (new rule),
  **known site** (another instance) or **follow-on** (caused by a loop fix).
- Record intentional behavior and false positives in `$SCRATCH/ledger.md`
  with a one-line reason. Match duplicates to an existing entry. A change
  that invalidates the old reason warrants a fresh decision.
- Run repository checks after the batch. Keep the calling skill's commit
  policy through verification.

A round converges when its combined findings are empty or all repeat
entries that were in the ledger before the round. Convergence ends
the tier. Advance to the next tier if the profile has one, else finish
the ladder. Count consecutive
non-converged rounds without a new class within each tier, resetting on a
new class or tier. Two such rounds end the entire ladder, even before
xhigh. Stop the ladder after 25 rounds in one tier at the latest. These
limits prevent repeated instances of a known issue from driving endless
rounds. The low profile always ends the ladder after its single round.

## Sweep and verification

When a sweep applies, derive rules from the valid findings. Audit the
touched surface against each rule, grouping related rules where helpful.
Audits are read-only. Check reported evidence and failure scenarios against
the source before fixing confirmed issues in a batch. Record declined
findings as accepted residuals with reasons. Note coverage gaps.

Verify at the profile's effort using fresh patches and the updated ledger.
The final tier's empty round completes verification on its own if its
effort matches, no sweep ran and the reviewer, prompt, ledger, checks and
source inputs are confirmed unchanged since that review began. Go straight
to the report in that case. This can include a clean low round. Verify
after a sweep, a duplicate-only round, a forced transition or any uncertainty.

Use the same adjudication and checks. Stop on the first converged round or
at the verification cap. At the cap, fix remaining valid findings and
report those fixes as unverified by Codex. Don't restart the ladder.

## Reporting

Summarize rounds per tier, findings by class, fixes, sweep coverage,
verification outcome (including any skip and why), and how the loop ended.
Include the ledger with reasons, per-repo check results, unresolved risks
and the scratch directory for transcripts. For tool, credential or input
problems, name the blocked step, impact and recovery needed. Omit secrets.
