# CI workflow copies

GitHub MCP token lacks workflow scope, so the updated workflow files are stored here.
After pulling, copy them into `.github/workflows/` and commit/push:

```powershell
Copy-Item scripts/ci/stable_check.yml .github/workflows/stable_check.yml
Copy-Item scripts/ci/quality.yml .github/workflows/quality.yml
git add .github/workflows
git commit -m "chore(ci): update workflows"
./scripts/push.cmd
```
