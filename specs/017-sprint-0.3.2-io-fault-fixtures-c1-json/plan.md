# Sprint 17 (v0.3.2) 计划

## How（实现要点）

### T1 C1：`cmd/main/http_response_policy.mbt`（新文件，同包私有 helper 可达）

REFACTOR 定稿：把「HTTP 响应 → CLI 输出」策略从 cli.mbt 抽出为同包独立文件，使定向变异 first-N 选择全部落在本期变更代码上（cli.mbt 前置变异候选 400+，无法定向）。

```
pub fn pipeline_report_is_invalid(body : String) -> Result[Bool, String] {
  match decode_validation_report(body) {
    Some(report) => Ok(!report.valid)
    None =>
      Err("validation response body does not decode as ApiResponse<ValidationReport>")
  }
}

fn format_success_payload(operation, body, json_mode, exit_code) -> CliOutput {
  if json_mode { { stdout: body, stderr: "", exit_code } }
  else { { stdout: format_success_human(operation, body), stderr: "", exit_code } }
}

pub fn format_http_response(operation, status, body, json_mode) -> CliOutput {
  if status >= 200 && status < 300 {
    match operation {
      PipelineValidate(_) =>
        match pipeline_report_is_invalid(body) {
          Ok(invalid) => format_success_payload(operation, body, json_mode,
            if invalid { 1 } else { 0 })
          Err(message) =>
            format_error_output("INVALID_RESPONSE", message, json_mode, 1)
        }
      _ => format_success_payload(operation, body, json_mode, 0)
    }
  } else {
    let exit_code = exit_code_for_status(status)
    if json_mode { { stdout: body, stderr: "", exit_code } }
    else {
      let message = api_error_message(body)
      { stdout: "", stderr: "opforge: HTTP \{status}: \{message}", exit_code }
    }
  }
}
```

- cli.mbt 删除 `pipeline_report_is_invalid` 与 `format_http_response`（保留 `decode_validation_report`、`format_validation_body`、`api_error_message`、`exit_code_for_status`、`format_error_output`、`format_success_human`）。
- 非 2xx 分支逐字保留（含 json/human 两路与 `opforge: HTTP {status}: {message}` 文案）。

### T2 C1 测试（`cmd/main/cli_wbtest.mbt`）

1. 612/617：`match pipeline_report_is_invalid(report_body) { Ok(flag) => assert_true(flag); Err(_) => abort(..) }`；valid 同理 `Ok(false)`。
2. 813：`match pipeline_report_is_invalid(bad) { Err(_) => (); Ok(_) => abort("expected Err") }`。
3. 新增 `test "validate response that does not decode is an explicit INVALID_RESPONSE"`：
   - `format_http_response(PipelineValidate("p.json"), 200, "not-json-body", false)` → exit_code 1、stdout ""、stderr 以 `opforge: ` 开头、含 `"does not decode"`；
   - json_mode=true → exit_code 1、stdout 可 `@json.parse` 且 `error.code == "INVALID_RESPONSE"`、`ok == false`；
   - 对照：合法 valid body → exit 0；valid=false → exit 1（防过杀）。

### T3 C1 台账（`docs/quality/silent-fallback-ledger.md`）

表格列：站点（文件:行）｜触发条件｜解码失败后的行为｜判决（显式错误 / 本期收口 / 显式接受）｜依据/钉死测试。
- 30 处逐项；结论区给出「语义性静默降级 = 0；显示层接受 11 + 1；日志层接受 1」。

### T4 A2 夹具（`runtime/io_failure_wbtest.mbt`，新文件）

复用同包助手：`with_temp_data_dir`、`sample_operator`（operator_store_wbtest.mbt）；`with_exec_dir`、`exec_store`、`exec_plan`、`count_step`（execution_wbtest.mbt）。

