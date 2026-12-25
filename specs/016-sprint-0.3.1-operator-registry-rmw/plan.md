# Sprint 16 (v0.3.1) 计划

## How（实现要点）

### T1 runtime/operator_rmw.mbt（REFACTOR 定稿：独立新文件）

> 实现初版落在 operator_store.mbt；REFACTOR 阶段抽出为独立文件 `runtime/operator_rmw.mbt`（同包私有 helper 可达，.mbti 不变），使定向变异可针对纯新代码小文件（8 变异体），避免 first-N 选择被旧代码等价变异体淹没。

```
pub async fn[T] mutate_operator_store(
  store : FileOperatorStore,
  mutation : (FileOperatorStore) -> Result[T, @shared.OpforgeError],
  migrations~ : Array[SchemaMigration] = [],
) -> Result[T, @shared.OpforgeError] {
  store.lock()
  defer store.unlock()
  with_data_lock(store.data_dir, () =>
    mutate_operator_store_locked(store, mutation, migrations)
  )
}
```

锁内体 `mutate_operator_store_locked`（async，私有）：
1. `operator_file_path(store.data_dir)`；`@fs.exists` catch→false。
2. 存在：`@fs.read_text` catch→Err(internal)；`decode_snapshot(text, migrations)` Err→透传；`validate_snapshot` Err→透传；`store.operators` 用 `remove(0)` 循环清空后逐条 push 磁盘快照（不用未验证的 `.clear()`）。
3. 不存在：清空内存（空 store 语义）。
4. `mutation(store)` Err→直接返回（不保存；内存已等于磁盘）。
5. `save_operator_store_unlocked(store)` Err→透传；Ok→Ok(result)。

注意：泛型 `fn[T]`；mutation 为同步闭包（core 函数均同步）；`with_data_lock` 的 action 是 `async () -> Result[T, ...]`，闭包内调 async 锁内体。

### T2 backend/app.mbt

- 五 handler：去掉 `store.lock(); defer store.unlock()`，改
  `let result = @runtime.mutate_operator_store(store, (s) => @core.register_operator(s, descriptor))`
  （update/activate/deprecate/delete 同理，闭包捕获 id/version/updated）。
- `respond_persisted(store, status, reason, result)` → `respond_operator_result(status, reason, result)`：保留 Warn 日志与 error_response/success_response 分支，删除内部 save（mutate 已保存）。成功分支日志文案不变。

### T3 测试（runtime/operator_store_wbtest.mbt 追加或新文件 operator_rmw_wbtest.mbt）

夹具：临时目录 + 两个 `load_operator_store` 实例（模拟双进程；OS 文件锁同进程双句柄可竞争，S14 已证）。descriptor 构造复用既有测试助手。
1. lost-update：初始 op0 落盘；A/B 各自 load；A mutate 注册 op1；B mutate 注册 op2；第三方 load 断言 op0/op1/op2 均在。
2. delete-no-resurrect：初始 draft op1 + op2 落盘；A/B load；A mutate delete op1；B mutate 注册 op3；重读断言 op1 不在、op2/op3 在。
3. exactly-one：A/B load 空目录；并发（顺序调用即可——B 的锁内重读会看到 A 的写入）mutate 注册同 id@version；断言一 Ok 一 Conflict，磁盘一条。
4. failure-no-write：mutation 返回 Err → 文件字节与调用前一致。
5. corrupt-disk：写垃圾文本 → mutate Err；原文件内容不变、无 .corrupt 生成。
6. missing-file：空目录 mutate 注册 → 文件创建且含该算子。
7. migrations-pass-through：旧 schema 文件 + 合成迁移 → mutate 成功且终态版本正确（复用 S14 迁移夹具模式）。
8. 特征对照（证伪旧行为）：用旧式「B 内存 put + save_operator_store 整体写」复现 op1 丢失，证明测试对缺陷敏感（该对照仅用既有公开 API，不改产品代码）。

### T4 e2e（scripts/e2e.sh 并发场景扩展）

在既有 concurrent data-dir writers 场景中追加：BACKEND1 注册 opX、BACKEND2 注册 opY（并行 curl），BACKEND2 删除一个 draft opZ（BACKEND1 先注册）；终态 GET /operators 断言 opX/opY 在、opZ 不在。沿用既有 cleanup（BACKEND2_PID）。

### T5 文档与版本

- 版本三处：moon.mod / shared/version.mbt / shared/health_test.mbt 黄金串 → 0.3.1；cmd/main/main_wbtest.mbt 前缀 "opforge 0.2." 需同步改 "opforge 0.3."（S10 教训：版本前缀黄金串）。
- docs/persistence.md §2.3：L1 收口说明（RMW 入口覆盖全部受支持变更流；save_operator_store 单写者边界；离线分叉合并推迟）。
- roadmap-0.3.md Sprint 16 行链接补 sprints-0.3/sprint-0.3.1.md；CHANGELOG [0.3.1]；sprint 文档 + 质量报告 + verification.md。

## 验证顺序

1. RED：先写 T3 测试（对旧行为证伪对照 + 新 API 测试）→ 新 API 不存在编译失败即 RED 证据；实现后转 GREEN。
2. `moon info && moon fmt` → `.mbti` diff 审查（仅新增 mutate_operator_store + 版本常量 + 前缀）。
3. `moon check --deny-warn --target all`。
4. 四目标 test（native --enable-coverage）。
5. coverage-gate / summary / complexity / cΔ（self-test + WORKTREE + 真实区间 v0.2.5..v0.2.6 回归口径）。
6. 定向变异：mutate_operator_store 锁内体（重读清空/失败不写/保存失败透传）小样本。
7. e2e 全场景。

## 发布

commit（显式路径 add）→ tag v0.3.1 → `.csiv/github-push-api.py`（**tag 名须 v0.2.6→v0.3.1**）外发 → update-ref origin/main → moon publish → 复盘/自迭代 → tasks 勾选补提交外发 → 可视化交付。