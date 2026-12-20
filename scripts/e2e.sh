#!/usr/bin/env sh
# End-to-end CLI + REST API smoke test for opforge.
# Starts a temporary backend on a random localhost port with an isolated data
# directory, runs the full CLI flow, and cleans up on exit.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"

DATA=$(mktemp -d "${TMPDIR:-/tmp}/opforge-e2e-XXXXXX")
PORT=$((20000 + ($$ % 20000)))
BASE="http://127.0.0.1:${PORT}"
BACKEND_PID=""
RUN_PID=""

cleanup() {
  if [ -n "$RUN_PID" ]; then
    kill "$RUN_PID" 2>/dev/null || true
    wait "$RUN_PID" 2>/dev/null || true
  fi
  if [ -n "$BACKEND_PID" ]; then
    kill "$BACKEND_PID" 2>/dev/null || true
    wait "$BACKEND_PID" 2>/dev/null || true
  fi
  rm -rf "$DATA"
}
trap cleanup EXIT INT TERM

echo "==> building backend and cli"
moon build backend --target native >/dev/null
moon build cmd/main --target native >/dev/null
API="$ROOT/_build/native/debug/build/backend/backend.exe"
CLI="$ROOT/_build/native/debug/build/cmd/main/main.exe"
if [ ! -x "$API" ] || [ ! -x "$CLI" ]; then
  echo "missing built binaries: $API or $CLI" >&2
  exit 1
fi

echo "==> starting backend on $BASE (data: $DATA)"
OPFORGE_ADDR="127.0.0.1:${PORT}" OPFORGE_DATA_DIR="$DATA" OPFORGE_NO_SEED=1 \
  "$API" >"$DATA/backend.log" 2>&1 &
BACKEND_PID=$!

i=0
while [ "$i" -lt 80 ]; do
  if "$CLI" --server "$BASE" operator list --json >"$DATA/health.out" 2>"$DATA/health.err"; then
    break
  fi
  i=$((i + 1))
  sleep 0.25
done
if [ "$i" -ge 80 ]; then
  echo "backend did not become ready" >&2
  cat "$DATA/backend.log" >&2 || true
  cat "$DATA/health.err" >&2 || true
  exit 1
fi

echo "==> version and help"
"$CLI" version | grep -q "^opforge "
"$CLI" --json version >"$DATA/version.json"
grep -q '"version"' "$DATA/version.json"
"$CLI" --help | grep -q "Usage"

echo "==> registering operators"
"$CLI" --server "$BASE" operator register --file examples/operators/text_length.json --json >/dev/null

case "$(uname -s 2>/dev/null || echo unknown)" in
  MINGW*|MSYS*|CYGWIN*)
    SLOW_PROGRAM="ping.exe"
    SLOW_ARGS='"-n", "30", "127.0.0.1"'
    ;;
  *)
    SLOW_PROGRAM="/bin/sleep"
    SLOW_ARGS='"10"'
    ;;
esac

cat >"$DATA/slow-operator.json" <<EOF
{
  "schema_version": "1.0",
  "id": "e2e.slow",
  "name": "E2E Slow",
  "version": "1.0.0",
  "category": "test",
  "modalities": ["text"],
  "description": "Slow process operator for cancel test",
  "tags": ["e2e"],
  "runtime_kind": "Process",
  "params": [],
  "capabilities": {"cpu": true, "gpu": false},
  "status": "Active",
  "created_at": "1700000000000",
  "updated_at": "1700000001000",
  "process_command": {"program": "$SLOW_PROGRAM", "args": [$SLOW_ARGS]}
}
EOF
cat >"$DATA/slow-pipeline.json" <<EOF
{
  "schema_version": "1.0",
  "id": "pipeline-e2e-slow",
  "name": "E2E Slow",
  "description": "",
  "steps": [
    {
      "id": "slow",
      "operator_ref": {"id": "e2e.slow", "version": "1.0.0"},
      "params": {},
      "inputs": [],
      "outputs": [{"name": "out.txt"}]
    }
  ],
  "edges": []
}
EOF
"$CLI" --server "$BASE" operator register --file "$DATA/slow-operator.json" --json >/dev/null

