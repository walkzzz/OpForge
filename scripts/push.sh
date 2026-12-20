#!/usr/bin/env sh
# opforge 本地推送脚本（Linux / macOS / Git Bash）
# 用法：
#   sh scripts/push.sh [--dry-run] [--allow-dirty] [--remote origin] [--branch main]

set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
cd "$ROOT"

REMOTE="origin"
BRANCH="main"
DRY_RUN=0
ALLOW_DIRTY=0

show_usage() {
  cat <<'EOF'
opforge 推送脚本

用法：
  sh scripts/push.sh [options]

选项：
  --dry-run              只预览将要推送的引用，不实际推送
  --allow-dirty          允许工作区存在未提交改动（不建议）
  --remote <name>        远端名（默认 origin）
  --branch <name>        分支名（默认 main）
  -h, --help             显示帮助

脚本行为：
  1. 校验 git、仓库、当前分支与远端；
  2. 若工作区有未提交改动则中止（除非 --allow-dirty）；
  3. git fetch 后检查是否落后远端（落后则中止，避免覆盖他人提交）；
  4. git push <remote> <branch> --tags 一次性推送提交与全部标签；
  5. 打印推送后的状态、最近提交与远端引用。
EOF
}

fail() {
  echo "[push] $*" >&2
  exit 1
}

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --allow-dirty)
      ALLOW_DIRTY=1
      shift
      ;;
    --remote)
      [ $# -ge 2 ] || fail "--remote 需要参数"
      REMOTE="$2"
      shift 2
      ;;
    --branch)
      [ $# -ge 2 ] || fail "--branch 需要参数"
      BRANCH="$2"
      shift 2
      ;;
    -h|--help)
      show_usage
      exit 0
      ;;
    *)
      echo "[push] 未知参数：$1" >&2
      show_usage >&2
      exit 2
      ;;
  esac
done

command -v git >/dev/null 2>&1 || fail "未找到 git 命令，请先安装 Git 并加入 PATH。"
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || fail "当前目录不是 Git 仓库：$ROOT"

CURRENT_BRANCH=$(git rev-parse --abbrev-ref HEAD)
if [ "$CURRENT_BRANCH" != "$BRANCH" ]; then
  fail "当前分支是 '$CURRENT_BRANCH'，不是目标分支 '$BRANCH'；请先切换分支或使用 --branch $CURRENT_BRANCH。"
fi

REMOTE_URL=$(git remote get-url "$REMOTE" 2>/dev/null || true)
[ -n "$REMOTE_URL" ] || fail "未找到远端 '$REMOTE'；请先配置 git remote。"
echo "[push] 仓库：$ROOT"
echo "[push] 远端：$REMOTE ($REMOTE_URL)"
echo "[push] 分支：$BRANCH"

DIRTY=$(git status --porcelain)
if [ -n "$DIRTY" ]; then
  echo "[push] 工作区存在未提交改动：" >&2
  echo "$DIRTY" >&2
  if [ "$ALLOW_DIRTY" -eq 0 ]; then
    fail "请先提交/清理改动，或显式传入 --allow-dirty（风险自负）。"
  fi
  echo "[push] 已启用 --allow-dirty，继续（未提交改动不会被推送）。" >&2
fi

if ! git fetch "$REMOTE"; then
  echo "[push] fetch 失败：请检查网络、远端地址或 GitHub 认证（gh auth status / gh auth login）。

" >&2
  exit 1
fi

AHEAD=0
BEHIND=0
if git rev-parse --verify --quiet "$REMOTE/$BRANCH" >/dev/null 2>&1; then
  AHEAD=$(git rev-list --count "$REMOTE/$BRANCH..HEAD")
  BEHIND=$(git rev-list --count "HEAD..$REMOTE/$BRANCH")
else
  AHEAD=$(git rev-list --count HEAD)
  echo "[push] 远端尚无分支 '$BRANCH'（将创建新分支）。" >&2
fi
echo "[push] 待推送提交：$AHEAD 个；落后远端：$BEHIND 个"
if [ "$BEHIND" -gt 0 ]; then
  fail "本地落后远端 $BEHIND 个提交，请先执行 git pull --rebase $REMOTE $BRANCH 后再推送，避免覆盖远端提交。"
fi

TAGS=$(git tag --list)
if [ -n "$TAGS" ]; then
  echo "[push] 本地标签："
  echo "$TAGS"
else
  echo "[push] 本地没有标签。"
fi

if [ "$DRY_RUN" -eq 1 ]; then
  if ! git push --dry-run "$REMOTE" "$BRANCH" --tags; then
    fail "dry-run 预览失败：请检查认证与网络。"
  fi
  echo "[push] dry-run 完成，未实际推送。"
  exit 0
fi

if ! git push "$REMOTE" "$BRANCH" --tags; then
  echo "[push] 推送失败：请检查 GitHub 认证（gh auth status / gh auth login）、网络，或先 git pull --rebase。" >&2
  exit 1
fi

echo "[push] 推送成功。"
git status --short --branch
echo "[push] 最近提交："
git log --oneline -5
REMOTE_HEAD=$(git ls-remote --heads "$REMOTE" "$BRANCH" || true)
if [ -n "$REMOTE_HEAD" ]; then
  echo "[push] 远端分支：$REMOTE_HEAD"
fi
REMOTE_TAGS=$(git ls-remote --tags "$REMOTE" || true)
if [ -n "$REMOTE_TAGS" ]; then
  echo "[push] 远端标签："
  echo "$REMOTE_TAGS"
fi
