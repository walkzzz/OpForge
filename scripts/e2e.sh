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
BACKEND2_PID=""
RUN_PID=""
MCP_PID=""

cleanup() {
  exec 3>&- 2>/dev/null || true
  if [ -n "$MCP_PID" ]; then
    kill "$MCP_PID" 2>/dev/null || true
    wait "$MCP_PID" 2>/dev/null || true
  fi
  if [ -n "$RUN_PID" ]; then
    kill "$RUN_PID" 2>/dev/null || true
    wait "$RUN_PID" 2>/dev/null || true
  fi
  if [ -n "$BACKEND2_PID" ]; then
    kill "$BACKEND2_PID" 2>/dev/null || true
    wait "$BACKEND2_PID" 2>/dev/null || true
  fi
  if [ -n "$BACKEND_PID" ]; then
    kill "$BACKEND_PID" 2>/dev/null || true
    wait "$BACKEND_PID" 2>/dev/null || true
  fi
  rm -rf "$DATA"
}
trap cleanup EXIT INT TERM

echo "==> building backend, cli and mcp"
moon build backend --target native >/dev/null
moon build cmd/main --target native >/dev/null
moon build mcp --target native >/dev/null
API="$ROOT/_build/native/debug/build/backend/backend.exe"
CLI="$ROOT/_build/native/debug/build/cmd/main/main.exe"
MCP="$ROOT/_build/native/debug/build/mcp/mcp.exe"
if [ ! -x "$API" ] || [ ! -x "$CLI" ] || [ ! -x "$MCP" ]; then
  echo "missing built binaries: $API, $CLI or $MCP" >&2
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

echo "==> knowledge REST/CLI and pipeline suggestion (0.6.2)"
cat >"$DATA/kb-rest.json" <<'EOF'
{
  "id": "kb-rest",
  "title": "REST Character Length",
  "source": "docs/text.md",
  "tags": ["text", "rest"],
  "content": "Use character length to count characters in text.\n\nREST knowledge endpoints mirror MCP knowledge tools."
}
EOF
"$CLI" --server "$BASE" knowledge ingest --file "$DATA/kb-rest.json" --json >"$DATA/kb-rest-ingest.json"
grep -q '"id":"kb-rest"' "$DATA/kb-rest-ingest.json"
"$CLI" --server "$BASE" knowledge list --json >"$DATA/kb-rest-list.json"
grep -q '"id":"kb-rest"' "$DATA/kb-rest-list.json"
"$CLI" --server "$BASE" knowledge list >"$DATA/kb-rest-list.txt"
grep -Fq "kb-rest REST Character Length" "$DATA/kb-rest-list.txt"
"$CLI" --server "$BASE" knowledge get kb-rest --json >"$DATA/kb-rest-get.json"
grep -q 'REST knowledge endpoints mirror MCP knowledge tools' "$DATA/kb-rest-get.json"
"$CLI" --server "$BASE" knowledge get kb-rest >"$DATA/kb-rest-get.txt"
grep -Fq "knowledge kb-rest: REST Character Length" "$DATA/kb-rest-get.txt"
"$CLI" --server "$BASE" knowledge search "character length" --limit 2 --json >"$DATA/kb-rest-search.json"
grep -q '"document_id":"kb-rest"' "$DATA/kb-rest-search.json"
"$CLI" --server "$BASE" knowledge search "character length" --limit 2 >"$DATA/kb-rest-search.txt"
grep -Fq "kb-rest#" "$DATA/kb-rest-search.txt"

echo "==> grounded knowledge answers and hybrid retrieval (0.6.3)"
"$CLI" --server "$BASE" knowledge answer "character length" --limit 2 --json >"$DATA/kb-answer.json"
python - "$DATA/kb-answer.json" <<'PY'
import json, sys
payload = json.load(open(sys.argv[1], encoding="utf-8"))
assert payload["ok"], payload
data = payload["data"]
assert data["question"] == "character length", data
assert data["answer"], data
assert "[1]" in data["answer"], data
assert data["provider"], data
assert data["citations"], data
assert data["citations"][0]["document_id"] in ("kb-rest", "kb-e2e"), data["citations"]
assert data["warnings"], data
print("local grounded answer ok:", data["provider"], len(data["citations"]))
PY
"$CLI" --server "$BASE" knowledge answer "character length" --limit 2 >"$DATA/kb-answer.txt"
grep -Fq "answer: " "$DATA/kb-answer.txt"
grep -Fq "citations: " "$DATA/kb-answer.txt"
"$CLI" --server "$BASE" knowledge hybrid-search "character length" --limit 2 --alpha 0.3 --json >"$DATA/kb-hybrid.json"
python - "$DATA/kb-hybrid.json" <<'PY'
import json, sys
payload = json.load(open(sys.argv[1], encoding="utf-8"))
assert payload["ok"], payload
data = payload["data"]
assert data["query"] == "character length", data
assert data["total_documents"] >= 1, data
assert data["hits"], data
assert data["hits"][0]["document_id"] in ("kb-rest", "kb-e2e"), data["hits"]
print("hybrid search ok:", len(data["hits"]))
PY
"$CLI" --server "$BASE" knowledge hybrid-search "character length" --limit 2 --alpha 0.3 >"$DATA/kb-hybrid.txt"
grep -Fq "hits: " "$DATA/kb-hybrid.txt"
if "$CLI" --server "$BASE" knowledge hybrid-search "character length" --alpha 2.0 >"$DATA/kb-hybrid-bad.txt" 2>&1; then
  echo "expected invalid alpha to fail" >&2
  exit 1
fi
grep -Fq "VALIDATION_ERROR" "$DATA/kb-hybrid-bad.txt"

"$CLI" --server "$BASE" pipeline suggest --target "character length" --pipeline-id suggested-e2e --max-operators 2 --max-evidence 3 --json >"$DATA/suggest.json"
python - "$DATA/suggest.json" "$DATA/suggested-pipeline.json" <<'PY'
import json, sys
payload = json.load(open(sys.argv[1], encoding="utf-8"))
assert payload["ok"], payload
data = payload["data"]
assert data["target"] == "character length", data
assert data["selected_operators"] == ["text.length"], data["selected_operators"]
assert data["operator_evidence"], data
assert any(e["document_id"] == "kb-rest" for e in data["knowledge_evidence"]), data["knowledge_evidence"]
pipeline = data["pipeline"]
assert pipeline["id"] == "suggested-e2e", pipeline
assert len(pipeline["steps"]) == 1, pipeline
step = pipeline["steps"][0]
assert step["operator_ref"]["id"] == "text.length", step
assert step["params"]["text"] == ["StringValue", "character length"], step
json.dump(pipeline, open(sys.argv[2], "w", encoding="utf-8"), ensure_ascii=False)
print("suggestion ok:", data["selected_operators"], pipeline["id"])
PY
"$CLI" --server "$BASE" pipeline suggest --target "character length" --pipeline-id suggested-e2e --max-operators 2 --max-evidence 3 >"$DATA/suggest-human.txt"
grep -Fq "target: character length" "$DATA/suggest-human.txt"
grep -Fq "selected: text.length" "$DATA/suggest-human.txt"
"$CLI" --server "$BASE" pipeline validate --file "$DATA/suggested-pipeline.json" --json >"$DATA/suggest-validate.json"
grep -q '"valid":true' "$DATA/suggest-validate.json"
"$CLI" --server "$BASE" pipeline save --file "$DATA/suggested-pipeline.json" --json >/dev/null
"$CLI" --server "$BASE" run start --pipeline-id suggested-e2e --run-id run-suggest-e2e --json >"$DATA/suggest-run.json"
grep -q '"id":"run-suggest-e2e"' "$DATA/suggest-run.json"
"$CLI" --server "$BASE" run get run-suggest-e2e | grep -q "status=succeeded"

echo "==> knowledge pagination and deletion lifecycle (0.7.0)"
cat >"$DATA/kb-life-1.json" <<'EOF'
{
  "id": "kb-life-1",
  "title": "Lifecycle One",
  "source": "docs/lifecycle.md",
  "tags": ["lifecycle"],
  "content": "lifecycle alpha queue"
}
EOF
cat >"$DATA/kb-life-2.json" <<'EOF'
{
  "id": "kb-life-2",
  "title": "Lifecycle Two",
  "source": "docs/lifecycle.md",
  "tags": ["lifecycle"],
  "content": "deleted lifecycle beacon"
}
EOF
"$CLI" --server "$BASE" knowledge ingest --file "$DATA/kb-life-1.json" --json >/dev/null
"$CLI" --server "$BASE" knowledge ingest --file "$DATA/kb-life-2.json" --json >/dev/null
"$CLI" --server "$BASE" knowledge list --page 1 --page-size 1 --tag lifecycle --json >"$DATA/kb-life-page1.json"
python - "$DATA/kb-life-page1.json" <<'PY'
import json, sys
payload = json.load(open(sys.argv[1], encoding="utf-8"))
assert payload["ok"], payload
data = payload["data"]
assert data["total"] == 2, data
assert data["page"] == 1 and data["page_size"] == 1 and data["has_more"] is True, data
assert [d["id"] for d in data["documents"]] == ["kb-life-1"], data["documents"]
print("knowledge page one ok:", data["total"])
PY
"$CLI" --server "$BASE" knowledge list --page 2 --page-size 1 --tag lifecycle --json >"$DATA/kb-life-page2.json"
python - "$DATA/kb-life-page2.json" <<'PY'
import json, sys
payload = json.load(open(sys.argv[1], encoding="utf-8"))
assert payload["ok"], payload
data = payload["data"]
assert data["total"] == 2, data
assert data["page"] == 2 and data["has_more"] is False, data
assert [d["id"] for d in data["documents"]] == ["kb-life-2"], data["documents"]
print("knowledge page two ok:", data["total"])
PY
"$CLI" --server "$BASE" knowledge list --page 2 --page-size 1 --tag lifecycle >"$DATA/kb-life-page2.txt"
grep -Fq "total: 2 page: 2 page_size: 1 has_more: false" "$DATA/kb-life-page2.txt"
if "$CLI" --server "$BASE" knowledge list --page 0 >"$DATA/kb-life-bad-page.txt" 2>&1; then
  echo "expected invalid knowledge page to fail" >&2
  exit 1
fi
grep -Fq "knowledge list page must be 1..100000" "$DATA/kb-life-bad-page.txt"
"$CLI" --server "$BASE" knowledge delete kb-life-2 --json >"$DATA/kb-life-delete.json"
grep -q '"id":"kb-life-2"' "$DATA/kb-life-delete.json"
if "$CLI" --server "$BASE" knowledge get kb-life-2 --json >"$DATA/kb-life-get-deleted.txt" 2>&1; then
  echo "expected deleted knowledge get to fail" >&2
  exit 1
fi
grep -Fq "NOT_FOUND" "$DATA/kb-life-get-deleted.txt"
if "$CLI" --server "$BASE" knowledge delete kb-life-2 --json >"$DATA/kb-life-delete-again.txt" 2>&1; then
  echo "expected repeated knowledge delete to fail" >&2
  exit 1
fi
grep -Fq "NOT_FOUND" "$DATA/kb-life-delete-again.txt"
"$CLI" --server "$BASE" knowledge search "deleted lifecycle beacon" --limit 5 --json >"$DATA/kb-life-search-after.json"
python - "$DATA/kb-life-search-after.json" <<'PY'
import json, sys
payload = json.load(open(sys.argv[1], encoding="utf-8"))
assert payload["ok"], payload
data = payload["data"]
assert all(hit["document_id"] != "kb-life-2" for hit in data["hits"]), data["hits"]
print("deleted knowledge search cleanup ok:", len(data["hits"]))
PY
"$CLI" --server "$BASE" knowledge list --page 1 --page-size 10 --tag lifecycle --json >"$DATA/kb-life-after.json"
python - "$DATA/kb-life-after.json" <<'PY'
import json, sys
payload = json.load(open(sys.argv[1], encoding="utf-8"))
assert payload["ok"], payload
data = payload["data"]
assert data["total"] == 1, data
assert [d["id"] for d in data["documents"]] == ["kb-life-1"], data["documents"]
print("knowledge delete list cleanup ok:", data["total"])
PY

echo "==> knowledge batch delete and stats (0.7.1)"
cat >"$DATA/kb-batch-1.json" <<'EOF'
{
  "id": "kb-batch-1",
  "title": "Batch One",
  "source": "docs/batch.md",
  "tags": ["s28tag", "s28extra"],
  "content": "batch alpha marker"
}
EOF
cat >"$DATA/kb-batch-2.json" <<'EOF'
{
  "id": "kb-batch-2",
  "title": "Batch Two",
  "source": "docs/batch.md",
  "tags": ["s28only"],
  "content": "batch beta marker"
}
EOF
cat >"$DATA/kb-batch-3.json" <<'EOF'
{
  "id": "kb-batch-3",
  "title": "Batch Three",
  "source": "docs/batch.md",
  "tags": ["s28tag"],
  "content": "batch gamma marker"
}
EOF
"$CLI" --server "$BASE" knowledge ingest --file "$DATA/kb-batch-1.json" --json >/dev/null
"$CLI" --server "$BASE" knowledge ingest --file "$DATA/kb-batch-2.json" --json >/dev/null
"$CLI" --server "$BASE" knowledge ingest --file "$DATA/kb-batch-3.json" --json >/dev/null
"$CLI" --server "$BASE" knowledge stats --json >"$DATA/kb-stats-before.json"
"$CLI" --server "$BASE" knowledge list --json >"$DATA/kb-stats-list.json"
python - "$DATA/kb-stats-before.json" "$DATA/kb-stats-list.json" <<'PY'
import json, sys
payload = json.load(open(sys.argv[1], encoding="utf-8"))
assert payload["ok"], payload
data = payload["data"]
documents = json.load(open(sys.argv[2], encoding="utf-8"))["data"]
assert data["document_count"] == len(documents), (data, documents)
assert data["chunk_count"] >= 3, data
tags = {entry["tag"]: entry["document_count"] for entry in data["tags"]}
assert tags.get("s28tag") == 2, tags
assert tags.get("s28only") == 1, tags
assert tags.get("s28extra") == 1, tags
assert data["tag_count"] == len(data["tags"]), data
assert [entry["tag"] for entry in data["tags"]] == sorted(tags), data["tags"]
print("knowledge stats ok:", data["document_count"], data["chunk_count"], data["tag_count"])
PY
"$CLI" --server "$BASE" knowledge stats >"$DATA/kb-stats-before.txt"
grep -Fq "s28tag: 2" "$DATA/kb-stats-before.txt"
if "$CLI" --server "$BASE" knowledge batch-delete --ids "kb-batch-1,kb-batch-1" --json >"$DATA/kb-batch-duplicate.txt" 2>&1; then
  echo "expected duplicate knowledge batch delete to fail" >&2
  exit 1
