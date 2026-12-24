#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""OpForge 变更覆盖率门禁（cΔ，测试系统理论 §6.1/§11.1 最实用领先指标）。

数据源：`moon coverage report -f coveralls` 的逐行覆盖 JSON。
  source_files[].coverage[L-1]：null=非可执行行，0=未覆盖可执行行，>=1=已覆盖。
变更行：`git diff --unified=0 <base> <head>` 的新侧行号（新增/修改，删除不计）。
  --head WORKTREE 额外纳入未跟踪的产品 .mbt 新文件（git add -N intent-to-add，
  计算后 git reset 还原 index；已 stage 内容与 worktree 不受影响）。
cΔ = 已覆盖的可执行变更行 / 可执行变更行总数。

排除：tools/*、测试文件（*_test.mbt/*_wbtest.mbt）、.mbti、入口适配 main.mbt
（mcp/main、backend/main、cmd/main 的 main.mbt 为 0 覆盖进程入口，非业务逻辑）。

用法：
  python scripts/diff-coverage-gate.py --base origin/main --head HEAD --threshold 80
  python scripts/diff-coverage-gate.py --coverage-json cov.json --base v0.2.3 --head HEAD
  python scripts/diff-coverage-gate.py --self-test
退出码：0 通过（含无可执行变更）；1 低于阈值；2 运行错误。
"""
import argparse
import json
import os
import re
import subprocess
import sys

HUNK_RE = re.compile(r"^@@ -\d+(?:,\d+)? \+(\d+)(?:,(\d+))? @@")
ENTRY_ADAPTERS = {
    "mcp/main/main.mbt",
    "backend/main/main.mbt",
    "cmd/main/main.mbt",
}


def norm(path):
    return path.replace("\\", "/").lstrip("./").strip()


def is_product_mbt(path):
    p = norm(path)
    if not p.endswith(".mbt"):
        return False
    if p.startswith("tools/"):
        return False
    base = p.rsplit("/", 1)[-1]
    if base.endswith("_test.mbt") or base.endswith("_wbtest.mbt"):
        return False
    if p in ENTRY_ADAPTERS:
        return False
    return True


def parse_changed_lines(diff_text):
    """从 unified=0 diff 解析 {归一化路径: set(新侧变更行号)}。"""
    changed = {}
    cur = None
    for line in diff_text.splitlines():
        if line.startswith("+++ "):
            target = line[4:].strip()
            if target == "/dev/null":
                cur = None
            else:
                if target.startswith("b/"):
                    target = target[2:]
                cur = norm(target)
                changed.setdefault(cur, set())
        elif line.startswith("@@") and cur is not None:
            m = HUNK_RE.match(line)
            if m:
                start = int(m.group(1))
                count = int(m.group(2)) if m.group(2) is not None else 1
                if count > 0:
                    changed[cur].update(range(start, start + count))
    return {k: v for k, v in changed.items() if v}


def load_coveralls(path):
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    out = {}
    for sf in data.get("source_files", []):
        out[norm(sf.get("name", ""))] = sf.get("coverage", [])
    return out


def compute(changed, coveralls):
    """返回 (stats, per_file)。stats: executable/covered/score/files_changed/files_scored。"""
    per_file = []
    executable = 0
    covered = 0
    files_changed = 0
    files_scored = 0
    for path in sorted(changed):
        if not is_product_mbt(path):
            continue
        files_changed += 1
        cov = coveralls.get(path)
        if cov is None:
            per_file.append((path, 0, 0, "not-instrumented"))
            continue
        f_exec = 0
        f_cov = 0
        for ln in sorted(changed[path]):
            idx = ln - 1
            if 0 <= idx < len(cov):
                val = cov[idx]
                if val is not None:
                    f_exec += 1
                    if isinstance(val, (int, float)) and val > 0:
                        f_cov += 1
        if f_exec > 0:
            files_scored += 1
        executable += f_exec
        covered += f_cov
        per_file.append((path, f_exec, f_cov, "ok"))
    score = (covered / executable * 100.0) if executable else 100.0
    stats = {
        "executable": executable,
        "covered": covered,
        "score": score,
        "files_changed": files_changed,
        "files_scored": files_scored,
    }
    return stats, per_file


def git_diff(base, head, repo):
    if head == "WORKTREE":
        cmd = ["git", "diff", "--unified=0", base]
    else:
        cmd = ["git", "diff", "--unified=0", base, head]
    r = subprocess.run(cmd, cwd=repo, capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError("git diff failed: " + r.stderr.strip())
    return r.stdout


def untracked_product_files(repo):
    """未跟踪的产品 .mbt 文件（git diff 默认不可见，WORKTREE 模式需纳入）。"""
    r = subprocess.run(
        ["git", "ls-files", "--others", "--exclude-standard"],
        cwd=repo, capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError("git ls-files failed: " + r.stderr.strip())
    return [norm(p) for p in r.stdout.splitlines()
            if p.strip() and is_product_mbt(p)]


def intent_to_add(repo, paths):
    if not paths:
        return
    r = subprocess.run(["git", "add", "-N", "--"] + paths, cwd=repo,
                       capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError("git add -N failed: " + r.stderr.strip())


def undo_intent_to_add(repo, paths):
    """仅移除本次 add -N 的 index 占位；worktree 与已 stage 内容不受影响。"""
    if not paths:
        return
    r = subprocess.run(["git", "reset", "-q", "--"] + paths, cwd=repo,
                       capture_output=True, text=True)
    if r.returncode != 0:
        print("WARNING: failed to restore intent-to-add index entries: %s"
              % r.stderr.strip())


def self_test():
    """内建夹具自证计算正确性（不依赖 moon/git）。"""
    cov = {
        "runtime/a.mbt": [None, 1, 0, None, 5, 0],  # 行2覆盖,行3未覆盖,行5覆盖,行6未覆盖
        "runtime/b.mbt": [None, None, 0],            # 行3未覆盖
    }
    # 变更：a 行2(覆盖),3(未覆盖),1(非可执行),5(覆盖)；b 行3(未覆盖),2(非可执行)
    changed = {
        "runtime/a.mbt": {1, 2, 3, 5},
        "runtime/b.mbt": {2, 3},
        "tools/x.mbt": {1, 2},          # 排除
        "runtime/a_test.mbt": {1, 2},   # 排除
        "runtime/missing.mbt": {1},     # 不在 coveralls -> 跳过
        "mcp/main/main.mbt": {1},       # 入口排除
    }
    stats, per_file = compute(changed, cov)
    # 可执行变更：a 行2,3,5 =3（行1非可执行）；b 行3=1（行2非可执行）=> 4
    # 已覆盖：a 行2,5=2；b 行3=0 => 2
    assert stats["executable"] == 4, stats
    assert stats["covered"] == 2, stats
    assert abs(stats["score"] - 50.0) < 1e-9, stats
    assert stats["files_changed"] == 3, stats  # a,b,missing（tools/test/entry 排除）
    assert stats["files_scored"] == 2, stats
    # 阈值判定
    assert (stats["score"] >= 80) is False
    assert (stats["score"] >= 50) is True
    # 全覆盖情形
    cov2 = {"runtime/a.mbt": [None, 3, 7]}
    s2, _ = compute({"runtime/a.mbt": {2, 3}}, cov2)
    assert s2["executable"] == 2 and s2["covered"] == 2 and s2["score"] == 100.0
    # 无可执行变更（仅注释/非可执行）
    s3, _ = compute({"runtime/a.mbt": {1}}, {"runtime/a.mbt": [None, 1]})
    assert s3["executable"] == 0 and s3["score"] == 100.0
    # diff 解析
    diff = (
        "diff --git a/runtime/a.mbt b/runtime/a.mbt\n"
        "--- a/runtime/a.mbt\n"
        "+++ b/runtime/a.mbt\n"
        "@@ -10,0 +11,2 @@\n"
        "+x\n+y\n"
        "@@ -20 +25 @@\n"
        "-old\n+new\n"
        "diff --git a/runtime/gone.mbt b/runtime/gone.mbt\n"
        "--- a/runtime/gone.mbt\n"
        "+++ /dev/null\n"
        "@@ -1,3 +0,0 @@\n"
        "-a\n-b\n-c\n"
    )
    ch = parse_changed_lines(diff)
    assert ch.get("runtime/a.mbt") == {11, 12, 25}, ch
    assert "runtime/gone.mbt" not in ch, ch
    # 新文件 diff 形状（WORKTREE 模式 intent-to-add 产生）：全部行计入变更
    new_diff = (
        "diff --git a/runtime/new.mbt b/runtime/new.mbt\n"
        "new file mode 100644\n"
        "--- /dev/null\n"
        "+++ b/runtime/new.mbt\n"
        "@@ -0,0 +1,3 @@\n"
        "+a\n+b\n+c\n"
    )
    chn = parse_changed_lines(new_diff)
    assert chn.get("runtime/new.mbt") == {1, 2, 3}, chn
    # 新文件不在 coveralls（未编译/未插桩）-> not-instrumented，不贡献可执行行
    sn, pfn = compute({"runtime/new.mbt": {1, 2, 3}}, {})
    assert sn["executable"] == 0 and sn["files_changed"] == 1, sn
    assert pfn[0][3] == "not-instrumented", pfn
    # 未跟踪候选与既有排除规则同源（tools/测试/入口/非 mbt 一律不纳入）
    assert not is_product_mbt("runtime/probe_wbtest.mbt")
    assert is_product_mbt("runtime/cdelta_probe.mbt")
    # 排除规则
    assert is_product_mbt("runtime/operator_store.mbt")
    assert not is_product_mbt("tools/quality/main.mbt")
    assert not is_product_mbt("runtime/x_wbtest.mbt")
    assert not is_product_mbt("runtime/x_test.mbt")
    assert not is_product_mbt("cmd/main/main.mbt")
    assert not is_product_mbt("shared/pkg.generated.mbti")
    print("diff-coverage-gate self-test: PASS (compute/threshold/diff-parse/new-file/exclusions)")
    return 0


def main():
    ap = argparse.ArgumentParser(description="OpForge diff coverage gate (cDelta)")
    ap.add_argument("--base", default="origin/main")
    ap.add_argument("--head", default="HEAD")
    ap.add_argument("--threshold", type=float, default=80.0)
    ap.add_argument("--coverage-json", default=None)
    ap.add_argument("--repo", default=os.getcwd())
    ap.add_argument("--self-test", action="store_true")
    args = ap.parse_args()

    if args.self_test:
        return self_test()

    repo = args.repo
    base = args.base
    # base 回退：origin/main 不存在时用 HEAD~1
    chk = subprocess.run(["git", "rev-parse", "--verify", base], cwd=repo,
                         capture_output=True, text=True)
    if chk.returncode != 0:
        base = "HEAD~1"
    untracked = []
    if args.head == "WORKTREE":
        try:
            untracked = untracked_product_files(repo)
            intent_to_add(repo, untracked)
        except RuntimeError as e:
            print("ERROR: %s" % e)
            return 2
    try:
        try:
            diff_text = git_diff(base, args.head, repo)
        except RuntimeError as e:
            print("ERROR: %s" % e)
            return 2
    finally:
        undo_intent_to_add(repo, untracked)
    if untracked:
        print("WORKTREE: included %d untracked product file(s) via "
              "intent-to-add (index restored)." % len(untracked))
    changed = parse_changed_lines(diff_text)

    cov_path = args.coverage_json
    if cov_path is None:
        cov_path = os.path.join(repo, ".csiv", "cov-coveralls.json")
        r = subprocess.run(
            ["moon", "coverage", "report", "-f", "coveralls", "-o", cov_path],
            cwd=repo, capture_output=True, text=True)
        if r.returncode != 0:
            print("ERROR: moon coverage report failed: " + r.stderr.strip())
            return 2
    try:
        coveralls = load_coveralls(cov_path)
    except (OSError, json.JSONDecodeError) as e:
        print("ERROR: cannot read coveralls json: %s" % e)
        return 2

    stats, per_file = compute(changed, coveralls)
    print("Diff coverage (base=%s head=%s threshold=%.0f%%):" %
          (base, args.head, args.threshold))
    for path, fe, fc, note in per_file:
        if fe > 0:
            print("  %-44s executable=%-3d covered=%-3d %s" %
                  (path, fe, fc, note))
        else:
            print("  %-44s %s" % (path, note))
    print("Diff coverage: changed_files=%d executable_changed=%d covered=%d score=%.2f%% (threshold=%.0f%%)" %
          (stats["files_changed"], stats["executable"], stats["covered"],
           stats["score"], args.threshold))
    if stats["executable"] == 0:
        print("No executable product lines changed; gate passes trivially.")
        return 0
    if stats["score"] + 1e-9 < args.threshold:
        print("FAIL: diff coverage below threshold.")
        return 1
    print("PASS: diff coverage meets threshold.")
    return 0


if __name__ == "__main__":
    sys.exit(main())