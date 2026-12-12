# skills

Two [Claude Code](https://claude.com/claude-code) skills that pair Claude (as
orchestrator, implementer, and judge) with OpenAI's `codex` CLI (as an
adversarial reviewer), plus the helper scripts they share.

| Skill | What it does |
|---|---|
| [`implementation-loop`](implementation-loop/SKILL.md) | Plans and builds a change across one or more repositories, checks high-risk contracts when applicable, then reviews the diff with Codex and fixes confirmed issues. |
| [`review-loop`](review-loop/SKILL.md) | Just the review machinery: takes the changes already made in the current session and hardens them through the same convergence-managed codex ladder, fixing valid findings and ledgering dismissals. |

Both skills came out of long real-world campaigns. The design lessons baked in:

- **Convergence management.** An unmanaged per-finding review loop once ran 76
  rounds. Per-finding rounds surface new bug *classes* early, then degrade into
  one-more-site repeats. So the ladder stops as soon as two consecutive rounds
  teach no new class, a sweep checks analogous sites, and capped
  verification rounds check the fixes.
- **A dismissed/residual ledger.** An adversarial reviewer can re-derive
  residual race windows forever; feeding every dismissal (with a written
  reason) back into every prompt is what makes "clean" reachable at all.
- **Two effort tiers.** Medium-effort rounds until clean, then xhigh-effort —
  the cheap tier clears the cheap findings before the expensive rounds start.
- **The orchestrator is the arbiter.** Codex findings and audit-subagent
  reports are advice; nothing is fixed or dismissed without the orchestrating
  model verifying it against the actual code.
- **The orchestrator reads answers, not transcripts.** A codex round's session
  stream is easily 2 MB (every shell call echoed) while its verdict is 3 KB.
  The helper has codex write the final answer to its own file, constrained
  to a JSON schema (`{"findings": [...]}`). The orchestrator checks for
  incomplete reviews before evaluating the findings.

## Prerequisites

- **Claude Code** (the skills are markdown instructions for it).
- **Codex CLI**, installed and logged in: `npm install -g @openai/codex`,
  then `codex login`. Check with
  `codex exec --skip-git-repo-check -s read-only "say ok"`.
- **GNU coreutils `timeout`** — present on Linux; on macOS
  `brew install coreutils` (the script finds `gtimeout` on its own).

No Docker, no image builds, no daemons.

## Install

```bash
git clone https://github.com/ignaval/skills.git
cd skills
mkdir -p ~/.claude/skills && cp -r implementation-loop review-loop ~/.claude/skills/
mkdir -p ~/.claude/agents && cp agents/loop-worker.md ~/.claude/agents/
```

Install **both** skill directories: `review-loop` reuses `implementation-loop`'s
[shared review procedure](implementation-loop/rounds.md), scripts and schema.
Update both directories together. Both skills can work directly or delegate
independent tasks to `loop-worker` (Opus 5.5 at high effort). Without that
agent they can use `general-purpose` on `opus`. If you install elsewhere,
update the paths under `~/.claude/skills/implementation-loop/`.

Sanity-check the helper once (the answer lands next to the prompt):

```bash
echo "Read README.md in the current directory. Report zero findings." > /tmp/hello.md
~/.claude/skills/implementation-loop/codex-review.sh /tmp/hello.md low "$PWD" > /tmp/hello.log 2>&1
cat /tmp/hello.md.answer.json     # -> {"findings":[]}
```

## How to use

Open a Claude Code session in the repo you are working on and type one of
the slash commands. Arguments are free-form prose — the model reads them, so
plain English works alongside the named knobs.

**Build something new** with planning, implementation and bounded review.

```text
/implementation-loop add rate limiting to the webhook endpoints, config-driven
/implementation-loop medium add a CSV export to the reports page
/implementation-loop the API lives in ../api and the client in ../webapp; add a "pause savings" flow end to end
```

**Harden work you already did** in the current session (uncommitted or
committed during the conversation):

```text
/review-loop
/review-loop low
```

**Knobs** (all optional):

| Knob | Where | Effect |
|---|---|---|
| `low` / `medium` / `high` | first word of the arguments | Intensity profile, default `high` — see below |
| `SUBAGENT_MODEL=<alias>` | in the arguments | Model override for implementation / fix / audit subagents: an `Agent` tool alias (`opus`, `sonnet`, `haiku`, `fable`), not a full model ID (default: the `loop-worker` agent, Opus 5.5 at high effort) |
| `CODEX_MODEL=<id>` | shell env before starting Claude Code | Reviewer model (default `gpt-6.2-sol`) |
| `CODEX_TIMEOUT=<seconds>` | shell env | Per-call limit enforced by the helper and shown to Codex at launch (default 3600) |
| `CODEX_SERVICE_TIER=<tier>` | shell env | Codex service tier: `fast`, `flex` or `default` (unset: your codex config) |
| `CODEX_EXTRA_ARGS="..."` | shell env | Extra `codex exec` flags, allowlisted: `--ephemeral`, `--ignore-user-config`, `--strict-config`, `--json`, `--color=<always\|never\|auto>` |