fi
grep -Fq "knowledge batch delete ids must be unique" "$DATA/kb-batch-duplicate.txt"
"$CLI" --server "$BASE" knowledge batch-delete --ids "kb-batch-2,kb-batch-missing,kb-batch-1" --json >"$DATA/kb-batch-delete.json"
python - "$DATA/kb-batch-delete.json" <<'PY'
import json, sys
payload = json.load(open(sys.argv[1], encoding="utf-8"))
assert payload["ok"], payload
data = payload["data"]
assert data["deleted_count"] == 2, data
assert data["missing_count"] == 1, data
assert [doc["id"] for doc in data["deleted_documents"]] == ["kb-batch-2", "kb-batch-1"], data
assert data["missing_ids"] == ["kb-batch-missing"], data
print("knowledge batch delete ok:", data["deleted_count"], data["missing_count"])
PY
"$CLI" --server "$BASE" knowledge batch-delete --ids "kb-batch-1,kb-batch-missing" >"$DATA/kb-batch-missing.txt"
grep -Fq "deleted: 0 missing: 2" "$DATA/kb-batch-missing.txt"
grep -Fq "missing: kb-batch-1" "$DATA/kb-batch-missing.txt"
grep -Fq "missing: kb-batch-missing" "$DATA/kb-batch-missing.txt"
if "$CLI" --server "$BASE" knowledge get kb-batch-1 --json >"$DATA/kb-batch-get-deleted.txt" 2>&1; then
  echo "expected batch-deleted knowledge get to fail" >&2
  exit 1
fi
grep -Fq "NOT_FOUND" "$DATA/kb-batch-get-deleted.txt"
"$CLI" --server "$BASE" knowledge stats --json >"$DATA/kb-stats-after.json"
python - "$DATA/kb-stats-after.json" <<'PY'
import json, sys
payload = json.load(open(sys.argv[1], encoding="utf-8"))
assert payload["ok"], payload
data = payload["data"]
tags = {entry["tag"]: entry["document_count"] for entry in data["tags"]}
assert "s28only" not in tags and "s28extra" not in tags, tags
assert tags.get("s28tag") == 1, tags
print("knowledge stats after batch delete ok:", data["document_count"])
PY
"$CLI" --server "$BASE" knowledge batch-delete --ids "kb-batch-3" --json >/dev/null


echo "==> knowledge export and import (0.7.2)"
cat >"$DATA/kb-s29-1.json" <<'EOF'
{
  "id": "kb-s29-1",
  "title": "Export One",
  "source": "docs/export.md",
  "tags": ["s29tag", "s29shared"],
  "content": "export alpha marker"
}
EOF
cat >"$DATA/kb-s29-2.json" <<'EOF'
{
  "id": "kb-s29-2",
  "title": "Export Two",
  "source": "docs/export.md",
  "tags": ["s29other"],
  "content": "export beta marker"
}
EOF
cat >"$DATA/kb-s29-3.json" <<'EOF'
{
  "id": "kb-s29-3",
  "title": "Export Three",
  "source": "docs/export.md",
  "tags": ["s29tag"],
  "content": "export gamma marker"
}
EOF
"$CLI" --server "$BASE" knowledge ingest --file "$DATA/kb-s29-1.json" --json >/dev/null
"$CLI" --server "$BASE" knowledge ingest --file "$DATA/kb-s29-2.json" --json >/dev/null
"$CLI" --server "$BASE" knowledge ingest --file "$DATA/kb-s29-3.json" --json >/dev/null
"$CLI" --server "$BASE" knowledge export --json >"$DATA/kb-s29-export-all-api.json"
"$CLI" --server "$BASE" knowledge export --tag " s29tag " --json >"$DATA/kb-s29-export-tag-api.json"
"$CLI" --server "$BASE" knowledge export >"$DATA/kb-s29-export-all.txt"
grep -Fq "knowledge export: documents=" "$DATA/kb-s29-export-all.txt"
grep -Fq "bundle_version=1.0" "$DATA/kb-s29-export-all.txt"
grep -Fq "document: kb-s29-1 Export One" "$DATA/kb-s29-export-all.txt"
python - "$BASE" "$DATA/kb-s29-export-all-api.json" "$DATA/kb-s29-export-tag-api.json" <<'PY'
import json, sys, urllib.error, urllib.request

base = sys.argv[1]
api = json.load(open(sys.argv[2], encoding="utf-8"))
assert api["ok"], api
bundle = api["data"]
assert bundle["bundle_version"] == "1.0", bundle
assert bundle["document_count"] == len(bundle["documents"]), bundle
ids = [doc["id"] for doc in bundle["documents"]]
assert ids == sorted(ids), ids
assert {"kb-s29-1", "kb-s29-2", "kb-s29-3"}.issubset(set(ids)), ids
tagged_api = json.load(open(sys.argv[3], encoding="utf-8"))
assert tagged_api["ok"], tagged_api
tagged = tagged_api["data"]
assert tagged["bundle_version"] == "1.0", tagged
assert [doc["id"] for doc in tagged["documents"]] == ["kb-s29-1", "kb-s29-3"], tagged
assert tagged["document_count"] == 2, tagged
with open(sys.argv[2].replace("-export-all-api.json", "-bundle.json"), "w", encoding="utf-8") as handle:
    json.dump(bundle, handle)

