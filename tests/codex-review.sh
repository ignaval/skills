#!/usr/bin/env bash
# Exercise the real timeout and cleanup paths without a Codex login.
set -euo pipefail
unset CDPATH MODE CODEX_TIMEOUT CODEX_EXTRA_ARGS CODEX_OUTPUT_SCHEMA CODEX_SERVICE_TIER
helper="$(cd "$(dirname "$0")/.." && pwd)/implementation-loop/codex-review.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export TMPDIR="$work/temp files" CODEX_ANSWER_FILE="$work/answer.json"
mkdir "$TMPDIR" "$work/repo one" "$work/repo two"
export PATH="$work:$PATH"
cd "$work"
cat > codex <<'STUB'
#!/usr/bin/env bash
set -eu
printf '%s\n' "$@" > args
cat > input
while [[ $1 != -o ]]; do shift; done
case "${MODE:-ok}" in
  empty) exit 0 ;;
  fail) echo partial > "$2"; exit 17 ;;
  hang) echo partial > "$2"; exec sleep 30 ;;
esac
echo '{"findings":[]}' > "$2"
STUB
chmod +x codex
printf 'A prompt with %%s and no final newline' > original
cp original prompt

run_case() {
  local expected=$1 status=0
  shift
  echo stale > "$CODEX_ANSWER_FILE"
  "$helper" prompt "$@" > log 2>&1 || status=$?
  if [[ $status != "$expected" ]]; then
    cat log >&2
    echo "Expected $expected, got $status" >&2
    exit 1
  fi
  cmp original prompt
  [[ -z "$(ls -A "$TMPDIR")" ]]
  if [[ $expected == 0 ]]; then
    grep -Fxq '{"findings":[]}' "$CODEX_ANSWER_FILE"
  else
    [[ ! -e "$CODEX_ANSWER_FILE" ]]
  fi
}

run_case 0 "$work/repo one"
grep -Fxq 'model_reasoning_effort=xhigh' args
grep -Fq '3600 seconds' input
CODEX_TIMEOUT=77 run_case 0 medium "$work/repo one" "$work/repo two"
grep -Fxq 'model_reasoning_effort=medium' args
grep -Fxq 'read-only' args
grep -Fxq -- '--add-dir' args
grep -Fxq "$work/repo two" args
grep -Fq '77 seconds' input
head -c "$(wc -c < original | tr -d ' ')" input | cmp original -
MODE=fail run_case 17
MODE=empty run_case 2
MODE=hang CODEX_TIMEOUT=1 run_case 124
CODEX_TIMEOUT=0 run_case 2
CODEX_EXTRA_ARGS=--yolo run_case 2
echo 'codex-review tests passed'