**What happens.** Both skills work autonomously within your permissions
and keep required approvals. Each Codex round
reads your repos from disk under codex's read-only sandbox and returns a JSON
findings list; the orchestrating model verifies every finding against the
code before fixing it or writing a dismissal reason into a ledger that is fed
back into the next round. The run ends with one report: what changed per
repo, rounds per tier, every finding fixed, every finding dismissed with its
reason, and test/lint results. Changes are left **uncommitted** unless you
asked for commits. Per-round transcripts, answers, diffs, prompts and the ledger
land in a scratch directory (`iloop-*` / `rloop-*` under your system temp
dir — `/tmp` on Linux, `$TMPDIR` on macOS) the report points at.

### Intensity profiles

| Profile | Review ladder | Discipline sweep | Verification rounds | When |
|---|---|---|---|---|
| `high` (default) | medium-effort rounds until clean, then xhigh-effort | yes* | up to 5 at xhigh | money paths, migrations, cross-repo contracts |
| `medium` | medium-effort rounds only | yes* | up to 2 at xhigh | ordinary features |
| `low` | one medium-effort round + fixes | no | 1 at medium | small changes, quick sanity pass |

\* Skipped only when the whole review ladder produced zero valid findings
(nothing to generalize).

Profiles change review depth. Model overrides are independent.
`implementation-loop low` skips the plan check. A final empty round can
count as verification when the effort matches, the inputs are unchanged
and no sweep ran. A round containing only duplicates still needs verification.

Both skills report unrelated failures reproduced on the baseline separately
from passing checks. Blocked required checks and unexplained failures
prevent a clean result. In the skill prompts, a reviewer that cannot finish
reports a blocker at location `review-incomplete`. The orchestrator treats
this as a failed attempt and retries once, just as for a timeout.
You can specify an overall time or round budget in your request. Claude
tracks it across the loop, counting retries against your budget. Failed
attempts do not advance the review ladder. The helper enforces the per-call
limit only.

### Using the helpers directly

You do not need Claude Code to use the reviewer:

```bash
REPO="$HOME/code/api"          # the repo to review (absolute path)

# 1. Build a review diff (staged + unstaged changes + new files)
~/.claude/skills/implementation-loop/collect-diff.sh "$REPO" > /tmp/diff-api.patch

# 2. Write a prompt that points at it by absolute path
cat > /tmp/review.md <<PROMPT
You are a rigorous staff engineer reviewing a code DIFF: /tmp/diff-api.patch
Full source: $REPO
Review for correctness bugs, security holes, data-integrity problems, races.
OUTPUT: JSON matching the provided schema; an EMPTY findings list only if you found nothing.
PROMPT

# 3. One read-only review pass; the verdict lands in the answer file
if CODEX_ANSWER_FILE=/tmp/review-1.answer.json \
   ~/.claude/skills/implementation-loop/codex-review.sh /tmp/review.md medium "$REPO" > /tmp/review-1.log 2>&1
then cat /tmp/review-1.answer.json      # only a zero exit leaves an answer file behind
else echo "review failed, see /tmp/review-1.log"
fi
```

- **`codex-review.sh <prompt-file> [effort] [repo ...]`** — one review pass
  under `codex exec -s read-only`. The first repo is codex's working
  directory (`-C`), the rest are granted with `--add-dir`. The session
  stream goes to stderr and the final message to stdout (log both, keep
  them for humans, never parse them); the **final
  answer** goes to `$CODEX_ANSWER_FILE` (default `<prompt-file>.answer.json`)
  as JSON constrained by `implementation-loop/findings.schema.json`
  (`{"findings":[{severity, location, problem, fix}]}`) through codex's
  `--output-schema`. **Check the exit code first:** non-zero (auth, network,
  timeout = 124, bad arguments) means the call failed and the answer
  file is removed — never read an answer without a zero exit. `CODEX_OUTPUT_SCHEMA`
  swaps the schema or, as `none`, gives free text — for direct use only; the
  skills pin the bundled schema. The sandbox mode is hardcoded to read-only,
  and `CODEX_EXTRA_ARGS` is an allowlist (the flags in the knobs table); every
  other flag is refused, since codex has many that weaken the sandbox or
  change the answer file, schema or directories in scope. INT and TERM stop
  codex before the script exits, so an interrupted round leaves no answer
  file and nothing running.
- **`collect-diff.sh <repo-path>`** — comprehensive, binary-safe, read-only
  review diff for one repo (staged changes vs HEAD, or vs the empty tree
  before the first commit; unstaged changes vs the index; new untracked
  files; never colored), with a
  loud warning when it is too large for one round.

## Security note

Read-only protects your files from writes; the reviewer can still **read**
broadly on your machine while reviewing. Only review repos whose content you
trust not to prompt-inject the reviewer. `CODEX_EXTRA_ARGS="--ephemeral"`
keeps session history out of `~/.codex` on codex versions that support it.

On hardened kernels that restrict unprivileged user namespaces (e.g. Ubuntu
24.04 with `kernel.apparmor_restrict_unprivileged_userns=1`), codex's
*bundled* bubblewrap fails with errors like `bwrap: loopback: Failed
RTM_NEWADDR` — install the system package (`sudo apt install bubblewrap`),
which ships the AppArmor profile that unblocks it.

## License

[MIT](LICENSE)
