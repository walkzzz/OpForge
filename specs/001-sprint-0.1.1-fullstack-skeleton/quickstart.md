# 快速开始（001 工程地基与全栈骨架）

以下命令在仓库根目录执行。

## 1. 检查与测试（全 target）

```bash
moon check --deny-warn --target all
moon test --deny-warn --target all
```

或使用统一入口：

```bash
make verify
```

## 2. 构建前端

```bash
moon build frontend --target js
# 或
make build-frontend
```

## 3. 启动后端

```bash
moon run backend --target native
# 或
make run-backend
```

可选环境变量：

- `OPFORGE_ADDR`：监听地址，默认 `127.0.0.1:8080`，示例 `OPFORGE_ADDR=127.0.0.1:9090`。

## 4. 验证

- 健康检查：

```bash
curl http://127.0.0.1:8080/api/v1/health
```

预期：

```json
{"status":"ok","service":"opforge","version":"0.1.1"}
```

- 浏览器打开 `http://127.0.0.1:8080/`，页面显示服务状态、服务名与版本号。
- 未知接口：

```bash
curl -i http://127.0.0.1:8080/api/v1/unknown
```

预期 `404` 且返回 `{"error":{"code":"NOT_FOUND","message":"..."}}`。

## 5. CLI 版本

```bash
moon run cmd/main --target native -- version
# 预期输出：opforge 0.1.1
```

## 6. 清理

```bash
make clean
```
