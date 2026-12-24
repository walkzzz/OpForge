# Sprint 13 (v0.2.4) 任务：测试系统全面加固

- [x] T1.1 scripts/diff-coverage-gate.py（coveralls 解析 + git diff 变更行 + cΔ 计算 + --self-test）
- [x] T1.2 scripts/diff-coverage-gate.sh 包装（python3 回退、trace 采集、coveralls 生成）
- [x] T1.3 Makefile diff-coverage 目标（纳入 gate）+ scripts/quality.{sh,ps1,cmd} diff-coverage 任务
- [x] T1.4 CI stable_check 增 diff-coverage job（fetch-depth 0；PR origin/base_ref、push HEAD~1）
- [x] T1.5 --self-test 退出 0；真实区间 v0.2.1..v0.2.2=85.86% 输出一致
- [x] T2.1 operator_store validate_descriptor 失败分支回归（line 141 覆盖）
- [x] T2.2 worker_store（line 61/重复条目）/ run_store（line 228/233/185/188）可测错误路径回归
- [x] T2.3 native 新测试通过（288/288）；coveralls 目标行 ≥1
- [x] T2.4 变异驱动补断言：resolve_data_dir env（line 19）+ 反斜杠归一化（line 28），击杀首轮 2 存活
- [x] T3.1 roadmap.md:7 悬空链接修复
- [x] T3.2 testing-system.md 基线同步（max=15/业务82.36%/0.2.x）+ cΔ 落地（§5.1/5.2/8/9.1/9.4/9.5/9.6）+ §9.3 中断纪律 + 变异位置参数修正
- [x] T4.1 版本三处同步 0.2.4（moon.mod / shared/version.mbt / shared/health_test.mbt）
- [x] T4.2 roadmap-0.2.md（Sprint13=加固0.2.4，C2→Sprint14/0.2.5）+ CHANGELOG [0.2.4]
- [x] T4.3 docs/quality/sprint-0.2.4.md + specs/013 verification.md + sprints-0.2/sprint-0.2.4.md
- [x] V1 四目标 test（288/98/98/100）+ coverage（82.36%）+ complexity（max15/0）+ check + info/fmt
- [x] V2 diff-coverage self-test + 真实区间 + 定向变异（66→100%）+ e2e（exit0）
- [ ] R1 commit + tag v0.2.4 + 外发 + moon publish
- [ ] R2 复盘 + 自我迭代 + 可视化交付