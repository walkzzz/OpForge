# Sprint 17（v0.3.2）：A2 IO 故障夹具 + C1 去静默 JSON 降级

- 规格包：`specs/017-sprint-0.3.2-io-fault-fixtures-c1-json/`
- 档位：M（测试夹具扩展 + 一处显式契约收口；可回滚；无持久化格式变更）
- 基线：v0.3.1（cee28e6 + 补 fc337f6）
- 路线图：`roadmap-0.3.md`（Sprint 17；里程碑 M12 传感器深化）
- 收口日期：2026-12-25

## 交付

1. **A2 强制 IO 失败夹具**（`runtime/io_failure_wbtest.mbt`，新文件，8 用例，零 mock）：用「路径被错误类型占位」真实制造失败，覆盖 runtime 防御分支——
   - 数据目录锁：data_dir 为普通文件 → mkdir 失败 `INTERNAL_ERROR`；`with_data_lock` 获取失败直接 Err 且不执行 action；
   - 算子存储：`operators.json` 为目录 → load/mutate 读失败（不备份不覆盖）；可解码但校验失败的快照（重复 id@version）→ `VALIDATION_ERROR` 且文件字节不变；`operators.json.tmp` 为目录 → save 临时写失败；`operators.json` 为目录 → save rename 失败且清理临时文件；
   - 执行器：不存在的程序 → spawn 失败 `EXECUTION_FAILED("failed to start process")`；`runs/<run_id>/logs` 为普通文件 → `EXECUTION_FAILED("failed to create data directory")`。
2. **C1 静默 JSON 降级收口**（`cmd/main/http_response_policy.mbt` 新文件，同包）：`pipeline_report_is_invalid(String) -> Result[Bool, String]`——响应体不可解码为 `ApiResponse<ValidationReport>` 时返回 `Err`，不再静默返回 `false`；`format_http_response` 的 `PipelineValidate` 2xx 分支遇不可解码 body → `INVALID_RESPONSE`（human：stderr `opforge: …`、stdout 空、exit 1；`--json`：`{"ok":false,"error":{"code":"INVALID_RESPONSE",…}}`、exit 1）。可解码 body 的 exit code 与非 2xx 路径不变。
3. **降级点台账**（`docs/quality/silent-fallback-ledger.md`，新）：产品代码 31 处 JSON 解码站点逐项判决——16 处已显式错误、1 处本期收口、13 处显示层回退显式接受（钉死测试）、1 处日志层增强显式接受；**语义性静默降级 = 0**。
4. **收口**：版本三处 0.3.2；CHANGELOG [0.3.2]（Changed 显式契约变更 / Compatibility / Known boundaries）；roadmap-0.3 Sprint 17 链接；质量报告；verification.md。

## 验证（详见 specs/017 verification.md）

- native **327/327**（+9：runtime +8、cmd/main +1）；wasm 98/98、wasm-gc 98/98、js 100/100；`moon check --deny-warn --target all` exit 0
- 业务覆盖 **82.91%**（4095/4939，+0.44pp）；全仓 5077/5921；复杂度 54 文件/700 函数 max=15 违规 0
- 未覆盖行 **468 → 450**（-18）：`data_lock` 3→1、`operator_rmw` 4→2、`operator_store` 22→15、`executor` 61→57、`run_store` 31→29（执行器夹具连带）、`cmd/main/cli.mbt` 67→66（函数迁出后行重排）；`parallel_executor` 在两次电池间 21↔18 波动（异步调度相关行，非本期目标，属覆盖计时抖动）
- cΔ：self-test PASS；WORKTREE **100%（17/17）** PASS（`cmd/main/http_response_policy.mbt` 17/17 + `shared/version.mbt`）；真实区间 v0.2.4..v0.2.5 93.64%（103/110）PASS
- e2e exit 0；`.mbti` 仅 `pipeline_report_is_invalid` 签名变更 + 版本常量
- 定向变异：`cmd/main/http_response_policy.mbt` **16/16 = 100%**（0 存活，一轮闭环；见 verification.md §定向变异）

## 已知边界

- `runtime/data_lock.mbt:47-51`（lock open 失败）：Windows 下 `@fs.open(OpenOrCreate)` 对已存在目录成功，占位手段无法制造 open 失败（实测得到 Timeout）；显式接受。
- `runtime/executor.mbt:240`（执行器 allowlist 拒绝）：`OPFORGE_ALLOWED_PROGRAMS` 为进程级全局变量，moon test 同包并发执行，注入会污染其它测试（实测 3 例假红）；allowlist 判定本身由 `validate_program_allowlist` 单元测试覆盖；执行器调用点显式接受。
- `runtime/operator_rmw.mbt:35/:74`（exists stat 失败、保存失败透传）等其余防御分支保持未覆盖，见台账与未覆盖清单。
- CLI 显示层 `format_*_body` 的 `None => body` 回退（13 处）为既有契约，不改；台账显式接受。
- CSIV sync verify-failed 第五次复发（远端 1.4.18，活动根 1.4.14），doctor PASS 不阻断，台账 #40 open。