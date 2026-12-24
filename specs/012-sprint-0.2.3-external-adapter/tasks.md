# Tasks 012 · Sprint 12（v0.2.3）外部算子适配协议

依赖序：T1 → T2 → T3 → T4 → T5 → T6。

## T1 协议文档（FR1）✅
- [x] `docs/external-adapter.md`：进程边界契约（env/argv 占位符/输入输出/退出码/日志/超时取消重试）、安全约束、路径可移植性、Python 参考、端到端流程、约束限制。

## T2 Python 参考包装器（FR2）✅
- [x] `examples/external/python/word_count.py`（wc.json）、`char_count.py`（cc.json）、`merge_stats.py`（merged.json），仅标准库，遵守 env I/O + 退出码契约。

## T3 示例算子与流水线（FR3）✅
- [x] `examples/operators/python_{word_count,char_count,merge_stats}.json`（Process + process_command + @ADAPTER_DIR@）。
- [x] `examples/pipelines/python_parallel.json`（菱形 wc/cc → merge）。

## T4 e2e 场景（FR4）✅
- [x] `scripts/e2e.sh` 增「external Python adapter protocol」：python/python3 探测、cygpath -m 路径、sed 替换、注册三算子、validate valid:true、save、并行 run Succeeded、三输出存在性断言。

## T5 版本与文档（FR5）✅
- [x] 版本 bump 0.2.3（moon.mod / shared/version.mbt / health_test 黄金串）。
- [x] README 特性表 + 示例 + 文档表引用 external-adapter.md；roadmap-0.2.md Sprint 12=外部适配、Sprint 13=C2（0.2.4）、M8；CHANGELOG [0.2.3]；sprints-0.2/sprint-0.2.3.md；docs/quality/sprint-0.2.3.md。

## T6 验证与发布
- [x] VERIFY：check/test --deny-warn --target all（98/98/100/280）、coverage 82.13%≥80%、complexity max=15 违规 0、e2e exit 0（含 Python 场景）真实退出码。
- [x] RELEASE：commit 55d18d0 + tag v0.2.3，Git Data API 外发（tree c250e41/commit SHA 逐字节一致，22 blobs）、moon publish 0.2.3 Server 200 OK；origin/main 同步至 55d18d0。
- [x] REVIEW：issues.jsonl 追加 5 项 + 事后复盘（27 issues 聚合，0 blocker/3 major 历史已解决/17 minor/7 nit）+ 自我迭代（2 doc 提案 PROP-001/002 收敛）；state.json DONE/G5_pass。