echo "==> validating and saving pipelines"
"$CLI" --server "$BASE" pipeline validate --file examples/pipelines/count_text.json --json >"$DATA/validate.json"
grep -q '"valid":true' "$DATA/validate.json"
"$CLI" --server "$BASE" pipeline save --file examples/pipelines/count_text.json --json >/dev/null
# Saving the same id again exercises the 409 -> PUT fallback.
"$CLI" --server "$BASE" pipeline save --file examples/pipelines/count_text.json --json >/dev/null
"$CLI" --server "$BASE" pipeline list --json >"$DATA/pipelines.json"
grep -q "pipeline-count-text" "$DATA/pipelines.json"
"$CLI" --server "$BASE" pipeline get pipeline-count-text >/dev/null
"$CLI" --server "$BASE" pipeline save --file "$DATA/slow-pipeline.json" --json >/dev/null

echo "==> running pipeline and reading logs"
mkdir -p "$DATA/inputs"
printf 'hello world' >"$DATA/inputs/raw_text"
"$CLI" --server "$BASE" run start --pipeline-id pipeline-count-text --run-id run-e2e --json >"$DATA/run.json"
grep -q '"id":"run-e2e"' "$DATA/run.json"
"$CLI" --server "$BASE" run get run-e2e | grep -q "status=succeeded"
"$CLI" --server "$BASE" run list --json >"$DATA/runs.json"
grep -q '"id":"run-e2e"' "$DATA/runs.json"
"$CLI" --server "$BASE" run logs run-e2e --offset 0 >"$DATA/logs.txt"
grep -q "counted" "$DATA/logs.txt"
"$CLI" --server "$BASE" run logs run-e2e --offset 0 --step count --json >"$DATA/step.json"
grep -q "counted" "$DATA/step.json"

echo "==> cancelling a running pipeline"
"$CLI" --server "$BASE" run start --pipeline-id pipeline-e2e-slow --run-id run-e2e-cancel --json >"$DATA/cancel-run.json" 2>"$DATA/cancel-run.err" &
RUN_PID=$!
i=0
while [ "$i" -lt 100 ]; do
  if "$CLI" --server "$BASE" run get run-e2e-cancel 2>/dev/null | grep -q "status=running"; then
    break
  fi
  i=$((i + 1))
  sleep 0.1
done
if [ "$i" -ge 100 ]; then
  echo "slow run did not reach running state" >&2
  cat "$DATA/cancel-run.err" >&2 || true
  exit 1
fi
"$CLI" --server "$BASE" run cancel run-e2e-cancel --json >"$DATA/cancel.json"
wait "$RUN_PID" || true
RUN_PID=""
"$CLI" --server "$BASE" run get run-e2e-cancel | grep -q "status=cancelled"
"$CLI" --server "$BASE" run logs run-e2e-cancel --step slow | grep -q "cancelled"

echo "==> error exits and json errors"
set +e
"$CLI" --server "$BASE" --json operator get missing-op >"$DATA/notfound.json" 2>"$DATA/notfound.err"
CODE=$?
set -e
[ "$CODE" -eq 1 ] || { echo "expected exit 1 for 404, got $CODE" >&2; exit 1; }
grep -q "NOT_FOUND" "$DATA/notfound.json"

set +e
"$CLI" --server "$BASE" --json run start >"$DATA/argerr.json" 2>"$DATA/argerr.err"
CODE=$?
set -e
[ "$CODE" -eq 2 ] || { echo "expected exit 2 for argument error, got $CODE" >&2; exit 1; }
grep -q "ARGUMENT_ERROR" "$DATA/argerr.json"

set +e
"$CLI" --server "http://127.0.0.1:1" --json operator list >"$DATA/conn.json" 2>"$DATA/conn.err"
CODE=$?
set -e
[ "$CODE" -eq 3 ] || { echo "expected exit 3 for connection failure, got $CODE" >&2; exit 1; }
grep -q "CONNECTION_ERROR" "$DATA/conn.json"

echo "==> deleting saved pipeline"
"$CLI" --server "$BASE" pipeline delete pipeline-e2e-slow --json >/dev/null
set +e
"$CLI" --server "$BASE" --json pipeline get pipeline-e2e-slow >"$DATA/deleted.json" 2>"$DATA/deleted.err"
CODE=$?
set -e
[ "$CODE" -eq 1 ] || { echo "expected exit 1 for deleted pipeline, got $CODE" >&2; exit 1; }
grep -q "NOT_FOUND" "$DATA/deleted.json"

echo "e2e completed successfully"
