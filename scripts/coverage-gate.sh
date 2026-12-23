#!/bin/sh
# Coverage gate: enforce a minimum line-coverage % on business packages.
# tools/* (developer-only harnesses without unit tests) are excluded.
# Usage: scripts/coverage-gate.sh [--min PERCENT]   (default 80)
set -eu
MIN=80
while [ $# -gt 0 ]; do
  case "$1" in
    --min) [ $# -ge 2 ] || { echo "--min needs a value" >&2; exit 2; }; MIN="$2"; shift 2;;
    --min=*) MIN="${1#--min=}"; shift;;
    *) echo "unknown arg: $1" >&2; exit 2;;
  esac
done
echo "== moon coverage analyze =="
moon coverage analyze >/dev/null 2>&1 || { echo "ERROR: moon coverage analyze failed" >&2; exit 2; }
REPORT="$(moon coverage report -f summary 2>/dev/null || true)"
[ -n "$REPORT" ] || { echo "ERROR: empty coverage report" >&2; exit 2; }
echo "== business coverage (tools/* excluded) =="
printf '%s\n' "$REPORT" | awk -v min="$MIN" '
{
  line=$0
  if (line !~ /^[^:]+:[ ]*[0-9]+\/[0-9]+$/) next
  idx=index(line, ": ")
  path=substr(line,1,idx-1)
  ratio=substr(line, idx+2)
  if (path=="Total") next
  if (path ~ /^tools\//) next
  split(ratio, ct, "/")
  bc+=ct[1]+0; bt+=ct[2]+0
}
END {
  if (bt==0) { print "no business lines"; exit 2 }
  pct=bc*100.0/bt
  printf "business covered=%d total=%d => %.2f%% (floor %d%%)\n", bc, bt, pct, min
  if (pct+0.0 < min+0.0) { print "COVERAGE GATE: FAIL"; exit 1 } else { print "COVERAGE GATE: PASS" }
}'
