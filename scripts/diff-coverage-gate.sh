#!/bin/sh
# Diff coverage gate (cDelta): 变更行覆盖率门禁（测试系统理论 §6.1/§11.1）。
# 复用 moon coverage 逐行 trace，生成 coveralls JSON 后交给 Python 计算。
# 用法：sh scripts/diff-coverage-gate.sh [--base REF] [--head REF] [--threshold N] [--self-test]
#   --base       比较基线（默认 origin/main，缺失回退 HEAD~1）
#   --head       比较目标（默认 HEAD；WORKTREE 表示含未提交改动）
#   --threshold  最低变更覆盖率百分比（默认 80）
#   --self-test  仅运行内建夹具自证（不依赖 moon/git）
set -eu
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
cd "$ROOT"

BASE="origin/main"
HEAD_REF="HEAD"
THRESHOLD=80
SELF_TEST=0
while [ $# -gt 0 ]; do
  case "$1" in
    --base) [ $# -ge 2 ] || { echo "--base needs a value" >&2; exit 2; }; BASE="$2"; shift 2;;
    --base=*) BASE="${1#--base=}"; shift;;
    --head) [ $# -ge 2 ] || { echo "--head needs a value" >&2; exit 2; }; HEAD_REF="$2"; shift 2;;
    --head=*) HEAD_REF="${1#--head=}"; shift;;
    --threshold) [ $# -ge 2 ] || { echo "--threshold needs a value" >&2; exit 2; }; THRESHOLD="$2"; shift 2;;
    --threshold=*) THRESHOLD="${1#--threshold=}"; shift;;
    --self-test) SELF_TEST=1; shift;;
    *) echo "unknown arg: $1" >&2; exit 2;;
  esac
done

# Python 解释器探测（CI ubuntu 仅有 python3）。
if command -v python >/dev/null 2>&1; then
  PY=python
elif command -v python3 >/dev/null 2>&1; then
  PY=python3
else
  echo "ERROR: python/python3 not found" >&2; exit 2
fi

if [ "$SELF_TEST" -eq 1 ]; then
  exec "$PY" scripts/diff-coverage-gate.py --self-test
fi

command -v moon >/dev/null 2>&1 || { echo "ERROR: moon not found" >&2; exit 2; }

mkdir -p .csiv
COV_JSON=".csiv/cov-coveralls.json"
# 确保覆盖率 trace 存在（与 coverage-gate.sh 同一采集入口）。
moon coverage analyze >/dev/null 2>&1 || true
echo "== moon coverage report -f coveralls =="
moon coverage report -f coveralls -o "$COV_JSON" >/dev/null 2>&1 \
  || { echo "ERROR: moon coverage report failed (run native tests with coverage first)" >&2; exit 2; }

exec "$PY" scripts/diff-coverage-gate.py \
  --repo "$ROOT" --base "$BASE" --head "$HEAD_REF" \
  --threshold "$THRESHOLD" --coverage-json "$COV_JSON"