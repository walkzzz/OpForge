#!/usr/bin/env sh
# opforge 本地质量脚本（Linux / macOS / Git Bash）
# 用法：
#   sh scripts/quality.sh <task> [options]
# 任务：check | test-fast | test | verify | complexity | coverage | diff-coverage |
#       mutation | quality | gate | all | build-frontend | run-backend | help

set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
cd "$ROOT"

TASK="${1:-gate}"
if [ $# -gt 0 ]; then
  shift
fi

MAX_COMPLEXITY=15
MAX_MUTANTS=20
MIN_SCORE=80
LIST_MUTANTS=0
DETAILED_COVERAGE=0

show_usage() {
  cat <<'EOF'
opforge 本地质量脚本

用法：
  sh scripts/quality.sh <task> [options]

任务：
  check            moon check --deny-warn --target all
  test-fast        check + native 测试（快速内环）
  test             check + native/wasm/wasm-gc 测试；检测到 node 时再跑 js
  verify           check + 测试
  complexity       圈复杂度门禁（默认阈值 15）
  coverage         覆盖率摘要（加 --detailed 输出逐行明细）
  diff-coverage    变更行覆盖率门禁 cΔ（默认 base origin/main，阈值 80%）
  mutation         变异测试（默认抽样 20 个，最低得分 80）
  quality          complexity + coverage
  gate             verify + complexity + coverage
  all              gate + mutation（较慢）
  build-frontend   构建前端 JS
  run-backend      启动后端（127.0.0.1:8080，可用 OPFORGE_ADDR 覆盖）
  help             显示本帮助

选项：
  --max N            圈复杂度阈值（默认 15）
  --max-mutants N    变异测试抽样数量（默认 20）
  --min-score N      变异测试最低得分百分比（默认 80）
  --list             仅列出变异候选，不执行测试
  --detailed         覆盖率输出逐行明细（默认 summary）
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --max)
      [ $# -ge 2 ] || { echo "[quality] --max 需要参数" >&2; exit 2; }
      MAX_COMPLEXITY="$2"
      shift 2
      ;;
    --max-mutants)
      [ $# -ge 2 ] || { echo "[quality] --max-mutants 需要参数" >&2; exit 2; }
      MAX_MUTANTS="$2"
      shift 2
      ;;
    --min-score)
      [ $# -ge 2 ] || { echo "[quality] --min-score 需要参数" >&2; exit 2; }
      MIN_SCORE="$2"
      shift 2
      ;;
    --list)
      LIST_MUTANTS=1
      shift
      ;;
    --detailed)
      DETAILED_COVERAGE=1
      shift
      ;;
    -h|--help)
      TASK="help"
      shift
      ;;
    *)
      echo "[quality] 未知参数：$1" >&2
      show_usage >&2
      exit 2
      ;;
  esac
done

if ! command -v moon >/dev/null 2>&1; then
  echo "[quality] 未找到 moon 命令，请先安装 MoonBit 工具链并加入 PATH。" >&2
  exit 1
fi

run_moon() {
  echo "[quality] moon $*" >&2
  moon "$@"
}

invoke_check() {
  run_moon check --deny-warn --target all
}

invoke_tests() {
  run_moon test --deny-warn --target native
  run_moon test --deny-warn --target wasm
  run_moon test --deny-warn --target wasm-gc
  if command -v node >/dev/null 2>&1; then
    run_moon test --deny-warn --target js
  else
    echo "[quality] 未检测到 node，已跳过 JS target 测试；安装 Node.js 后可运行 moon test --deny-warn --target js（CI 已配置 Node 20）。" >&2
  fi
}

invoke_complexity() {
  run_moon run tools/quality --target native -- complexity --max "$MAX_COMPLEXITY"
}

invoke_coverage() {
  if [ "$DETAILED_COVERAGE" -eq 1 ]; then
    run_moon coverage analyze
  else
    run_moon coverage analyze -- -f summary
  fi
}

invoke_diff_coverage() {
  sh scripts/diff-coverage-gate.sh
}

invoke_mutation() {
  if [ "$LIST_MUTANTS" -eq 1 ]; then
    run_moon run tools/quality --target native -- mutation --list --max-mutants "$MAX_MUTANTS"
  else
    run_moon run tools/quality --target native -- mutation --max-mutants "$MAX_MUTANTS" --min-score "$MIN_SCORE"
  fi
}

invoke_verify() {
  invoke_check
  invoke_tests
}

invoke_gate() {
  invoke_verify
  invoke_complexity
  invoke_coverage
}

case "$TASK" in
  help)
    show_usage
    ;;
  check)
    invoke_check
    ;;
  test-fast)
    invoke_check
    run_moon test --deny-warn --target native
    ;;
  test)
    invoke_tests
    ;;
  verify)
    invoke_verify
    ;;
  complexity)
    invoke_complexity
    ;;
  mutation)
    invoke_mutation
    ;;
  coverage)
    invoke_coverage
    ;;
  diff-coverage)
    invoke_diff_coverage
    ;;
  quality)
    invoke_complexity
    invoke_coverage
    ;;
  gate)
    invoke_gate
    ;;
  all)
    invoke_gate
    invoke_mutation
    ;;
  build-frontend)
    run_moon build frontend --target js
    ;;
  run-backend)
    run_moon run backend --target native
    ;;
  *)
    echo "[quality] 未知任务：$TASK" >&2
    show_usage >&2
    exit 2
    ;;
esac