| # | 夹具 | 制造方式 | 期望 |
| --- | --- | --- | --- |
| 1 | data lock mkdir 失败 | `blocked` 写普通文件后 `acquire_data_lock(blocked, timeout_ms=50)` | Err InternalError，消息含 `failed to create data directory for lock` |
| 2 | data lock open 失败 | `@fs.mkdir(data_lock_path(dir))` 把 `.opforge.lock` 变成目录 | Err InternalError，消息含 `failed to open data lock` |
| 3 | with_data_lock 获取失败不执行 action | 同 1 的 blocked 路径 + 计数数组 | Err 透传、计数 0 |
| 4 | operators.json 被目录占位 | `@fs.mkdir(operator_file_path(dir))` | `load_operator_store` Err(`failed to read operator data file`)；`mutate_operator_store` Err 同文案、无 `.corrupt` 生成、目录仍在 |
| 5 | 快照校验失败（重复 id@version） | `@shared.OperatorSnapshot::new([d, d]).to_json().stringify()` 写盘 | mutate Err ValidationError，文件字节不变 |
| 6 | save 临时文件写失败 | `@fs.mkdir("<data_dir>/operators.json.tmp")`，先正常落盘一份 operators.json | save Err(`failed to write temp file`)，原文件字节不变 |
| 7 | save rename 失败 | `operators.json` 为目录，`FileOperatorStore::empty(dir)` 注册后 save | Err(`failed to replace`)，`.tmp` 被清理（若 Windows rename 覆盖目录成功则删除该用例并记录） |
| 8 | spawn 失败 | descriptor program `opforge-missing-binary-xyz`（无参数），execute | 步骤 `EXECUTION_FAILED`，消息含 `failed to start process` |
| 9 | logs 目录无法创建 | 预建 `runs/<run_id>/logs` 为普通文件后 execute `run-logs-blocked` | 步骤 `EXECUTION_FAILED`，消息含 `failed to create data directory` |
| 10 | allowlist 拒绝（env） | `@env.set_env_var("OPFORGE_ALLOWED_PROGRAMS", "python,node")`（defer 还原）后 execute `git.bundle` | 步骤 `PROCESS_PROGRAM_FORBIDDEN` |

实现注意：
- `@fs.exists`/目录占位后 `load_operator_store` 的 `exists` 为 true（目录存在）→ 走 read_text catch。
- 断言消息关键字而不比对 OS 错误文本（跨平台稳定）。
- 执行器夹具用 `RunOptions::new()`（max_retries=0），`exec_store(dir)` 提供 `git.bundle` 等 descriptor；用例 8 需自注册 descriptor（`exec_register(store, descriptor)`）。
- 每条执行器夹具断言 `record.status == Failed` 且 `steps[0].error.code` 与消息关键字。
- 第 10 条用 `defer` 还原 `OPFORGE_ALLOWED_PROGRAMS`（捕获先值，`None` → `unset_env_var`）。

### T5 文档与版本

- 版本：`moon.mod` / `shared/version.mbt` / `shared/health_test.mbt` 黄金串 → 0.3.2；`cmd/main/main_wbtest.mbt` 前缀已是 `opforge 0.3.` 无需改。
- `CHANGELOG.md`：[0.3.2]（Added / Changed（契约：显式，非静默回归）/ Fixed / Compatibility）；Unreleased Planned 去除 Sprint 17 条目。
- `roadmap-0.3.md`：Sprint 17 行补 `sprints-0.3/sprint-0.3.2.md` 链接，M12 标注。
- `sprints-0.3/sprint-0.3.2.md`、`docs/quality/sprint-0.3.2.md`、`specs/017-…/verification.md`、`docs/quality/silent-fallback-ledger.md`。

## 验证顺序

1. RED：先改 `cli_wbtest.mbt` 断言 + 新用例（对旧 `Bool` 实现编译失败即可作为 RED 证据；记录输出）→ 写 `http_response_policy.mbt` 并删 cli.mbt 旧函数 → 转 GREEN。
2. A2：写 `runtime/io_failure_wbtest.mbt` → `moon test --target native` 单包跑 → 逐个确认占位手段在本机成立（不成立的用例按 spec §6 处置）。
3. `moon info && moon fmt` → `.mbti` diff 审查（仅 `pipeline_report_is_invalid` 签名 + 版本常量）。
4. `moon check --deny-warn --target all`。
5. 四目标 test（native `--enable-coverage`）+ `moon coverage analyze > .csiv/s17-cov-after.txt` 对比 `.csiv/s17-uncovered.txt`。
6. coverage-gate / summary / complexity / cΔ（self-test + WORKTREE + 真实区间 v0.2.4..v0.2.5）。
7. 定向变异：`moon run tools/quality --target native -- mutation --max-mutants N cmd/main/http_response_policy.mbt`（先 `--list` 看总数）。
8. e2e 全场景。

## 发布

commit（显式路径 add）→ tag v0.3.2 → `.csiv/github-push-api.py`（先改 tag 名 v0.3.1→v0.3.2）外发 → update-ref origin/main → moon publish → 复盘/自迭代 → tasks 勾选补提交外发 → 可视化交付。