def call(path, method="GET", data=None, content_type="application/json", expected=200):
    headers = {}
    if data is not None:
        headers["Content-Type"] = content_type
    req = urllib.request.Request(base + path, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            assert resp.status == expected, (path, resp.status)
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as err:
        body = err.read().decode("utf-8")
        assert err.code == expected, (path, err.code, body)
        return json.loads(body)

bad_tag = call("/api/v1/knowledge/export?tag=", expected=400)
assert bad_tag["error"]["code"] == "VALIDATION_ERROR", bad_tag
bad_json = call("/api/v1/knowledge/import", "POST", b"{", expected=400)
assert bad_json["error"]["code"] == "INVALID_JSON", bad_json
wrong_method = call("/api/v1/knowledge/export", "POST", b"{}", expected=405)
assert wrong_method["error"]["code"] == "METHOD_NOT_ALLOWED", wrong_method
print("knowledge export REST/CLI ok:", len(ids), len(tagged["documents"]))
PY
if "$CLI" --server "$BASE" knowledge export --tag "   " --json >"$DATA/kb-s29-bad-tag.txt" 2>&1; then
  echo "expected blank knowledge export tag to fail" >&2
  exit 1
fi
grep -Fq "knowledge tag filter must be 1..64 non-empty characters" "$DATA/kb-s29-bad-tag.txt"
"$CLI" --server "$BASE" knowledge delete kb-s29-1 --json >/dev/null
cat >"$DATA/kb-s29-2-updated.json" <<'EOF'
{
  "id": "kb-s29-2",
  "title": "Export Two Updated",
  "source": "docs/export.md",
  "tags": ["s29other"],
  "content": "export beta updated marker"
}
EOF
"$CLI" --server "$BASE" knowledge ingest --file "$DATA/kb-s29-2-updated.json" --json >/dev/null
if ! "$CLI" --server "$BASE" knowledge import --file "$DATA/kb-s29-bundle.json" --json >"$DATA/kb-s29-import-skip.json" 2>"$DATA/kb-s29-import-skip.err"; then
  cat "$DATA/kb-s29-import-skip.err" >&2 || true
  cat "$DATA/kb-s29-import-skip.json" >&2 || true
  exit 1
fi
python - "$DATA/kb-s29-import-skip.json" <<'PY'
import json, sys
payload = json.load(open(sys.argv[1], encoding="utf-8"))
assert payload["ok"], payload
data = payload["data"]
assert data["imported_count"] == 1, data
assert data["skipped_count"] == 4, data
assert [doc["id"] for doc in data["imported_documents"]] == ["kb-s29-1"], data
assert data["skipped_existing_ids"] == ["kb-life-1", "kb-rest", "kb-s29-2", "kb-s29-3"], data
PY
"$CLI" --server "$BASE" knowledge get kb-s29-2 --json >"$DATA/kb-s29-2-after-skip.json"
"$CLI" --server "$BASE" knowledge import --file "$DATA/kb-s29-bundle.json" --overwrite --json >"$DATA/kb-s29-import-overwrite.json"
python - "$DATA/kb-s29-2-after-skip.json" "$DATA/kb-s29-import-overwrite.json" <<'PY'
import json, sys
after_skip = json.load(open(sys.argv[1], encoding="utf-8"))
assert after_skip["ok"], after_skip
assert after_skip["data"]["title"] == "Export Two Updated", after_skip["data"]
assert "export beta updated marker" in after_skip["data"]["content"], after_skip["data"]
payload = json.load(open(sys.argv[2], encoding="utf-8"))
assert payload["ok"], payload
data = payload["data"]
assert data["imported_count"] == 5, data
assert data["skipped_count"] == 0, data
assert [doc["id"] for doc in data["imported_documents"]] == ["kb-life-1", "kb-rest", "kb-s29-1", "kb-s29-2", "kb-s29-3"], data
assert data["skipped_existing_ids"] == [], data
restored = [doc for doc in data["imported_documents"] if doc["id"] == "kb-s29-2"][0]
assert restored["title"] == "Export Two", restored
assert "export beta updated marker" not in restored["content"], restored
print("knowledge import skip and overwrite ok:", data["imported_count"])
PY
"$CLI" --server "$BASE" knowledge import --file "$DATA/kb-s29-bundle.json" >"$DATA/kb-s29-import-human.txt"
grep -Fq "imported: 0 skipped: 5" "$DATA/kb-s29-import-human.txt"
grep -Fq "skipped: kb-s29-1" "$DATA/kb-s29-import-human.txt"
"$CLI" --server "$BASE" knowledge import --file "$DATA/kb-s29-export-all-api.json" >"$DATA/kb-s29-import-envelope.txt"
grep -Fq "imported: 0 skipped: 5" "$DATA/kb-s29-import-envelope.txt"
python - "$DATA/kb-s29-bundle.json" "$DATA/kb-s29-bad-bundle.json" <<'PY'
import copy, json, sys
bundle = json.load(open(sys.argv[1], encoding="utf-8"))
bad = copy.deepcopy(bundle)
new_doc = copy.deepcopy(bad["documents"][0])
new_doc["id"] = "kb-s29-new"
bad["documents"].append(new_doc)
bad["documents"].append(copy.deepcopy(bad["documents"][0]))
bad["document_count"] += 2
with open(sys.argv[2], "w", encoding="utf-8") as handle:
    json.dump(bad, handle)
PY
if "$CLI" --server "$BASE" knowledge import --file "$DATA/kb-s29-bad-bundle.json" --json >"$DATA/kb-s29-import-bad.txt" 2>&1; then
  echo "expected duplicate-id knowledge bundle import to fail" >&2
  exit 1
fi
grep -Fq "VALIDATION_ERROR" "$DATA/kb-s29-import-bad.txt"
if "$CLI" --server "$BASE" knowledge get kb-s29-new --json >"$DATA/kb-s29-new-get.txt" 2>&1; then
  echo "expected invalid bundle to write nothing" >&2
  exit 1
fi
grep -Fq "NOT_FOUND" "$DATA/kb-s29-new-get.txt"
printf '{' >"$DATA/kb-s29-malformed.json"
if "$CLI" --server "$BASE" knowledge import --file "$DATA/kb-s29-malformed.json" --json >"$DATA/kb-s29-import-malformed.txt" 2>&1; then
  echo "expected malformed knowledge import file to fail" >&2
  exit 1
fi
grep -Fq "knowledge import file must contain a valid knowledge export bundle JSON" "$DATA/kb-s29-import-malformed.txt"
"$CLI" --server "$BASE" knowledge batch-delete --ids "kb-s29-1,kb-s29-2,kb-s29-3" --json >/dev/null

echo "==> knowledge purge preview and clear (0.7.3)"
cat >"$DATA/kb-s30-1.json" <<'EOF'
{
  "id": "kb-s30-1",
  "title": "Purge One",
  "source": "docs/purge.md",
  "tags": ["s30tag", "s30keep"],
  "content": "purge alpha marker"
}
EOF
cat >"$DATA/kb-s30-2.json" <<'EOF'
{
  "id": "kb-s30-2",
  "title": "Purge Two",
  "source": "docs/purge.md",
  "tags": ["s30other"],
  "content": "purge beta marker"
}
EOF
cat >"$DATA/kb-s30-3.json" <<'EOF'
{
  "id": "kb-s30-3",
  "title": "Purge Three",
  "source": "docs/purge.md",
  "tags": ["s30tag"],
  "content": "purge gamma marker"
}
EOF
"$CLI" --server "$BASE" knowledge ingest --file "$DATA/kb-s30-1.json" --json >/dev/null
"$CLI" --server "$BASE" knowledge ingest --file "$DATA/kb-s30-2.json" --json >/dev/null
"$CLI" --server "$BASE" knowledge ingest --file "$DATA/kb-s30-3.json" --json >/dev/null
"$CLI" --server "$BASE" knowledge export --json >"$DATA/kb-s30-backup-api.json"
python - "$DATA/kb-s30-backup-api.json" "$DATA/kb-s30-backup.json" <<'PY'
import json, sys
api = json.load(open(sys.argv[1], encoding="utf-8"))
assert api["ok"], api
bundle = api["data"]
assert bundle["bundle_version"] == "1.0", bundle
assert bundle["document_count"] == len(bundle["documents"]), bundle
with open(sys.argv[2], "w", encoding="utf-8") as handle:
    json.dump(bundle, handle)
print("knowledge purge backup ok:", bundle["document_count"])
PY
printf '{' >"$DATA/knowledge/kb-s30-corrupt.json"
if "$CLI" --server "$BASE" knowledge purge --tag s30tag --json >"$DATA/kb-s30-unconfirmed-cli.txt" 2>&1; then
  echo "expected unconfirmed knowledge purge to fail" >&2
  exit 1
fi
grep -Fq "knowledge purge requires confirm=true unless dry_run=true" "$DATA/kb-s30-unconfirmed-cli.txt"
"$CLI" --server "$BASE" knowledge purge --tag " s30tag " --dry-run >"$DATA/kb-s30-preview.txt"
grep -Fq "knowledge purge: dry_run=true matched=2 deleted=0 skipped_corrupt=1" "$DATA/kb-s30-preview.txt"
grep -Fq "target: kb-s30-1" "$DATA/kb-s30-preview.txt"
grep -Fq "target: kb-s30-3" "$DATA/kb-s30-preview.txt"
"$CLI" --server "$BASE" knowledge purge --tag " s30tag " --dry-run --json >"$DATA/kb-s30-preview.json"
python - "$BASE" "$DATA/kb-s30-preview.json" <<'PY'
import json, sys, urllib.error, urllib.request

base = sys.argv[1]
preview = json.load(open(sys.argv[2], encoding="utf-8"))
assert preview["ok"], preview
data = preview["data"]
assert data["dry_run"] is True, data
assert data["tag"] == "s30tag", data
assert data["matched_ids"] == ["kb-s30-1", "kb-s30-3"], data
assert data["deleted_ids"] == [], data
assert data["deleted_count"] == 0, data
assert data["skipped_corrupt_count"] == 1, data

def call(path, method="GET", payload=None, raw=None, expected=200):
    data_bytes = raw
    headers = {}
    if payload is not None:
        data_bytes = json.dumps(payload).encode("utf-8")
        headers["Content-Type"] = "application/json"
    if method == "POST":
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(base + path, data=data_bytes, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            assert resp.status == expected, (path, resp.status)
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as err:
        body = err.read().decode("utf-8")
        assert err.code == expected, (path, err.code, body)
        return json.loads(body)

for doc_id in ("kb-s30-1", "kb-s30-2", "kb-s30-3"):
    assert call(f"/api/v1/knowledge/{doc_id}")["data"]["id"] == doc_id
bad_unconfirmed = call("/api/v1/knowledge/purge", "POST", {"tag": "s30tag"}, expected=400)
assert bad_unconfirmed["error"]["code"] == "VALIDATION_ERROR", bad_unconfirmed
bad_confirm = call("/api/v1/knowledge/purge", "POST", {"tag": "s30tag", "confirm": False}, expected=400)
assert bad_confirm["error"]["code"] == "VALIDATION_ERROR", bad_confirm
bad_blank = call("/api/v1/knowledge/purge", "POST", {"tag": " ", "dry_run": True}, expected=400)
assert bad_blank["error"]["code"] == "VALIDATION_ERROR", bad_blank
bad_json = call("/api/v1/knowledge/purge", "POST", raw=b"{", expected=400)
assert bad_json["error"]["code"] == "INVALID_JSON", bad_json
bad_method = call("/api/v1/knowledge/purge", "GET", expected=405)
assert bad_method["error"]["code"] == "METHOD_NOT_ALLOWED", bad_method
assert call("/api/v1/knowledge/kb-s30-1")["data"]["id"] == "kb-s30-1"
print("knowledge purge preview and validation ok")
PY
"$CLI" --server "$BASE" knowledge purge --tag s30tag --confirm --json >"$DATA/kb-s30-purge-tag.json"
python - "$BASE" "$DATA/kb-s30-purge-tag.json" <<'PY'
import json, sys, urllib.error, urllib.request

base = sys.argv[1]
result = json.load(open(sys.argv[2], encoding="utf-8"))
assert result["ok"], result
data = result["data"]
assert data["dry_run"] is False, data
assert data["tag"] == "s30tag", data
assert data["matched_ids"] == ["kb-s30-1", "kb-s30-3"], data
assert data["deleted_ids"] == ["kb-s30-1", "kb-s30-3"], data
assert data["deleted_count"] == 2, data
assert data["skipped_corrupt_count"] == 1, data

def call(path, expected=200):
    req = urllib.request.Request(base + path)
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            assert resp.status == expected, (path, resp.status)
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as err:
        body = err.read().decode("utf-8")
        assert err.code == expected, (path, err.code, body)
        return json.loads(body)

assert call("/api/v1/knowledge/kb-s30-1", 404)["error"]["code"] == "NOT_FOUND"
assert call("/api/v1/knowledge/kb-s30-3", 404)["error"]["code"] == "NOT_FOUND"
assert call("/api/v1/knowledge/kb-s30-2")["data"]["id"] == "kb-s30-2"
search_req = urllib.request.Request(
    base + "/api/v1/knowledge/search",
    data=json.dumps({"query": "purge"}).encode("utf-8"),
    method="POST",
    headers={"Content-Type": "application/json"},
)
with urllib.request.urlopen(search_req, timeout=30) as resp:
    search = json.loads(resp.read().decode("utf-8"))
assert search["ok"] and "purge" in search["data"]["query"], search
assert all(hit["document_id"] not in ("kb-s30-1", "kb-s30-3") for hit in search["data"]["hits"]), search
listed = call("/api/v1/knowledge")["data"]
ids = [doc["id"] for doc in listed]
assert "kb-s30-2" in ids and "kb-s30-1" not in ids and "kb-s30-3" not in ids, ids
print("knowledge purge tag deletion ok:", data["deleted_count"])
PY
python - "$BASE" "$DATA/kb-s30-all-preview.json" <<'PY'
import json, sys, urllib.request
base = sys.argv[1]
req = urllib.request.Request(
    base + "/api/v1/knowledge/purge",
    data=json.dumps({"dry_run": True}).encode("utf-8"),
    method="POST",
    headers={"Content-Type": "application/json"},
)
with urllib.request.urlopen(req, timeout=30) as resp:
    payload = json.loads(resp.read().decode("utf-8"))
assert payload["ok"], payload
data = payload["data"]
assert data["dry_run"] is True and data["deleted_count"] == 0, data
assert data["skipped_corrupt_count"] == 1, data
assert "kb-s30-2" in data["matched_ids"], data
assert "kb-s30-1" not in data["matched_ids"] and "kb-s30-3" not in data["matched_ids"], data
with open(sys.argv[2], "w", encoding="utf-8") as handle:
    json.dump(data, handle)
print("knowledge purge all preview ok:", len(data["matched_ids"]))
PY
python - "$BASE" "$DATA/kb-s30-all-preview.json" "$DATA/kb-s30-purge-all.json" <<'PY'
import json, sys, urllib.request
base = sys.argv[1]
preview = json.load(open(sys.argv[2], encoding="utf-8"))
req = urllib.request.Request(
    base + "/api/v1/knowledge/purge",
    data=json.dumps({"confirm": True}).encode("utf-8"),
    method="POST",
    headers={"Content-Type": "application/json"},
)
with urllib.request.urlopen(req, timeout=30) as resp:
    payload = json.loads(resp.read().decode("utf-8"))
assert payload["ok"], payload
data = payload["data"]
assert data["dry_run"] is False, data
assert data["matched_ids"] == preview["matched_ids"], (data, preview)
assert data["deleted_ids"] == preview["matched_ids"], data
assert data["deleted_count"] == len(preview["matched_ids"]), data
assert data["skipped_corrupt_count"] == 1, data
with urllib.request.urlopen(base + "/api/v1/knowledge", timeout=30) as resp:
    listed = json.loads(resp.read().decode("utf-8"))["data"]
assert listed == [], listed
with urllib.request.urlopen(base + "/api/v1/knowledge/stats", timeout=30) as resp:
    stats = json.loads(resp.read().decode("utf-8"))["data"]
assert stats["document_count"] == 0 and stats["chunk_count"] == 0, stats
with open(sys.argv[3], "w", encoding="utf-8") as handle:
    json.dump(data, handle)
print("knowledge purge all deletion ok:", data["deleted_count"])
PY
[ -f "$DATA/knowledge/kb-s30-corrupt.json" ] || { echo "corrupt knowledge file must be preserved" >&2; exit 1; }
"$CLI" --server "$BASE" knowledge import --file "$DATA/kb-s30-backup.json" --json >"$DATA/kb-s30-restore.json"
python - "$DATA/kb-s30-backup.json" "$DATA/kb-s30-restore.json" <<'PY'
import json, sys
bundle = json.load(open(sys.argv[1], encoding="utf-8"))
restored = json.load(open(sys.argv[2], encoding="utf-8"))
assert restored["ok"], restored
data = restored["data"]
assert data["imported_count"] == bundle["document_count"], (data, bundle)
assert data["skipped_count"] == 0, data
assert [doc["id"] for doc in data["imported_documents"]] == [
    doc["id"] for doc in bundle["documents"]
], data
print("knowledge restore after purge ok:", data["imported_count"])
PY
rm -f "$DATA/knowledge/kb-s30-corrupt.json"
"$CLI" --server "$BASE" knowledge batch-delete --ids "kb-s30-1,kb-s30-2,kb-s30-3" --json >/dev/null

echo "==> parallel run with bounded concurrency"
cat >"$DATA/parallel-pipeline.json" <<'EOF'
{
  "schema_version": "1.0",
  "id": "pipeline-e2e-par",
  "name": "E2E Parallel",
  "description": "",
  "steps": [
    {
      "id": "seed",
      "operator_ref": {"id": "text.length", "version": "1.0.0"},
      "params": {"text": ["StringValue", "hello"]},
      "inputs": [{"name": "raw_text"}],
      "outputs": [{"name": "stats"}]
    },
    {
      "id": "left",
      "operator_ref": {"id": "text.length", "version": "1.0.0"},
      "params": {"text": ["StringValue", "hello"]},
      "inputs": [{"name": "stats"}],
      "outputs": [{"name": "left_stats"}]
    },
    {
      "id": "right",
      "operator_ref": {"id": "text.length", "version": "1.0.0"},
      "params": {"text": ["StringValue", "hello"]},
      "inputs": [{"name": "stats"}],
      "outputs": [{"name": "right_stats"}]
    }
  ],
  "edges": [
    {"from_step": "seed", "to_step": "left"},
    {"from_step": "seed", "to_step": "right"}
  ]
}
EOF
"$CLI" --server "$BASE" run start --file "$DATA/parallel-pipeline.json" --run-id run-e2e-par --max-parallel-steps 2 --json >"$DATA/par-run.json"
grep -q '"id":"run-e2e-par"' "$DATA/par-run.json"
"$CLI" --server "$BASE" run get run-e2e-par | grep -q "status=succeeded"
"$CLI" --server "$BASE" run logs run-e2e-par --step left | grep -q "counted"
"$CLI" --server "$BASE" run logs run-e2e-par --step right | grep -q "counted"
set +e
"$CLI" --server "$BASE" run start --file "$DATA/parallel-pipeline.json" --max-parallel-steps 0 >"$DATA/par-bad.out" 2>&1
CODE=$?
set -e
[ "$CODE" -eq 2 ] || { echo "expected exit 2 for non-positive max-parallel-steps, got $CODE" >&2; exit 1; }

echo "==> worker lifecycle and run admission (0.2.2)"
"$CLI" --server "$BASE" worker register --file examples/workers/local.json --json >"$DATA/worker.json"
grep -q '"id":"local-1"' "$DATA/worker.json"
grep -q '"status":"Active"' "$DATA/worker.json"
"$CLI" --server "$BASE" worker list --json >"$DATA/worker-list.json"
grep -q '"id":"local-1"' "$DATA/worker-list.json"
"$CLI" --server "$BASE" worker get local-1 | grep -q "status=active"
"$CLI" --server "$BASE" worker heartbeat local-1 --json >"$DATA/worker-hb.json"
grep -q '"status":"Active"' "$DATA/worker-hb.json"
# Duplicate registration is a conflict (exit 1).
set +e
"$CLI" --server "$BASE" worker register --file examples/workers/local.json >"$DATA/worker-dup.out" 2>&1
CODE=$?
set -e
[ "$CODE" -eq 1 ] || { echo "expected exit 1 for duplicate worker, got $CODE" >&2; exit 1; }
grep -q 'CONFLICT' "$DATA/worker-dup.out"
# Run routed to the active worker stamps worker_id and succeeds.
"$CLI" --server "$BASE" run start --pipeline-id pipeline-count-text --run-id run-e2e-worker --worker-id local-1 --json >"$DATA/worker-run.json"
grep -q '"worker_id":"local-1"' "$DATA/worker-run.json"
"$CLI" --server "$BASE" run get run-e2e-worker | grep -q "status=succeeded"
# Routing to an unknown worker is rejected (404 -> exit 1).
set +e
"$CLI" --server "$BASE" run start --pipeline-id pipeline-count-text --worker-id missing-worker >"$DATA/worker-unknown.out" 2>&1
CODE=$?
set -e
[ "$CODE" -eq 1 ] || { echo "expected exit 1 for unknown worker, got $CODE" >&2; exit 1; }
grep -q 'NOT_FOUND' "$DATA/worker-unknown.out"
# A worker whose heartbeat timeout elapsed is Offline; admission rejects with conflict.
cat >"$DATA/stale-worker.json" <<'EOF'
{
  "schema_version": "1.0",
  "id": "e2e-stale",
  "name": "E2E Stale Worker",
  "kind": "LocalProcess",
  "capabilities": {"cpu": true, "gpu": false},
  "max_parallel_steps": 1,
  "heartbeat_timeout_ms": 1,
  "status": "Active",
  "registered_at": "0",
  "last_heartbeat_at": "0"
}
EOF
"$CLI" --server "$BASE" worker register --file "$DATA/stale-worker.json" --json >/dev/null
sleep 0.2
"$CLI" --server "$BASE" worker get e2e-stale | grep -q "status=offline"
set +e
"$CLI" --server "$BASE" run start --pipeline-id pipeline-count-text --worker-id e2e-stale >"$DATA/worker-offline.out" 2>&1
CODE=$?
set -e
[ "$CODE" -eq 1 ] || { echo "expected exit 1 for offline worker, got $CODE" >&2; exit 1; }
grep -q 'CONFLICT' "$DATA/worker-offline.out"
# Remove workers; subsequent get is not found (exit 1).
"$CLI" --server "$BASE" worker remove local-1 --json >"$DATA/worker-rm.json"
grep -q '"id":"local-1"' "$DATA/worker-rm.json"
"$CLI" --server "$BASE" worker remove e2e-stale --json >/dev/null
set +e
"$CLI" --server "$BASE" worker get local-1 >"$DATA/worker-gone.out" 2>&1
CODE=$?
set -e
[ "$CODE" -eq 1 ] || { echo "expected exit 1 for removed worker, got $CODE" >&2; exit 1; }
grep -q 'NOT_FOUND' "$DATA/worker-gone.out"

echo "==> concurrent data-dir writers (C2, 0.2.5)"
# A second backend shares the SAME data directory. Worker registration is a
# read-modify-write under the data-directory lock, so parallel registrants
# through different processes must both persist (no lost updates, no
# corruption). Pipeline saves are per-id files serialized by the same lock.
PORT2=$((PORT + 1))
BASE2="http://127.0.0.1:${PORT2}"
OPFORGE_ADDR="127.0.0.1:${PORT2}" OPFORGE_DATA_DIR="$DATA" OPFORGE_NO_SEED=1 \
  "$API" >"$DATA/backend2.log" 2>&1 &
BACKEND2_PID=$!
i=0
while [ "$i" -lt 80 ]; do
  if "$CLI" --server "$BASE2" operator list --json >"$DATA/health2.out" 2>"$DATA/health2.err"; then
    break
  fi
  i=$((i + 1))
  sleep 0.25
done
if [ "$i" -ge 80 ]; then
  echo "second backend did not become ready" >&2
  cat "$DATA/backend2.log" >&2 || true
  cat "$DATA/health2.err" >&2 || true
  exit 1
fi
for name in conc-a conc-b; do
  cat >"$DATA/$name-worker.json" <<EOF
{
  "schema_version": "1.0",
  "id": "e2e-$name",
  "name": "E2E Concurrent $name",
  "kind": "LocalProcess",
  "capabilities": {"cpu": true, "gpu": false},
  "max_parallel_steps": 1,
  "heartbeat_timeout_ms": 60000,
  "status": "Active",
  "registered_at": "0",
  "last_heartbeat_at": "0"
}
EOF
  cat >"$DATA/$name-pipeline.json" <<EOF
{
  "schema_version": "1.0",
  "id": "pipeline-e2e-$name",
  "name": "E2E Concurrent $name",
  "description": "",
  "steps": [
    {
      "id": "count",
      "operator_ref": {"id": "text.length", "version": "1.0.0"},
      "params": {"text": ["StringValue", "hello"]},
      "inputs": [],
      "outputs": [{"name": "stats"}]
    }
  ],
  "edges": []
}
EOF
done
"$CLI" --server "$BASE" worker register --file "$DATA/conc-a-worker.json" --json >"$DATA/conc-a.out" 2>&1 &
CONC_A_PID=$!
"$CLI" --server "$BASE2" worker register --file "$DATA/conc-b-worker.json" --json >"$DATA/conc-b.out" 2>&1 &
CONC_B_PID=$!
wait "$CONC_A_PID" || { echo "concurrent worker register A failed" >&2; cat "$DATA/conc-a.out" >&2; exit 1; }
wait "$CONC_B_PID" || { echo "concurrent worker register B failed" >&2; cat "$DATA/conc-b.out" >&2; exit 1; }
"$CLI" --server "$BASE" pipeline save --file "$DATA/conc-a-pipeline.json" --json >"$DATA/conc-pa.out" 2>&1 &
CONC_PA_PID=$!
"$CLI" --server "$BASE2" pipeline save --file "$DATA/conc-b-pipeline.json" --json >"$DATA/conc-pb.out" 2>&1 &
CONC_PB_PID=$!
wait "$CONC_PA_PID" || { echo "concurrent pipeline save A failed" >&2; cat "$DATA/conc-pa.out" >&2; exit 1; }
wait "$CONC_PB_PID" || { echo "concurrent pipeline save B failed" >&2; cat "$DATA/conc-pb.out" >&2; exit 1; }
"$CLI" --server "$BASE2" worker list --json >"$DATA/conc-workers.json"
grep -q '"id":"e2e-conc-a"' "$DATA/conc-workers.json"
grep -q '"id":"e2e-conc-b"' "$DATA/conc-workers.json"
"$CLI" --server "$BASE" pipeline list --json >"$DATA/conc-pipelines.json"
grep -q "pipeline-e2e-conc-a" "$DATA/conc-pipelines.json"
grep -q "pipeline-e2e-conc-b" "$DATA/conc-pipelines.json"
# Operator registry RMW (0.3.1): parallel registrations through two backends
# must both persist (no lost updates); a draft deleted through backend2 must
# stay deleted even though backend1 still holds a stale in-memory snapshot.
for name in conc-a conc-b; do
  cat >"$DATA/$name-operator.json" <<EOF
{
  "schema_version": "1.0",
  "id": "e2e.op.$name",
  "name": "E2E Concurrent Operator $name",
  "version": "1.0.0",
  "category": "text",
  "modalities": ["text"],
  "description": "concurrent rmw operator",
  "tags": ["e2e"],
  "runtime_kind": "Builtin",
  "params": [
    {"name": "text", "param_type": "String", "required": true, "description": "Input text"}
  ],
  "capabilities": {"cpu": true, "gpu": false},
  "status": "Active",
  "created_at": "1700000000000",
  "updated_at": "1700000001000"
}
EOF
done
sed -e 's/"id": "e2e.op.conc-a"/"id": "e2e.op.draft"/' \
    -e 's/"name": "E2E Concurrent Operator conc-a"/"name": "E2E Concurrent Draft"/' \
    -e 's/"status": "Active"/"status": "Draft"/' \
  "$DATA/conc-a-operator.json" >"$DATA/conc-draft-operator.json"
"$CLI" --server "$BASE" operator register --file "$DATA/conc-draft-operator.json" --json >/dev/null
"$CLI" --server "$BASE" operator register --file "$DATA/conc-a-operator.json" --json >"$DATA/conc-op-a.out" 2>&1 &
CONC_OPA_PID=$!
"$CLI" --server "$BASE2" operator register --file "$DATA/conc-b-operator.json" --json >"$DATA/conc-op-b.out" 2>&1 &
CONC_OPB_PID=$!
wait "$CONC_OPA_PID" || { echo "concurrent operator register A failed" >&2; cat "$DATA/conc-op-a.out" >&2; exit 1; }
wait "$CONC_OPB_PID" || { echo "concurrent operator register B failed" >&2; cat "$DATA/conc-op-b.out" >&2; exit 1; }
PYTHON_RMW=""
for cand in python python3; do
  if command -v "$cand" >/dev/null 2>&1; then PYTHON_RMW="$cand"; break; fi
done
[ -n "$PYTHON_RMW" ] || { echo "python/python3 not found (required for operator RMW delete)" >&2; exit 1; }
"$PYTHON_RMW" - "$BASE2" <<'PYEOF' >"$DATA/conc-op-delete.out" 2>&1
import sys, urllib.request
base = sys.argv[1]
req = urllib.request.Request(
    base + "/api/v1/operators/e2e.op.draft/versions/1.0.0", method="DELETE")
with urllib.request.urlopen(req, timeout=30) as resp:
    print(resp.status)
PYEOF
grep -q "^200" "$DATA/conc-op-delete.out" || { echo "operator delete via backend2 failed" >&2; cat "$DATA/conc-op-delete.out" >&2; exit 1; }
# backend2 performed the last mutation, so its refreshed snapshot is the
# disk truth (cross-process read staleness of backend1 is a documented bound).
"$CLI" --server "$BASE2" operator list --page-size 100 --json >"$DATA/conc-operators.json"
grep -q '"id":"e2e.op.conc-a"' "$DATA/conc-operators.json"
grep -q '"id":"e2e.op.conc-b"' "$DATA/conc-operators.json"
if grep -q '"id":"e2e.op.draft"' "$DATA/conc-operators.json"; then
  echo "deleted operator resurrected by concurrent writes" >&2
  exit 1
fi
# Concurrent writes must not produce corruption backups.
if ls "$DATA"/*.corrupt >/dev/null 2>&1; then
  echo "unexpected .corrupt backup after concurrent writes" >&2
  ls "$DATA"/*.corrupt >&2
  exit 1
fi
"$CLI" --server "$BASE" worker remove e2e-conc-a --json >/dev/null
"$CLI" --server "$BASE2" worker remove e2e-conc-b --json >/dev/null
kill "$BACKEND2_PID" 2>/dev/null || true
wait "$BACKEND2_PID" 2>/dev/null || true
BACKEND2_PID=""

echo "==> external Python adapter protocol (0.2.3)"
PYTHON=""
for cand in python python3; do
  if command -v "$cand" >/dev/null 2>&1; then PYTHON="$cand"; break; fi
done
[ -n "$PYTHON" ] || { echo "python/python3 not found on PATH (required for external adapter scenario)" >&2; exit 1; }
ADAPTER_DIR="$PWD/examples/external/python"
if command -v cygpath >/dev/null 2>&1; then ADAPTER_DIR=$(cygpath -m "$ADAPTER_DIR"); fi
for op in python_word_count python_char_count python_merge_stats; do
  sed -e "s|@ADAPTER_DIR@|$ADAPTER_DIR|g" -e "s|\"program\": \"python\"|\"program\": \"$PYTHON\"|" \
    "examples/operators/$op.json" > "$DATA/$op.json"
  "$CLI" --server "$BASE" operator register --file "$DATA/$op.json" --json >/dev/null
done
"$CLI" --server "$BASE" pipeline validate --file examples/pipelines/python_parallel.json --json >"$DATA/py-validate.json"
grep -q '"valid":true' "$DATA/py-validate.json"
"$CLI" --server "$BASE" pipeline save --file examples/pipelines/python_parallel.json --json >/dev/null
"$CLI" --server "$BASE" run start --pipeline-id pipeline-python-parallel --run-id run-e2e-py --max-parallel-steps 2 --json >"$DATA/py-run.json"
grep -q '"status":"Succeeded"' "$DATA/py-run.json"
"$CLI" --server "$BASE" run get run-e2e-py | grep -q "status=succeeded"
PYSTEPS="$DATA/runs/run-e2e-py/steps"
[ -f "$PYSTEPS/wc/output/wc.json" ] || { echo "missing python wc.json output" >&2; exit 1; }
[ -f "$PYSTEPS/cc/output/cc.json" ] || { echo "missing python cc.json output" >&2; exit 1; }
[ -f "$PYSTEPS/merge/output/merged.json" ] || { echo "missing python merged.json output" >&2; exit 1; }
grep -q '"words"' "$PYSTEPS/wc/output/wc.json"
grep -q '"chars"' "$PYSTEPS/cc/output/cc.json"
grep -q 'wc.json' "$PYSTEPS/merge/output/merged.json"

echo "==> operator generation MVP (0.3.3)"
# 1) generate + register (affix): script persisted under <data>/generated/ and
#    the generated Process descriptor registered under the active version.
cat >"$DATA/spec-affix.json" <<EOF
{
  "template": "text.affix",
  "id": "gen.affix",
  "name": "Generated Affix",
  "version": "1.0.0",
  "description": "Generated affix operator (e2e)",
  "program": "$PYTHON",
  "params": [
    {"name": "prefix", "default_value": ["StringValue", "["]},
    {"name": "suffix", "default_value": ["StringValue", "]"]}
  ]
}
EOF
"$CLI" --server "$BASE" operator generate --file "$DATA/spec-affix.json" --register >"$DATA/gen-affix-human.out"
grep -q "generated operator gen.affix@1.0.0 template=text.affix" "$DATA/gen-affix-human.out"
grep -q " registered" "$DATA/gen-affix-human.out"
[ -f "$DATA/generated/gen_affix.py" ] || { echo "missing generated gen_affix.py" >&2; exit 1; }
"$CLI" --server "$BASE" operator get gen.affix --json >"$DATA/gen-affix-get.json"
grep -q '"id":"gen.affix"' "$DATA/gen-affix-get.json"
grep -q '"runtime_kind":"Process"' "$DATA/gen-affix-get.json"
grep -q '{param.prefix}' "$DATA/gen-affix-get.json"

# 2) previews (case / repeat / replace / affix2): scripts persisted, NOT registered.
for name in case repeat replace affix2; do
  case "$name" in
    case) template="text.case"; title="Generated Case" ;;
    repeat) template="text.repeat"; title="Generated Repeat" ;;
    replace) template="text.replace"; title="Generated Replace" ;;
    affix2) template="text.affix"; title="Generated Affix Two" ;;
  esac
  cat >"$DATA/spec-$name.json" <<EOF
{
  "template": "$template",
  "id": "gen.$name",
  "name": "$title",
  "version": "1.0.0",
  "program": "$PYTHON"
}
EOF
  "$CLI" --server "$BASE" operator generate --file "$DATA/spec-$name.json" --json >"$DATA/gen-$name.out"
  grep -q "\"id\":\"gen.$name\"" "$DATA/gen-$name.out"
  [ -f "$DATA/generated/gen_$name.py" ] || { echo "missing generated gen_$name.py" >&2; exit 1; }
done
set +e
"$CLI" --server "$BASE" --json operator get gen.case >"$DATA/gen-case-get.json" 2>/dev/null
CODE=$?
set -e
[ "$CODE" -eq 1 ] || { echo "preview must not register gen.case (got exit $CODE)" >&2; exit 1; }
grep -q "NOT_FOUND" "$DATA/gen-case-get.json"

# 3) assemble two batches from the preview descriptors and register both
#    concurrently through two backends sharing the same data directory.
"$PYTHON" - "$DATA" <<'PYEOF'
import json
import os
import sys

data = sys.argv[1]


def descriptor(name):
    with open(os.path.join(data, "gen-" + name + ".out"), encoding="utf-8") as handle:
        return json.load(handle)["data"]["descriptor"]


for suffix, names in (("a", ["case", "repeat"]), ("b", ["replace", "affix2"])):
    batch = {"operators": [descriptor(name) for name in names]}
    with open(os.path.join(data, "batch-" + suffix + ".json"), "w", encoding="utf-8") as handle:
        json.dump(batch, handle)
PYEOF
PORT2=$((PORT + 1))
BASE2="http://127.0.0.1:${PORT2}"
OPFORGE_ADDR="127.0.0.1:${PORT2}" OPFORGE_DATA_DIR="$DATA" OPFORGE_NO_SEED=1 \
  "$API" >"$DATA/backend2-gen.log" 2>&1 &
BACKEND2_PID=$!
i=0
while [ "$i" -lt 80 ]; do
  if "$CLI" --server "$BASE2" operator list --json >"$DATA/health-gen2.out" 2>"$DATA/health-gen2.err"; then
    break
  fi
  i=$((i + 1))
  sleep 0.25
done
if [ "$i" -ge 80 ]; then
  echo "second backend (generation) did not become ready" >&2
  cat "$DATA/backend2-gen.log" >&2 || true
  exit 1
fi
"$CLI" --server "$BASE" operator register-batch --file "$DATA/batch-a.json" >"$DATA/batch-a.out" 2>&1 &
BATCH_A_PID=$!
"$CLI" --server "$BASE2" operator register-batch --file "$DATA/batch-b.json" --json >"$DATA/batch-b.out" 2>&1 &
BATCH_B_PID=$!
wait "$BATCH_A_PID" || { echo "concurrent register-batch A failed" >&2; cat "$DATA/batch-a.out" >&2; exit 1; }
wait "$BATCH_B_PID" || { echo "concurrent register-batch B failed" >&2; cat "$DATA/batch-b.out" >&2; exit 1; }
grep -q "^total: 2 registered" "$DATA/batch-a.out"
grep -q "gen.case@1.0.0 active Generated Case" "$DATA/batch-a.out"
grep -q "gen.repeat@1.0.0 active Generated Repeat" "$DATA/batch-a.out"
grep -q '"id":"gen.replace"' "$DATA/batch-b.out"
grep -q '"id":"gen.affix2"' "$DATA/batch-b.out"
kill "$BACKEND2_PID" 2>/dev/null || true
wait "$BACKEND2_PID" 2>/dev/null || true
BACKEND2_PID=""
# A fresh backend loads the persisted snapshot after both concurrent batches.
# Each backend serves its own in-memory snapshot refreshed on mutation, so a
# backend that finished its batch first may not observe the other process's
# write until restarted; starting a fresh reader makes the post-batch check
# deterministic while still verifying the shared on-disk result over HTTP.
PORT3=$((PORT + 2))
BASE3="http://127.0.0.1:${PORT3}"
OPFORGE_ADDR="127.0.0.1:${PORT3}" OPFORGE_DATA_DIR="$DATA" OPFORGE_NO_SEED=1 \
  "$API" >"$DATA/backend3-gen.log" 2>&1 &
BACKEND2_PID=$!
i=0
while [ "$i" -lt 80 ]; do
  if "$CLI" --server "$BASE3" operator list --json >"$DATA/health-gen3.out" 2>"$DATA/health-gen3.err"; then
    break
  fi
  i=$((i + 1))
  sleep 0.25
done
if [ "$i" -ge 80 ]; then
  echo "fresh reader backend (generation) did not become ready" >&2
  cat "$DATA/backend3-gen.log" >&2 || true
  exit 1
fi
"$CLI" --server "$BASE3" operator list --page-size 100 --json >"$DATA/gen-operators.json"
for id in gen.affix gen.case gen.repeat gen.replace gen.affix2; do
  grep -q "\"id\":\"$id\"" "$DATA/gen-operators.json" || { echo "generated operator $id missing after concurrent batch" >&2; exit 1; }
done
if ls "$DATA"/*.corrupt >/dev/null 2>&1; then
  echo "unexpected .corrupt backup after concurrent register-batch" >&2
  ls "$DATA"/*.corrupt >&2
  exit 1
fi
kill "$BACKEND2_PID" 2>/dev/null || true
wait "$BACKEND2_PID" 2>/dev/null || true
BACKEND2_PID=""

# 4) generated operators in pipelines over external input "hello".
# Default-output compatibility regression (default script writes `output.txt`,
# as in 0.3.3). 0.5.0 adds configurable output names; the direct-chaining
# scenario below covers `gen.chain_affix -> gen.chain_case`. This legacy
# scenario keeps covering generated affix -> builtin text.length plus a
# standalone generated case pipeline.
mkdir -p "$DATA/inputs"
printf 'hello' >"$DATA/inputs/input.txt"
cat >"$DATA/gen-pipeline.json" <<'EOF'
{
  "schema_version": "1.0",
  "id": "pipeline-gen-affix-count",
  "name": "Generated Affix Count",
  "description": "Generated affix feeding a downstream builtin step",
  "steps": [
    {
      "id": "affix",
      "operator_ref": {"id": "gen.affix", "version": "1.0.0"},
      "params": {},
      "inputs": [{"name": "input.txt"}],
      "outputs": [{"name": "output.txt"}]
    },
    {
      "id": "count",
      "operator_ref": {"id": "text.length"},
      "params": {"text": ["StringValue", "unused"]},
      "inputs": [{"name": "output.txt"}],
      "outputs": [{"name": "stats.txt"}]
    }
  ],
  "edges": [
    {"from_step": "affix", "to_step": "count"}
  ]
}
EOF
cat >"$DATA/gen-case-pipeline.json" <<'EOF'
{
  "schema_version": "1.0",
  "id": "pipeline-gen-case",
  "name": "Generated Case",
  "description": "Standalone generated case operator",
  "steps": [
    {
      "id": "case",
      "operator_ref": {"id": "gen.case", "version": "1.0.0"},
      "params": {},
      "inputs": [{"name": "input.txt"}],
      "outputs": [{"name": "output.txt"}]
    }
  ],
  "edges": []
}
EOF
for name in gen-pipeline gen-case-pipeline; do
  "$CLI" --server "$BASE" pipeline validate --file "$DATA/$name.json" --json >"$DATA/$name-validate.json"
  grep -q '"valid":true' "$DATA/$name-validate.json"
  "$CLI" --server "$BASE" pipeline save --file "$DATA/$name.json" --json >/dev/null
done
"$CLI" --server "$BASE" run start --pipeline-id pipeline-gen-affix-count --run-id run-e2e-gen-affix --json >"$DATA/gen-run.json"
grep -q '"status":"Succeeded"' "$DATA/gen-run.json"
GEN_AFFIX="$DATA/runs/run-e2e-gen-affix/steps/affix/output/output.txt"
GEN_STATS="$DATA/runs/run-e2e-gen-affix/steps/count/output/stats.txt"
[ -f "$GEN_AFFIX" ] || { echo "missing generated affix output.txt" >&2; exit 1; }
[ "$(cat "$GEN_AFFIX")" = "[hello]" ] || { echo "unexpected generated affix output: $(cat "$GEN_AFFIX")" >&2; exit 1; }
[ -f "$GEN_STATS" ] || { echo "missing downstream stats.txt" >&2; exit 1; }
[ "$(cat "$GEN_STATS")" = "7" ] || { echo "unexpected downstream stats: $(cat "$GEN_STATS")" >&2; exit 1; }
"$CLI" --server "$BASE" run start --pipeline-id pipeline-gen-case --run-id run-e2e-gen-case --json >"$DATA/gen-case-run.json"
grep -q '"status":"Succeeded"' "$DATA/gen-case-run.json"
GEN_CASE="$DATA/runs/run-e2e-gen-case/steps/case/output/output.txt"
[ -f "$GEN_CASE" ] || { echo "missing generated case output.txt" >&2; exit 1; }
[ "$(cat "$GEN_CASE")" = "HELLO" ] || { echo "unexpected generated case output: $(cat "$GEN_CASE")" >&2; exit 1; }

echo "==> generated operator direct chaining (0.5.0)"
# 0.5.0: two generated operators declare distinct output names so the DSL's
# pipeline-global unique output rule is satisfied and they can be chained
# directly (upstream affix -> downstream case).
cat >"$DATA/spec-chain-affix.json" <<EOF
{
  "template": "text.affix",
  "id": "gen.chain_affix",
  "name": "Chained Affix",
  "version": "1.0.0",
  "program": "$PYTHON",
  "output_name": "affix.txt",
  "params": [
    {"name": "prefix", "default_value": ["StringValue", "["]},
    {"name": "suffix", "default_value": ["StringValue", "]"]}
  ]
}
EOF
cat >"$DATA/spec-chain-case.json" <<EOF
{
  "template": "text.case",
  "id": "gen.chain_case",
  "name": "Chained Case",
  "version": "1.0.0",
  "program": "$PYTHON",
  "output_name": "case.txt"
}
EOF
"$CLI" --server "$BASE" operator generate --file "$DATA/spec-chain-affix.json" --register --json >"$DATA/gen-chain-affix.json"
grep -q '"output_name":"affix.txt"' "$DATA/gen-chain-affix.json"
"$CLI" --server "$BASE" operator generate --file "$DATA/spec-chain-case.json" --register --json >"$DATA/gen-chain-case.json"
grep -q '"output_name":"case.txt"' "$DATA/gen-chain-case.json"
grep -q "'affix.txt'" "$DATA/generated/gen_chain_affix.py"
grep -q "'case.txt'" "$DATA/generated/gen_chain_case.py"
cat >"$DATA/gen-chain-pipeline.json" <<'EOF'
{
  "schema_version": "1.0",
  "id": "pipeline-gen-direct-chain",
  "name": "Generated Direct Chain",
  "description": "Two generated operators chained directly using distinct output names",
  "steps": [
    {
      "id": "affix",
      "operator_ref": {"id": "gen.chain_affix", "version": "1.0.0"},
      "params": {},
      "inputs": [{"name": "input.txt"}],
      "outputs": [{"name": "affix.txt"}]
    },
    {
      "id": "case",
      "operator_ref": {"id": "gen.chain_case", "version": "1.0.0"},
      "params": {},
      "inputs": [{"name": "affix.txt"}],
      "outputs": [{"name": "case.txt"}]
    }
  ],
  "edges": [
    {"from_step": "affix", "to_step": "case"}
  ]
}
EOF
"$CLI" --server "$BASE" pipeline validate --file "$DATA/gen-chain-pipeline.json" --json >"$DATA/gen-chain-validate.json"
grep -q '"valid":true' "$DATA/gen-chain-validate.json"
"$CLI" --server "$BASE" pipeline save --file "$DATA/gen-chain-pipeline.json" --json >/dev/null
"$CLI" --server "$BASE" run start --pipeline-id pipeline-gen-direct-chain --run-id run-e2e-gen-chain --json >"$DATA/gen-chain-run.json"
grep -q '"status":"Succeeded"' "$DATA/gen-chain-run.json"
GEN_CHAIN_AFFIX="$DATA/runs/run-e2e-gen-chain/steps/affix/output/affix.txt"
GEN_CHAIN_CASE="$DATA/runs/run-e2e-gen-chain/steps/case/output/case.txt"
[ -f "$GEN_CHAIN_AFFIX" ] || { echo "missing generated direct chain affix.txt" >&2; exit 1; }
[ -f "$GEN_CHAIN_CASE" ] || { echo "missing generated direct chain case.txt" >&2; exit 1; }
[ ! -f "$DATA/runs/run-e2e-gen-chain/steps/affix/output/output.txt" ] || { echo "unexpected default output.txt in named generated step" >&2; exit 1; }
[ "$(cat "$GEN_CHAIN_AFFIX")" = "[hello]" ] || { echo "unexpected direct chain affix output: $(cat "$GEN_CHAIN_AFFIX")" >&2; exit 1; }
[ "$(cat "$GEN_CHAIN_CASE")" = "[HELLO]" ] || { echo "unexpected direct chain case output: $(cat "$GEN_CHAIN_CASE")" >&2; exit 1; }
echo "gen chain ok: $(cat "$GEN_CHAIN_CASE")"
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

echo "==> validation failure, execution failure and timeout"
cat >"$DATA/invalid-pipeline.json" <<'EOF'
{
  "schema_version": "1.0",
  "id": "pipeline-e2e-invalid",
  "name": "E2E Invalid",
  "description": "",
  "steps": [
    {
      "id": "bad",
      "operator_ref": {"id": "missing.op", "version": "1.0.0"},
      "params": {},
      "inputs": [],
      "outputs": [{"name": "out.txt"}]
    }
  ],
  "edges": []
}
EOF
set +e
"$CLI" --server "$BASE" --json pipeline validate --file "$DATA/invalid-pipeline.json" >"$DATA/invalid-validate.json" 2>"$DATA/invalid-validate.err"
CODE=$?
set -e
[ "$CODE" -eq 1 ] || { echo "expected exit 1 for invalid pipeline, got $CODE" >&2; exit 1; }
grep -q '"valid":false' "$DATA/invalid-validate.json"
grep -q '"errors"' "$DATA/invalid-validate.json"

cat >"$DATA/fail-operator.json" <<'EOF'
{
  "schema_version": "1.0",
  "id": "e2e.fail",
  "name": "E2E Fail",
  "version": "1.0.0",
  "category": "test",
  "modalities": ["text"],
  "description": "Process operator that exits non-zero",
  "tags": ["e2e"],
  "runtime_kind": "Process",
  "params": [],
  "capabilities": {"cpu": true, "gpu": false},
  "status": "Active",
  "created_at": "1700000000000",
  "updated_at": "1700000001000",
  "process_command": {
    "program": "git",
    "args": ["rev-parse", "--verify", "definitely-not-a-ref"]
  }
}
EOF
cat >"$DATA/fail-pipeline.json" <<'EOF'
{
  "schema_version": "1.0",
  "id": "pipeline-e2e-fail",
  "name": "E2E Fail",
  "description": "",
  "steps": [
    {
      "id": "fail",
      "operator_ref": {"id": "e2e.fail", "version": "1.0.0"},
      "params": {},
      "inputs": [],
      "outputs": [{"name": "out.txt"}]
    }
  ],
  "edges": []
}
EOF
"$CLI" --server "$BASE" operator register --file "$DATA/fail-operator.json" --json >/dev/null
"$CLI" --server "$BASE" pipeline save --file "$DATA/fail-pipeline.json" --json >/dev/null
"$CLI" --server "$BASE" run start --pipeline-id pipeline-e2e-fail --run-id run-e2e-fail --json >"$DATA/fail-run.json"
grep -q '"status":"Failed"' "$DATA/fail-run.json"
grep -q 'EXECUTION_FAILED' "$DATA/fail-run.json"

"$CLI" --server "$BASE" run start --pipeline-id pipeline-e2e-slow --run-id run-e2e-timeout --timeout-ms 150 --json >"$DATA/timeout-run.json"
grep -q '"status":"Failed"' "$DATA/timeout-run.json"
grep -q 'TIMEOUT' "$DATA/timeout-run.json"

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

echo "==> MCP stdio handshake and tool flow"
MCP_IN="$DATA/mcp.in"
mkfifo "$MCP_IN"
case "$(uname -s 2>/dev/null || echo unknown)" in
  MINGW*|MSYS*|CYGWIN*)
    # Native Windows executables cannot open MSYS FIFOs directly; bridge via a pipe.
    cat <"$MCP_IN" | "$MCP" --data-dir "$DATA" >"$DATA/mcp.out" 2>"$DATA/mcp.err" &
    ;;
  *)
    "$MCP" --data-dir "$DATA" <"$MCP_IN" >"$DATA/mcp.out" 2>"$DATA/mcp.err" &
    ;;
esac
MCP_PID=$!
exec 3>"$MCP_IN"
NEXT_ID=1000
send_mcp() {
  printf '%s\n' "$1" >&3
}
wait_mcp_id() {
  wanted_id="$1"
  i=0
  while [ "$i" -lt 100 ]; do
    if grep -Fq '"id":'"$wanted_id"',' "$DATA/mcp.out" 2>/dev/null; then
      return 0
    fi
    i=$((i+1))
    sleep 0.1
  done
  echo "MCP response missing id $wanted_id" >&2
  cat "$DATA/mcp.err" >&2 || true
  return 1
}
wait_run_status() {
  wanted_run="$1"
  wanted_status="$2"
  i=0
  while [ "$i" -lt 100 ]; do
    if grep -F "$wanted_run" "$DATA/mcp.out" 2>/dev/null |
      grep -Fq '\"status\":\"'"$wanted_status"'\"'; then
      return 0
    fi
    NEXT_ID=$((NEXT_ID + 1))
    printf '{"jsonrpc":"2.0","id":%d,"method":"tools/call","params":{"name":"get_run","arguments":{"run_id":"%s"}}}\n' \
      "$NEXT_ID" "$wanted_run" >&3
    i=$((i+1))
    sleep 0.1
  done
  echo "MCP run $wanted_run did not reach status $wanted_status" >&2
  cat "$DATA/mcp.err" >&2 || true
  return 1
}

send_mcp '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"e2e","version":"1.0"}}}'
wait_mcp_id 1
grep -F '"id":1,' "$DATA/mcp.out" | grep -Fq '"protocolVersion":"2025-06-18"'
grep -F '"id":1,' "$DATA/mcp.out" | grep -Fq '"resources"'
grep -F '"id":1,' "$DATA/mcp.out" | grep -Fq '"prompts"'
send_mcp '{"jsonrpc":"2.0","method":"notifications/initialized"}'
send_mcp '{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
wait_mcp_id 2
grep -Fq '"list_operators"' "$DATA/mcp.out"
grep -Fq '"cancel_run"' "$DATA/mcp.out"
send_mcp '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"list_operators","arguments":{"category":"text"}}}'
wait_mcp_id 3
grep -Fq 'text.length' "$DATA/mcp.out"
send_mcp '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"get_operator","arguments":{"id":"text.length"}}}'
wait_mcp_id 4
grep -Fq 'params_schema' "$DATA/mcp.out"
send_mcp '{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"validate_pipeline","arguments":{"pipeline_id":"pipeline-count-text"}}}'
wait_mcp_id 5
grep -Fq '\"valid\":true' "$DATA/mcp.out"
send_mcp '{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"run_pipeline","arguments":{"pipeline_id":"pipeline-count-text","run_id":"run-mcp-e2e"}}}'
wait_mcp_id 6
grep -Fq 'run-mcp-e2e' "$DATA/mcp.out"
wait_run_status run-mcp-e2e Succeeded
send_mcp '{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"get_run_logs","arguments":{"run_id":"run-mcp-e2e","offset":0}}}'
wait_mcp_id 7
grep -Fq 'counted' "$DATA/mcp.out"

send_mcp '{"jsonrpc":"2.0","id":8,"method":"tools/call","params":{"name":"run_pipeline","arguments":{"pipeline_id":"pipeline-e2e-slow","run_id":"run-mcp-cancel"}}}'
wait_mcp_id 8
wait_run_status run-mcp-cancel Running
send_mcp '{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"cancel_run","arguments":{"run_id":"run-mcp-cancel"}}}'
wait_mcp_id 9
wait_run_status run-mcp-cancel Cancelled
send_mcp '{"jsonrpc":"2.0","id":10,"method":"tools/call","params":{"name":"get_run_logs","arguments":{"run_id":"run-mcp-cancel","step_id":"slow","offset":0}}}'
wait_mcp_id 10
grep -Fq 'cancelled' "$DATA/mcp.out"
send_mcp '{"jsonrpc":"2.0","id":11,"method":"tools/call","params":{"name":"missing_tool","arguments":{}}}'
wait_mcp_id 11
grep -Fq '"code":-32602' "$DATA/mcp.out"
send_mcp "$(printf '{"jsonrpc":"2.0","id":12,"method":"tools/call","params":{"name":"validate_pipeline","arguments":{"pipeline":%s}}}' "$(tr -d '\n' < "$DATA/invalid-pipeline.json")")"
wait_mcp_id 12
grep -Fq '\"valid\":false' "$DATA/mcp.out"

# Agent knowledge/RAG tools (0.6.0): ingest -> search -> list -> get.
send_mcp '{"jsonrpc":"2.0","id":13,"method":"tools/call","params":{"name":"knowledge_ingest","arguments":{"id":"kb-e2e","title":"E2E Knowledge","source":"knowledge/e2e.md","tags":["e2e","rag"],"content":"OpForge knowledge search returns citations.\n\nSecond chunk explains MCP knowledge tools."}}}'
wait_mcp_id 13
grep -F '"id":13,' "$DATA/mcp.out" | grep -Fq 'kb-e2e'
grep -F '"id":13,' "$DATA/mcp.out" | grep -Fq 'chunk_count'
send_mcp '{"jsonrpc":"2.0","id":14,"method":"tools/call","params":{"name":"knowledge_search","arguments":{"query":"knowledge citations","limit":2}}}'
wait_mcp_id 14
grep -F '"id":14,' "$DATA/mcp.out" | grep -Fq 'document_id'
grep -F '"id":14,' "$DATA/mcp.out" | grep -Fq 'knowledge/e2e.md'
send_mcp '{"jsonrpc":"2.0","id":15,"method":"tools/call","params":{"name":"knowledge_list","arguments":{}}}'
wait_mcp_id 15
grep -F '"id":15,' "$DATA/mcp.out" | grep -Fq 'kb-e2e'
send_mcp '{"jsonrpc":"2.0","id":16,"method":"tools/call","params":{"name":"knowledge_get","arguments":{"id":"kb-e2e"}}}'
wait_mcp_id 16
grep -F '"id":16,' "$DATA/mcp.out" | grep -Fq 'Second chunk explains'
send_mcp '{"jsonrpc":"2.0","id":17,"method":"tools/call","params":{"name":"knowledge_search","arguments":{"query":"   "}}}'
wait_mcp_id 17
grep -F '"id":17,' "$DATA/mcp.out" | grep -Fq 'VALIDATION_ERROR'

# Agent MCP Resources & Prompts (0.6.1): shipped/stored knowledge resources + Skill/Rules prompts.
send_mcp '{"jsonrpc":"2.0","id":18,"method":"resources/list"}'
wait_mcp_id 18
grep -F '"id":18,' "$DATA/mcp.out" | grep -Fq 'opforge://knowledge/kb-e2e'
grep -F '"id":18,' "$DATA/mcp.out" | grep -Fq 'opforge://knowledge/file/mcp-tools.md'
send_mcp '{"jsonrpc":"2.0","id":19,"method":"resources/read","params":{"uri":"opforge://knowledge/kb-e2e"}}'
wait_mcp_id 19
grep -F '"id":19,' "$DATA/mcp.out" | grep -Fq 'Second chunk explains'
grep -F '"id":19,' "$DATA/mcp.out" | grep -Fq '"mimeType":"text/plain"'
send_mcp '{"jsonrpc":"2.0","id":20,"method":"resources/read","params":{"uri":"opforge://knowledge/file/mcp-tools.md"}}'
wait_mcp_id 20
grep -F '"id":20,' "$DATA/mcp.out" | grep -Fq 'knowledge_ingest'
grep -F '"id":20,' "$DATA/mcp.out" | grep -Fq '"mimeType":"text/markdown"'
send_mcp '{"jsonrpc":"2.0","id":21,"method":"prompts/list"}'
wait_mcp_id 21
grep -F '"id":21,' "$DATA/mcp.out" | grep -Fq 'opforge-skill'
grep -F '"id":21,' "$DATA/mcp.out" | grep -Fq 'opforge-rules'
send_mcp '{"jsonrpc":"2.0","id":22,"method":"prompts/get","params":{"name":"opforge-rules"}}'
wait_mcp_id 22
grep -F '"id":22,' "$DATA/mcp.out" | grep -Fq 'OpForge Agent Rules'
grep -F '"id":22,' "$DATA/mcp.out" | grep -Fq '"role":"user"'
send_mcp '{"jsonrpc":"2.0","id":23,"method":"resources/read","params":{"uri":"opforge://knowledge/file/missing.md"}}'
wait_mcp_id 23
grep -F '"id":23,' "$DATA/mcp.out" | grep -Fq '"code":-32002'
send_mcp '{"jsonrpc":"2.0","id":24,"method":"prompts/get","params":{"name":"missing-prompt"}}'
wait_mcp_id 24
grep -F '"id":24,' "$DATA/mcp.out" | grep -Fq '"code":-32602'
send_mcp '{"jsonrpc":"2.0","id":25,"method":"resources/read","params":{"uri":"opforge://knowledge/file/../skills/opforge/SKILL.md"}}'
wait_mcp_id 25
grep -F '"id":25,' "$DATA/mcp.out" | grep -Fq '"code":-32002'

# Agent workflow and gateway alignment (0.6.2): MCP suggestion + REST knowledge visibility.
send_mcp '{"jsonrpc":"2.0","id":26,"method":"tools/call","params":{"name":"suggest_pipeline","arguments":{"target":"character length","pipeline_id":"suggested-consistency","max_operators":2,"max_evidence":3}}}'
wait_mcp_id 26
grep -F '"id":26,' "$DATA/mcp.out" | grep -Fq 'suggested-consistency'
grep -F '"id":26,' "$DATA/mcp.out" | grep -Fq 'text.length'
grep -F '"id":26,' "$DATA/mcp.out" | grep -Fq 'kb-rest'
send_mcp '{"jsonrpc":"2.0","id":27,"method":"tools/call","params":{"name":"knowledge_get","arguments":{"id":"kb-rest"}}}'
wait_mcp_id 27
grep -F '"id":27,' "$DATA/mcp.out" | grep -Fq 'REST Character Length'
send_mcp '{"jsonrpc":"2.0","id":28,"method":"tools/call","params":{"name":"knowledge_list","arguments":{}}}'
wait_mcp_id 28
grep -F '"id":28,' "$DATA/mcp.out" | grep -Fq 'kb-rest'
send_mcp '{"jsonrpc":"2.0","id":29,"method":"tools/call","params":{"name":"suggest_pipeline","arguments":{"target":"   "}}}'
wait_mcp_id 29
grep -F '"id":29,' "$DATA/mcp.out" | grep -Fq 'VALIDATION_ERROR'
"$CLI" --server "$BASE" pipeline suggest --target "character length" --pipeline-id suggested-consistency --max-operators 2 --max-evidence 3 --json >"$DATA/suggest-http-consistency.json"
python - "$DATA/mcp.out" "$DATA/suggest-http-consistency.json" <<'PY'
import json, sys
mcp_line = None
with open(sys.argv[1], encoding="utf-8") as handle:
    for line in handle:
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        if obj.get("id") == 26:
            mcp_line = obj
assert mcp_line is not None, "missing MCP response id 26"
result = mcp_line["result"]
assert not result.get("isError"), result
mcp_data = json.loads(result["content"][0]["text"])
http_payload = json.load(open(sys.argv[2], encoding="utf-8"))
assert http_payload["ok"], http_payload
assert http_payload["data"] == mcp_data, (http_payload["data"], mcp_data)
print("http/mcp suggestion consistency ok:", mcp_data["pipeline"]["id"])
PY

# Optional model adapter and hybrid retrieval (0.6.3): grounded answer + hybrid search parity.
send_mcp '{"jsonrpc":"2.0","id":30,"method":"tools/call","params":{"name":"knowledge_answer","arguments":{"question":"character length","limit":2}}}'
wait_mcp_id 30
grep -F '"id":30,' "$DATA/mcp.out" | grep -Fq 'local-extractive'
grep -F '"id":30,' "$DATA/mcp.out" | grep -Fq '[1]'
grep -F '"id":30,' "$DATA/mcp.out" | grep -Fq 'kb-rest'
send_mcp '{"jsonrpc":"2.0","id":31,"method":"tools/call","params":{"name":"knowledge_hybrid_search","arguments":{"query":"character length","limit":2,"alpha":0.3}}}'
wait_mcp_id 31
grep -F '"id":31,' "$DATA/mcp.out" | grep -Fq 'hits'
grep -F '"id":31,' "$DATA/mcp.out" | grep -Fq 'kb-rest'
send_mcp '{"jsonrpc":"2.0","id":32,"method":"tools/call","params":{"name":"knowledge_answer","arguments":{"question":"   "}}}'
wait_mcp_id 32
grep -F '"id":32,' "$DATA/mcp.out" | grep -Fq 'VALIDATION_ERROR'
send_mcp '{"jsonrpc":"2.0","id":33,"method":"tools/call","params":{"name":"knowledge_hybrid_search","arguments":{"query":"character length","alpha":2.0}}}'
wait_mcp_id 33
grep -F '"id":33,' "$DATA/mcp.out" | grep -Fq 'VALIDATION_ERROR'
"$CLI" --server "$BASE" knowledge answer "character length" --limit 2 --json >"$DATA/kb-answer-consistency.json"
"$CLI" --server "$BASE" knowledge hybrid-search "character length" --limit 2 --alpha 0.3 --json >"$DATA/kb-hybrid-consistency.json"
python - "$DATA/mcp.out" "$DATA/kb-answer-consistency.json" "$DATA/kb-hybrid-consistency.json" <<'PY'
import json, sys
responses = {}
with open(sys.argv[1], encoding="utf-8") as handle:
    for line in handle:
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        if obj.get("id") in (30, 31):
            responses[obj["id"]] = obj
for call_id, rest_path, label in (
    (30, sys.argv[2], "knowledge_answer"),
    (31, sys.argv[3], "knowledge_hybrid_search"),
):
    assert call_id in responses, f"missing MCP response id {call_id}"
    result = responses[call_id]["result"]
    assert not result.get("isError"), result
    mcp_data = json.loads(result["content"][0]["text"])
    rest_payload = json.load(open(rest_path, encoding="utf-8"))
    assert rest_payload["ok"], rest_payload
    assert rest_payload["data"] == mcp_data, (label, rest_payload["data"], mcp_data)
    print(f"http/mcp {label} consistency ok")
PY

# Knowledge lifecycle governance (0.7.0): pagination/tag parity, delete and resource cleanup.
send_mcp '{"jsonrpc":"2.0","id":34,"method":"tools/call","params":{"name":"knowledge_list","arguments":{"page":1,"page_size":1,"tag":"e2e"}}}'
wait_mcp_id 34
grep -F '"id":34,' "$DATA/mcp.out" | grep -Fq 'has_more'
grep -F '"id":34,' "$DATA/mcp.out" | grep -Fq 'kb-e2e'
send_mcp '{"jsonrpc":"2.0","id":35,"method":"tools/call","params":{"name":"knowledge_list","arguments":{"page":0}}}'
wait_mcp_id 35
grep -F '"id":35,' "$DATA/mcp.out" | grep -Fq 'VALIDATION_ERROR'
"$CLI" --server "$BASE" knowledge list --page 1 --page-size 1 --tag e2e --json >"$DATA/kb-page-consistency.json"
python - "$DATA/mcp.out" "$DATA/kb-page-consistency.json" <<'PY'
import json, sys
responses = {}
with open(sys.argv[1], encoding="utf-8") as handle:
    for line in handle:
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        if obj.get("id") == 34:
            responses[34] = obj
assert 34 in responses, "missing MCP response id 34"
result = responses[34]["result"]
assert not result.get("isError"), result
mcp_data = json.loads(result["content"][0]["text"])
rest_payload = json.load(open(sys.argv[2], encoding="utf-8"))
assert rest_payload["ok"], rest_payload
assert rest_payload["data"] == mcp_data, (rest_payload["data"], mcp_data)
print("http/mcp knowledge_list consistency ok")
PY
send_mcp '{"jsonrpc":"2.0","id":36,"method":"tools/call","params":{"name":"knowledge_delete","arguments":{"id":"kb-e2e"}}}'
wait_mcp_id 36
grep -F '"id":36,' "$DATA/mcp.out" | grep -Fq 'kb-e2e'
if grep -F '"id":36,' "$DATA/mcp.out" | grep -Fq '"isError":true'; then
  echo "expected MCP knowledge_delete success" >&2
  exit 1
fi
if "$CLI" --server "$BASE" knowledge get kb-e2e --json >"$DATA/kb-e2e-deleted.txt" 2>&1; then
  echo "expected CLI to observe MCP knowledge delete" >&2
  exit 1
fi
grep -Fq "NOT_FOUND" "$DATA/kb-e2e-deleted.txt"
send_mcp '{"jsonrpc":"2.0","id":37,"method":"resources/read","params":{"uri":"opforge://knowledge/kb-e2e"}}'
wait_mcp_id 37
grep -F '"id":37,' "$DATA/mcp.out" | grep -Fq -- '-32002'
send_mcp '{"jsonrpc":"2.0","id":38,"method":"tools/call","params":{"name":"knowledge_ingest","arguments":{"id":"kb-e2e-resource-cleanup","title":"Resource Cleanup","tags":["cleanup"],"content":"resource cleanup marker"}}}'
wait_mcp_id 38
grep -F '"id":38,' "$DATA/mcp.out" | grep -Fq 'kb-e2e-resource-cleanup'
send_mcp '{"jsonrpc":"2.0","id":39,"method":"resources/read","params":{"uri":"opforge://knowledge/kb-e2e-resource-cleanup"}}'
wait_mcp_id 39
grep -F '"id":39,' "$DATA/mcp.out" | grep -Fq 'resource cleanup marker'
send_mcp '{"jsonrpc":"2.0","id":40,"method":"tools/call","params":{"name":"knowledge_delete","arguments":{"id":"kb-e2e-resource-cleanup"}}}'
wait_mcp_id 40
if grep -F '"id":40,' "$DATA/mcp.out" | grep -Fq '"isError":true'; then
  echo "expected cleanup delete success" >&2
  exit 1
fi
send_mcp '{"jsonrpc":"2.0","id":41,"method":"tools/call","params":{"name":"knowledge_list","arguments":{"page":1,"page_size":10,"tag":"cleanup"}}}'
wait_mcp_id 41
grep -F '"id":41,' "$DATA/mcp.out" | grep -Fq '"total\":0' || grep -F '"id":41,' "$DATA/mcp.out" | grep -Fq '"total":0'

# Knowledge batch delete and stats (0.7.1): MCP/CLI parity and partial-missing batch.
send_mcp '{"jsonrpc":"2.0","id":42,"method":"tools/call","params":{"name":"knowledge_ingest","arguments":{"id":"kb-mcp-s28-1","title":"MCP Batch One","tags":["mcp28"],"content":"mcp batch alpha"}}}'
wait_mcp_id 42
send_mcp '{"jsonrpc":"2.0","id":43,"method":"tools/call","params":{"name":"knowledge_ingest","arguments":{"id":"kb-mcp-s28-2","title":"MCP Batch Two","tags":["mcp28"],"content":"mcp batch beta"}}}'
wait_mcp_id 43
send_mcp '{"jsonrpc":"2.0","id":44,"method":"tools/call","params":{"name":"knowledge_stats","arguments":{}}}'
wait_mcp_id 44
"$CLI" --server "$BASE" knowledge stats --json >"$DATA/kb-mcp-stats-consistency.json"
python - "$DATA/mcp.out" "$DATA/kb-mcp-stats-consistency.json" <<'PY'
import json, sys
responses = {}
with open(sys.argv[1], encoding="utf-8") as handle:
    for line in handle:
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        if obj.get("id") == 44:
            responses[44] = obj
assert 44 in responses, "missing MCP response id 44"
result = responses[44]["result"]
assert not result.get("isError"), result
mcp_data = json.loads(result["content"][0]["text"])
rest_payload = json.load(open(sys.argv[2], encoding="utf-8"))
assert rest_payload["ok"], rest_payload
assert rest_payload["data"] == mcp_data, (rest_payload["data"], mcp_data)
assert {entry["tag"]: entry["document_count"] for entry in mcp_data["tags"]}.get("mcp28") == 2, mcp_data
print("http/mcp knowledge_stats consistency ok")
PY
send_mcp '{"jsonrpc":"2.0","id":45,"method":"tools/call","params":{"name":"knowledge_batch_delete","arguments":{"ids":["kb-mcp-s28-1","kb-mcp-s28-1"]}}}'
wait_mcp_id 45
grep -F '"id":45,' "$DATA/mcp.out" | grep -Fq 'VALIDATION_ERROR'
send_mcp '{"jsonrpc":"2.0","id":46,"method":"tools/call","params":{"name":"knowledge_batch_delete","arguments":{"ids":["kb-mcp-s28-1","kb-mcp-s28-missing"]}}}'
wait_mcp_id 46
if grep -F '"id":46,' "$DATA/mcp.out" | grep -Fq '"isError":true'; then
  echo "expected MCP knowledge_batch_delete partial success" >&2
  exit 1
fi
grep -F '"id":46,' "$DATA/mcp.out" | grep -Fq 'missing_ids'
grep -F '"id":46,' "$DATA/mcp.out" | grep -Fq 'kb-mcp-s28-missing'
send_mcp '{"jsonrpc":"2.0","id":47,"method":"tools/call","params":{"name":"knowledge_stats","arguments":{}}}'
wait_mcp_id 47
"$CLI" --server "$BASE" knowledge stats --json >"$DATA/kb-mcp-stats-after.json"
python - "$DATA/mcp.out" "$DATA/kb-mcp-stats-after.json" <<'PY'
import json, sys
responses = {}
with open(sys.argv[1], encoding="utf-8") as handle:
    for line in handle:
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        if obj.get("id") == 47:
            responses[47] = obj
assert 47 in responses, "missing MCP response id 47"
result = responses[47]["result"]
assert not result.get("isError"), result
mcp_data = json.loads(result["content"][0]["text"])
rest_payload = json.load(open(sys.argv[2], encoding="utf-8"))
assert rest_payload["data"] == mcp_data
tags = {entry["tag"]: entry["document_count"] for entry in mcp_data["tags"]}
assert tags.get("mcp28") == 1, tags
print("http/mcp knowledge_stats after batch delete ok")
PY
send_mcp '{"jsonrpc":"2.0","id":48,"method":"tools/call","params":{"name":"knowledge_batch_delete","arguments":{"ids":["kb-mcp-s28-2"]}}}'
wait_mcp_id 48
if grep -F '"id":48,' "$DATA/mcp.out" | grep -Fq '"isError":true'; then
  echo "expected MCP knowledge_batch_delete cleanup success" >&2
  exit 1
fi
send_mcp '{"jsonrpc":"2.0","id":49,"method":"tools/call","params":{"name":"knowledge_stats","arguments":{}}}'
wait_mcp_id 49
python - "$DATA/mcp.out" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as handle:
    for line in handle:
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        if obj.get("id") == 49:
            result = obj["result"]
            assert not result.get("isError"), result
            data = json.loads(result["content"][0]["text"])
            tags = {entry["tag"]: entry["document_count"] for entry in data["tags"]}
            assert "mcp28" not in tags, tags
            print("mcp knowledge batch cleanup ok")
            sys.exit(0)
raise SystemExit("missing MCP response id 49")
PY


# Knowledge export and import (0.7.2): MCP parity, skip/overwrite, and validation.
send_mcp '{"jsonrpc":"2.0","id":50,"method":"tools/call","params":{"name":"knowledge_ingest","arguments":{"id":"kb-mcp-s29-1","title":"MCP Export One","tags":["mcp29","mcp29shared"],"content":"mcp export alpha"}}}'
wait_mcp_id 50
send_mcp '{"jsonrpc":"2.0","id":51,"method":"tools/call","params":{"name":"knowledge_ingest","arguments":{"id":"kb-mcp-s29-2","title":"MCP Export Two","tags":["mcp29other"],"content":"mcp export beta"}}}'
wait_mcp_id 51
send_mcp '{"jsonrpc":"2.0","id":52,"method":"tools/call","params":{"name":"knowledge_export","arguments":{"tag":" mcp29 "}}}'
wait_mcp_id 52
python - "$DATA/mcp.out" "$DATA/mcp-s29-bundle.json" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as handle:
    for line in handle:
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        if obj.get("id") == 52:
            result = obj["result"]
            assert not result.get("isError"), result
            data = json.loads(result["content"][0]["text"])
            assert data["bundle_version"] == "1.0", data
            assert data["document_count"] == len(data["documents"]), data
            assert [doc["id"] for doc in data["documents"]] == ["kb-mcp-s29-1"], data
            with open(sys.argv[2], "w", encoding="utf-8") as out:
                json.dump(data, out)
            print("mcp knowledge_export ok:", data["document_count"])
            sys.exit(0)
raise SystemExit("missing MCP response id 52")
PY
python - "$DATA/mcp-s29-bundle.json" "$DATA/mcp-s29-import-req.json" <<'PY'
import json, sys
bundle = json.load(open(sys.argv[1], encoding="utf-8"))
request = {
    "jsonrpc": "2.0",
    "id": 53,
    "method": "tools/call",
    "params": {"name": "knowledge_import", "arguments": {"bundle": bundle}},
}
with open(sys.argv[2], "w", encoding="utf-8") as handle:
    json.dump(request, handle)
PY
send_mcp "$(cat "$DATA/mcp-s29-import-req.json")"
wait_mcp_id 53
python - "$DATA/mcp.out" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as handle:
    for line in handle:
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        if obj.get("id") == 53:
            result = obj["result"]
            assert not result.get("isError"), result
            data = json.loads(result["content"][0]["text"])
            assert data["imported_count"] == 0, data
            assert data["skipped_count"] == 1, data
            assert data["skipped_existing_ids"] == ["kb-mcp-s29-1"], data
            print("mcp knowledge_import skip ok")
            sys.exit(0)
raise SystemExit("missing MCP response id 53")
PY
send_mcp '{"jsonrpc":"2.0","id":54,"method":"tools/call","params":{"name":"knowledge_delete","arguments":{"id":"kb-mcp-s29-1"}}}'
wait_mcp_id 54
if grep -F '"id":54,' "$DATA/mcp.out" | grep -Fq '"isError":true'; then
  echo "expected MCP knowledge_delete success before import" >&2
  exit 1
fi
python - "$DATA/mcp-s29-bundle.json" "$DATA/mcp-s29-import-req2.json" <<'PY'
import json, sys
bundle = json.load(open(sys.argv[1], encoding="utf-8"))
request = {
    "jsonrpc": "2.0",
    "id": 55,
    "method": "tools/call",
    "params": {"name": "knowledge_import", "arguments": {"bundle": bundle, "overwrite": False}},
}
with open(sys.argv[2], "w", encoding="utf-8") as handle:
    json.dump(request, handle)
PY
send_mcp "$(cat "$DATA/mcp-s29-import-req2.json")"
wait_mcp_id 55
python - "$DATA/mcp.out" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as handle:
    for line in handle:
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        if obj.get("id") == 55:
            result = obj["result"]
            assert not result.get("isError"), result
            data = json.loads(result["content"][0]["text"])
            assert data["imported_count"] == 1, data
            assert data["skipped_count"] == 0, data
            assert [doc["id"] for doc in data["imported_documents"]] == ["kb-mcp-s29-1"], data
            assert "mcp export alpha" in data["imported_documents"][0]["content"], data
            print("mcp knowledge_import restore ok")
            sys.exit(0)
raise SystemExit("missing MCP response id 55")
PY
send_mcp '{"jsonrpc":"2.0","id":56,"method":"tools/call","params":{"name":"knowledge_import","arguments":{"bundle":{"bundle_version":"9.9","document_count":0,"documents":[]}}}}'
wait_mcp_id 56
grep -F '"id":56,' "$DATA/mcp.out" | grep -Fq '"isError":true'
grep -F '"id":56,' "$DATA/mcp.out" | grep -Fq 'VALIDATION_ERROR'
send_mcp '{"jsonrpc":"2.0","id":57,"method":"tools/call","params":{"name":"knowledge_batch_delete","arguments":{"ids":["kb-mcp-s29-1","kb-mcp-s29-2"]}}}'
wait_mcp_id 57
if grep -F '"id":57,' "$DATA/mcp.out" | grep -Fq '"isError":true'; then
  echo "expected MCP knowledge_batch_delete cleanup success" >&2
  exit 1
fi

# Knowledge purge (0.7.3): MCP preview, confirmation, tag and clear-all parity.
send_mcp '{"jsonrpc":"2.0","id":58,"method":"tools/call","params":{"name":"knowledge_ingest","arguments":{"id":"kb-mcp-s30-1","title":"MCP Purge One","tags":["mcp30","mcp30keep"],"content":"mcp purge alpha"}}}'
wait_mcp_id 58
send_mcp '{"jsonrpc":"2.0","id":59,"method":"tools/call","params":{"name":"knowledge_ingest","arguments":{"id":"kb-mcp-s30-2","title":"MCP Purge Two","tags":["mcp30keep"],"content":"mcp purge beta"}}}'
wait_mcp_id 59
send_mcp '{"jsonrpc":"2.0","id":60,"method":"tools/call","params":{"name":"knowledge_ingest","arguments":{"id":"kb-mcp-s30-3","title":"MCP Purge Three","tags":["mcp30"],"content":"mcp purge gamma"}}}'
wait_mcp_id 60
send_mcp '{"jsonrpc":"2.0","id":61,"method":"tools/call","params":{"name":"knowledge_purge","arguments":{"tag":" mcp30 ","dry_run":true}}}'
wait_mcp_id 61
python - "$DATA/mcp.out" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as handle:
    for line in handle:
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        if obj.get("id") == 61:
            result = obj["result"]
            assert not result.get("isError"), result
            data = json.loads(result["content"][0]["text"])
            assert data["dry_run"] is True, data
            assert data["tag"] == "mcp30", data
            assert data["matched_ids"] == ["kb-mcp-s30-1", "kb-mcp-s30-3"], data
            assert data["deleted_ids"] == [] and data["deleted_count"] == 0, data
            assert data["skipped_corrupt_count"] == 0, data
            print("mcp knowledge_purge preview ok:", len(data["matched_ids"]))
            sys.exit(0)
raise SystemExit("missing MCP response id 61")
PY
send_mcp '{"jsonrpc":"2.0","id":62,"method":"tools/call","params":{"name":"knowledge_purge","arguments":{"tag":"mcp30"}}}'
wait_mcp_id 62
grep -F '"id":62,' "$DATA/mcp.out" | grep -Fq '"isError":true'
grep -F '"id":62,' "$DATA/mcp.out" | grep -Fq 'VALIDATION_ERROR'
send_mcp '{"jsonrpc":"2.0","id":63,"method":"tools/call","params":{"name":"knowledge_purge","arguments":{"tag":" mcp30 ","confirm":true}}}'
wait_mcp_id 63
python - "$DATA/mcp.out" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as handle:
    for line in handle:
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        if obj.get("id") == 63:
            result = obj["result"]
            assert not result.get("isError"), result
            data = json.loads(result["content"][0]["text"])
            assert data["dry_run"] is False and data["tag"] == "mcp30", data
            assert data["matched_ids"] == ["kb-mcp-s30-1", "kb-mcp-s30-3"], data
            assert data["deleted_ids"] == ["kb-mcp-s30-1", "kb-mcp-s30-3"], data
            assert data["deleted_count"] == 2, data
            print("mcp knowledge_purge tag delete ok:", data["deleted_count"])
            sys.exit(0)
raise SystemExit("missing MCP response id 63")
PY
send_mcp '{"jsonrpc":"2.0","id":64,"method":"tools/call","params":{"name":"knowledge_purge","arguments":{"dry_run":true}}}'
wait_mcp_id 64
python - "$DATA/mcp.out" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as handle:
    for line in handle:
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        if obj.get("id") == 64:
            result = obj["result"]
            assert not result.get("isError"), result
            data = json.loads(result["content"][0]["text"])
            assert data["dry_run"] is True and data["deleted_count"] == 0, data
            assert "kb-mcp-s30-2" in data["matched_ids"], data
            assert "kb-mcp-s30-1" not in data["matched_ids"], data
            assert "kb-mcp-s30-3" not in data["matched_ids"], data
            print("mcp knowledge_purge all preview ok:", len(data["matched_ids"]))
            sys.exit(0)
raise SystemExit("missing MCP response id 64")
PY
send_mcp '{"jsonrpc":"2.0","id":65,"method":"tools/call","params":{"name":"knowledge_purge","arguments":{"confirm":true}}}'
wait_mcp_id 65
python - "$DATA/mcp.out" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as handle:
    for line in handle:
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        if obj.get("id") == 65:
            result = obj["result"]
            assert not result.get("isError"), result
            data = json.loads(result["content"][0]["text"])
            assert data["dry_run"] is False, data
            assert "kb-mcp-s30-2" in data["deleted_ids"], data
            assert data["deleted_count"] == len(data["deleted_ids"]), data
            print("mcp knowledge_purge all delete ok:", data["deleted_count"])
            sys.exit(0)
raise SystemExit("missing MCP response id 65")
PY
send_mcp '{"jsonrpc":"2.0","id":66,"method":"tools/call","params":{"name":"knowledge_list","arguments":{}}}'
wait_mcp_id 66
python - "$DATA/mcp.out" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as handle:
    for line in handle:
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            continue
        if obj.get("id") == 66:
            result = obj["result"]
            assert not result.get("isError"), result
            data = json.loads(result["content"][0]["text"])
            assert data == [], data
            print("mcp knowledge_purge cleanup ok")
            sys.exit(0)
raise SystemExit("missing MCP response id 66")
PY

exec 3>&-
wait "$MCP_PID" || true
MCP_PID=""
if grep -v '^{' "$DATA/mcp.out" | grep -q '.'; then
  echo "MCP stdout contains non-JSON lines" >&2
  cat "$DATA/mcp.out" >&2
  exit 1
fi

# Composition mining (0.3.4): read-only analytics over saved pipelines.
echo "==> composition mining (0.3.4)"
for name in e2e-mine-a e2e-mine-b; do
  cat >"$DATA/$name.json" <<EOF
{
  "schema_version": "1.0",
  "id": "$name",
  "name": "E2E Mining $name",
  "description": "",
  "steps": [
    {
      "id": "wc",
      "operator_ref": {"id": "python.word_count"},
      "params": {},
      "inputs": [{"name": "raw_text"}],
      "outputs": [{"name": "wc.json"}]
    },
    {
      "id": "count",
      "operator_ref": {"id": "text.length"},
      "params": {"text": ["StringValue", "hello"]},
      "inputs": [{"name": "wc.json"}],
      "outputs": [{"name": "stats"}]
    }
  ],
  "edges": [{"from_step": "wc", "to_step": "count"}]
}
EOF
done
for name in e2e-mine-a e2e-mine-b; do
  if ! "$CLI" --server "$BASE" pipeline save --file "$DATA/$name.json" --json >"$DATA/$name-save.out" 2>&1; then
    echo "mining pipeline save $name failed" >&2
    cat "$DATA/$name-save.out" >&2
    exit 1
  fi
done
if ! "$CLI" --server "$BASE" analytics compositions --min-support 2 --json >"$DATA/mine1.json" 2>&1; then
  echo "analytics compositions failed" >&2
  cat "$DATA/mine1.json" >&2
  exit 1
fi
"$CLI" --server "$BASE" analytics compositions --min-support 2 --json >"$DATA/mine2.json"
cmp "$DATA/mine1.json" "$DATA/mine2.json"
python - "$DATA/mine1.json" <<'PY'
import json, sys
payload = json.load(open(sys.argv[1], encoding="utf-8"))
assert payload["ok"], payload
report = payload["data"]
assert report["min_support"] == 2, report
match = [
    r
    for r in report["recommendations"]
    if r["operators"] == ["python.word_count", "text.length"]
]
assert match, report
rec = match[0]
assert rec["support"] >= 2, rec
assert "e2e-mine-a" in rec["pipeline_ids"], rec
assert "e2e-mine-b" in rec["pipeline_ids"], rec
assert report["truncated"] is False, report
print("mining ok:", rec["operators"], rec["support"], rec["pipeline_ids"])
PY
"$CLI" --server "$BASE" analytics compositions --min-support 999 --json >"$DATA/mine-empty.json"
python - "$DATA/mine-empty.json" <<'PY'
import json, sys
payload = json.load(open(sys.argv[1], encoding="utf-8"))
assert payload["ok"], payload
report = payload["data"]
assert report["total_patterns"] == 0, report
assert report["recommendations"] == [], report
assert report["truncated"] is False, report
print("empty mining ok")
PY
"$CLI" --server "$BASE" analytics compositions --min-support 2 --max-results 200 >"$DATA/mine-human.txt"
grep -Fq 'pipelines:' "$DATA/mine-human.txt"
grep -Fq 'python.word_count -> text.length' "$DATA/mine-human.txt"
grep -Fq '[support=' "$DATA/mine-human.txt"
python - "$BASE" <<'PY'
import sys, urllib.error, urllib.request
base = sys.argv[1]
req = urllib.request.Request(
    base + "/api/v1/analytics/compositions",
    data=b"{}",
    method="POST",
    headers={"Content-Type": "application/json"},
)
try:
    urllib.request.urlopen(req, timeout=30)
    raise SystemExit("expected 405 for POST analytics compositions")
except urllib.error.HTTPError as err:
    assert err.code == 405, err.code
    body = err.read().decode("utf-8")
    assert "METHOD_NOT_ALLOWED" in body, body
print("analytics POST rejected with 405")
PY

# Remote worker loopback (0.3.5): protocol skeleton over 127.0.0.1.
echo "==> remote worker loopback (0.3.5)"
python examples/remote_worker/loopback_worker.py --server "$BASE" --worker-id loopback-1 --once >"$DATA/loopback-idle.json"
python - "$DATA/loopback-idle.json" <<'PY'
import json, sys
summary = json.load(open(sys.argv[1], encoding="utf-8"))
assert summary["worker_id"] == "loopback-1", summary
assert summary["register_status"] == 201, summary
assert summary["heartbeats"] == 1, summary
assert summary["processed"] == 0, summary
assert summary["outcomes"] == [], summary
print("loopback idle registered:", summary["register_status"])
PY
"$CLI" --server "$BASE" worker get loopback-1 | grep -q "status=active"
python - "$BASE" <<'PY'
import json, sys, urllib.request
base = sys.argv[1]
payload = {
    "id": "loopback-echo-1",
    "worker_id": "loopback-1",
    "kind": "echo",
    "payload": "hello loopback",
}
req = urllib.request.Request(
    base + "/api/v1/remote-tasks",
    data=json.dumps(payload).encode("utf-8"),
    method="POST",
    headers={"Content-Type": "application/json"},
)
with urllib.request.urlopen(req, timeout=30) as response:
    assert response.status == 201, response.status
    body = json.loads(response.read().decode("utf-8"))
assert body["ok"], body
assert body["data"]["status"] == "Pending", body
print("remote task dispatched:", body["data"]["id"])
PY
python examples/remote_worker/loopback_worker.py --server "$BASE" --worker-id loopback-1 --once >"$DATA/loopback-echo.json"
python - "$DATA/loopback-echo.json" "$BASE" <<'PY'
import json, sys, urllib.error, urllib.request
summary = json.load(open(sys.argv[1], encoding="utf-8"))
base = sys.argv[2]
assert summary["register_status"] == 409, summary
assert summary["heartbeats"] == 1, summary
assert summary["processed"] == 1, summary
outcome = summary["outcomes"][0]
assert outcome["task_id"] == "loopback-echo-1", outcome
assert outcome["status"] == "Succeeded", outcome
assert outcome["result"] == "hello loopback", outcome
with urllib.request.urlopen(
    base + "/api/v1/remote-tasks/loopback-echo-1", timeout=30
) as response:
    task = json.loads(response.read().decode("utf-8"))["data"]
assert task["status"] == "Succeeded", task
assert task["attempts"] == 1, task
assert task["result"] == "hello loopback", task
assert task.get("error") is None, task
with urllib.request.urlopen(
    base + "/api/v1/workers/loopback-1", timeout=30
) as response:
    worker = json.loads(response.read().decode("utf-8"))["data"]
assert worker["status"] == "Active", worker

def expect_error(method, path, payload, expected_status, expected_code):
    data = payload
    if isinstance(payload, dict):
        data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        base + path,
        data=data,
        method=method,
        headers={"Content-Type": "application/json"} if isinstance(payload, dict) else {},
    )
    try:
        urllib.request.urlopen(req, timeout=30)
        raise AssertionError(f"expected {expected_status} for {method} {path}")
    except urllib.error.HTTPError as err:
        assert err.code == expected_status, (method, path, err.code)
        body = err.read().decode("utf-8")
        assert expected_code in body, body

expect_error(
    "POST",
    "/api/v1/remote-tasks",
    {
        "id": "loopback-echo-1",
        "worker_id": "loopback-1",
        "kind": "echo",
        "payload": "dup",
    },
    409,
    "CONFLICT",
)
expect_error(
    "POST",
    "/api/v1/remote-tasks/loopback-echo-1/complete",
    {"worker_id": "loopback-1", "result": "late"},
    409,
    "CONFLICT",
)
expect_error(
    "POST",
    "/api/v1/remote-tasks",
    {"id": "ghost-task", "worker_id": "missing-loopback", "kind": "echo"},
    404,
    "NOT_FOUND",
)
print("loopback echo ok:", task["id"], task["result"])
PY
python - "$BASE" <<'PY'
import json, sys, urllib.request
base = sys.argv[1]
payload = {
    "id": "loopback-unknown-1",
    "worker_id": "loopback-1",
    "kind": "unsupported.kind",
    "payload": "ignored",
}
req = urllib.request.Request(
    base + "/api/v1/remote-tasks",
    data=json.dumps(payload).encode("utf-8"),
    method="POST",
    headers={"Content-Type": "application/json"},
)
with urllib.request.urlopen(req, timeout=30) as response:
    assert response.status == 201, response.status
print("unsupported task dispatched")
PY
python examples/remote_worker/loopback_worker.py --server "$BASE" --worker-id loopback-1 --once >"$DATA/loopback-fail.json"
python - "$DATA/loopback-fail.json" "$BASE" <<'PY'
import json, sys, urllib.request
summary = json.load(open(sys.argv[1], encoding="utf-8"))
base = sys.argv[2]
assert summary["processed"] == 1, summary
outcome = summary["outcomes"][0]
assert outcome["task_id"] == "loopback-unknown-1", outcome
assert outcome["status"] == "Failed", outcome
assert "unsupported task kind" in outcome["error"], outcome
with urllib.request.urlopen(
    base + "/api/v1/remote-tasks/loopback-unknown-1", timeout=30
) as response:
    task = json.loads(response.read().decode("utf-8"))["data"]
assert task["status"] == "Failed", task
assert task.get("result") is None, task
assert "unsupported task kind" in task["error"], task
print("loopback unsupported kind failed cleanly:", task["error"])
PY
python examples/remote_worker/loopback_worker.py --server "$BASE" --worker-id loopback-1 --once >"$DATA/loopback-drained.json"
python - "$DATA/loopback-drained.json" <<'PY'
import json, sys
summary = json.load(open(sys.argv[1], encoding="utf-8"))
assert summary["processed"] == 0, summary
assert summary["outcomes"] == [], summary
print("loopback queue drained")
PY

echo "==> remote task leases and cancel (0.4.0)"
python examples/remote_worker/loopback_worker.py --server "$BASE" --worker-id lease-worker-1 --once >"$DATA/lease-worker-register.json"
python - "$BASE" <<'PY'
import json, sys, time, urllib.error, urllib.request

base = sys.argv[1]
worker_id = "lease-worker-1"

def call(method, path, payload=None, expected=200):
    data = None
    headers = {}
    if payload is not None:
        data = json.dumps(payload).encode("utf-8")
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(
        base + path, data=data, method=method, headers=headers
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as response:
            body = json.loads(response.read().decode("utf-8"))
            assert response.status == expected, (method, path, response.status, body)
            return body
    except urllib.error.HTTPError as err:
        body = err.read().decode("utf-8")
        assert err.code == expected, (method, path, err.code, body)
        return json.loads(body)

created = call(
    "POST",
    "/api/v1/remote-tasks",
    {
        "id": "lease-retry",
        "worker_id": worker_id,
        "kind": "echo",
        "payload": "retry-me",
        "lease_ms": 5000,
        "max_attempts": 2,
    },
    201,
)["data"]
assert created["lease_ms"] == 5000 and created["max_attempts"] == 2, created
assert created.get("lease_expires_at") is None, created
claimed = call(
    "POST", f"/api/v1/workers/{worker_id}/tasks/claim", {}
)["data"]
assert claimed["id"] == "lease-retry", claimed
assert claimed["status"] == "Running" and claimed["attempts"] == 1, claimed
assert claimed.get("lease_expires_at") is not None, claimed
time.sleep(5.2)
late = call(
    "POST",
    "/api/v1/remote-tasks/lease-retry/complete",
    {"worker_id": worker_id, "result": "late"},
    409,
)
assert late["error"]["code"] == "CONFLICT", late
late_renew = call(
    "POST",
    "/api/v1/remote-tasks/lease-retry/renew",
    {"worker_id": worker_id},
    409,
)
assert late_renew["error"]["code"] == "CONFLICT", late_renew
reclaim = call("POST", "/api/v1/remote-tasks/reclaim", {})["data"]
assert reclaim["requeued"] == 1 and reclaim["failed"] == 0, reclaim
assert reclaim["reclaimed"][0]["id"] == "lease-retry", reclaim
assert reclaim["reclaimed"][0]["status"] == "Pending", reclaim
second = call(
    "POST", f"/api/v1/workers/{worker_id}/tasks/claim", {}
)["data"]
assert second["id"] == "lease-retry" and second["attempts"] == 2, second
done = call(
    "POST",
    "/api/v1/remote-tasks/lease-retry/complete",
    {"worker_id": worker_id, "result": "retried"},
)["data"]
assert done["status"] == "Succeeded" and done["result"] == "retried", done
print("lease retry ok:", done["id"], done["attempts"])

call(
    "POST",
    "/api/v1/remote-tasks",
    {
        "id": "lease-fail",
        "worker_id": worker_id,
        "kind": "echo",
        "lease_ms": 200,
        "max_attempts": 1,
    },
    201,
)
failed_claim = call(
    "POST", f"/api/v1/workers/{worker_id}/tasks/claim", {}
)["data"]
assert failed_claim["id"] == "lease-fail", failed_claim
time.sleep(0.3)
failed_reclaim = call("POST", "/api/v1/remote-tasks/reclaim", {})["data"]
assert failed_reclaim["requeued"] == 0 and failed_reclaim["failed"] == 1, failed_reclaim
failed_task = failed_reclaim["reclaimed"][0]
assert failed_task["status"] == "Failed", failed_task
assert failed_task["error"] == "remote task lease expired after 1 attempt(s)", failed_task
print("lease exhausted ok:", failed_task["error"])

call(
    "POST",
    "/api/v1/remote-tasks",
    {
        "id": "lease-renew",
        "worker_id": worker_id,
        "kind": "echo",
        "lease_ms": 5000,
        "max_attempts": 1,
    },
    201,
)
renew_claim = call(
    "POST", f"/api/v1/workers/{worker_id}/tasks/claim", {}
)["data"]
old_expiry = int(renew_claim["lease_expires_at"])
time.sleep(0.02)
renewed = call(
    "POST",
    "/api/v1/remote-tasks/lease-renew/renew",
    {"worker_id": worker_id},
)["data"]
assert int(renewed["lease_expires_at"]) > old_expiry, (renew_claim, renewed)
renew_done = call(
    "POST",
    "/api/v1/remote-tasks/lease-renew/complete",
    {"worker_id": worker_id, "result": "renewed"},
)["data"]
assert renew_done["status"] == "Succeeded", renew_done
print("lease renew ok:", renew_done["id"])

call(
    "POST",
    "/api/v1/remote-tasks",
    {"id": "cancel-pending", "worker_id": worker_id, "kind": "echo"},
    201,
)
cancelled = call(
    "POST",
    "/api/v1/remote-tasks/cancel-pending/cancel",
    {"reason": "no longer needed"},
)["data"]
assert cancelled["status"] == "Cancelled", cancelled
assert cancelled["cancel_reason"] == "no longer needed", cancelled
assert cancelled.get("lease_expires_at") is None, cancelled
again = call(
    "POST",
    "/api/v1/remote-tasks/cancel-pending/cancel",
    {"reason": "again"},
    409,
)
assert again["error"]["code"] == "CONFLICT", again
call(
    "POST",
    "/api/v1/remote-tasks",
    {
        "id": "cancel-running",
        "worker_id": worker_id,
        "kind": "echo",
        "lease_ms": 2000,
    },
    201,
)
call("POST", f"/api/v1/workers/{worker_id}/tasks/claim", {})
cancelled_running = call(
    "POST",
    "/api/v1/remote-tasks/cancel-running/cancel",
    {"reason": "stop"},
)["data"]
assert cancelled_running["status"] == "Cancelled", cancelled_running
late_cancel_complete = call(
    "POST",
    "/api/v1/remote-tasks/cancel-running/complete",
    {"worker_id": worker_id, "result": "late"},
    409,
)
assert late_cancel_complete["error"]["code"] == "CONFLICT", late_cancel_complete
print("cancel ok:", cancelled["id"], cancelled_running["id"])
PY

echo "==> deleting saved pipeline"
"$CLI" --server "$BASE" pipeline delete pipeline-e2e-slow --json >/dev/null
set +e
"$CLI" --server "$BASE" --json pipeline get pipeline-e2e-slow >"$DATA/deleted.json" 2>"$DATA/deleted.err"
CODE=$?
set -e
[ "$CODE" -eq 1 ] || { echo "expected exit 1 for deleted pipeline, got $CODE" >&2; exit 1; }
grep -q "NOT_FOUND" "$DATA/deleted.json"

echo "e2e completed successfully"
