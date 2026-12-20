#requires -Version 5.1
<#
.SYNOPSIS
opforge 本地质量检查脚本（Windows PowerShell）

.DESCRIPTION
在项目根目录（脚本所在目录的上一级）执行 MoonBit 检查、测试、
圈复杂度、覆盖率与变异测试。

.EXAMPLE
  .\scripts\quality.ps1 complexity
  .\scripts\quality.ps1 complexity --max 15
  .\scripts\quality.ps1 mutation
  .\scripts\quality.ps1 mutation --list --max-mutants 20
  .\scripts\quality.ps1 coverage --detailed
  .\scripts\quality.ps1 gate
  .\scripts\quality.ps1 all

.EXAMPLE
  通过 cmd/包装执行（避免 PowerShell 执行策略限制）：
  .\scripts\quality.cmd complexity
#>

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
Push-Location $Root

$Task = "gate"
$MaxComplexity = 15
$MaxMutants = 20
$MinScore = 80
$ListMutants = $false
$DetailedCoverage = $false

function Show-Usage {
    Write-Host @"
opforge 本地质量脚本

用法：
  .\scripts\quality.cmd <task> [options]

任务：
  check            moon check --deny-warn --target all
  test-fast        check + native 测试（快速内环）
  test             check + native/wasm/wasm-gc 测试；检测到 node 时再跑 js
  verify           check + 测试
  complexity       圈复杂度门禁（默认阈值 15）
  coverage         覆盖率摘要（加 --detailed 输出逐行明细）
  mutation         变异测试（默认抽样 20 个，最低得分 80）
  quality          complexity + coverage
  gate             verify + complexity + coverage
  all              gate + mutation（较慢）
  build-frontend   构建前端 JS
  run-backend      启动后端（127.0.0.1:8080，可用 OPFORGE_ADDR 覆盖）
  help             显示本帮助

选项（PowerShell 风格与 GNU 风格均可用）：
  --max N / -MaxComplexity N          圈复杂度阈值（默认 15）
  --max-mutants N / -MaxMutants N     变异测试抽样数量（默认 20）
  --min-score N / -MinScore N         变异测试最低得分百分比（默认 80）
  --list / -ListMutants               仅列出变异候选，不执行测试
  --detailed / -DetailedCoverage      覆盖率输出逐行明细（默认 summary）
"@
}

function Fail-Usage {
    param([string]$Message)
    Write-Host "[quality] $Message" -ForegroundColor Red
    Show-Usage
    exit 2
}

# Parse arguments manually so both PowerShell style (-MaxComplexity 20) and
# GNU style (--max 20) work in PowerShell 5.1 / 7.
$scriptArgs = @($args)
$taskSet = $false
$i = 0
while ($i -lt $scriptArgs.Count) {
    $arg = [string]$scriptArgs[$i]
    switch -Regex ($arg) {
        '^(--max|-MaxComplexity)$' {
            if ($i + 1 -ge $scriptArgs.Count) { Fail-Usage "$arg 需要参数" }
            $i++
            $value = 0
            if (-not [int]::TryParse([string]$scriptArgs[$i], [ref]$value)) {
                Fail-Usage "$arg 需要非负整数"
            }
            $MaxComplexity = $value
        }
        '^(--max-mutants|-MaxMutants)$' {
            if ($i + 1 -ge $scriptArgs.Count) { Fail-Usage "$arg 需要参数" }
            $i++
            $value = 0
            if (-not [int]::TryParse([string]$scriptArgs[$i], [ref]$value)) {
                Fail-Usage "$arg 需要非负整数"
            }
            $MaxMutants = $value
        }
        '^(--min-score|-MinScore)$' {
            if ($i + 1 -ge $scriptArgs.Count) { Fail-Usage "$arg 需要参数" }
            $i++
            $value = 0
            if (-not [int]::TryParse([string]$scriptArgs[$i], [ref]$value)) {
                Fail-Usage "$arg 需要非负整数"
            }
            $MinScore = $value
        }
        '^(--list|-ListMutants)$' {
            $ListMutants = $true
        }
        '^(--detailed|-DetailedCoverage)$' {
            $DetailedCoverage = $true
        }
        '^(-h|--help)$' {
            $Task = "help"
            $taskSet = $true
        }
        default {
            if ($arg.StartsWith("-")) {
                Fail-Usage "未知选项：$arg"
            }
            if ($taskSet) {
                Fail-Usage "多余的任务参数：$arg"
            }
            $Task = $arg
            $taskSet = $true
        }
    }
    $i++
}

$ValidTasks = @(
    "all", "check", "test-fast", "test", "complexity", "mutation",
    "coverage", "quality", "gate", "verify", "build-frontend",
    "run-backend", "help"
)
if ($ValidTasks -notcontains $Task) {
    Fail-Usage "未知任务：$Task"
}

function Require-Moon {
    if (-not (Get-Command moon -ErrorAction SilentlyContinue)) {
        Write-Host "[quality] 未找到 moon 命令，请先安装 MoonBit 工具链并加入 PATH。" -ForegroundColor Red
        exit 1
    }
}

function Invoke-Moon {
    param([string[]]$MoonArgs)
    Write-Host ("[quality] moon " + ($MoonArgs -join " ")) -ForegroundColor Cyan
    & moon @MoonArgs
    $code = $LASTEXITCODE
    if ($code -ne 0) {
        Write-Host ("[quality] 失败，退出码 {0}" -f $code) -ForegroundColor Red
        exit $code
    }
}

function Invoke-Check {
    Invoke-Moon -MoonArgs @("check", "--deny-warn", "--target", "all")
}

function Invoke-Tests {
    Invoke-Moon -MoonArgs @("test", "--deny-warn", "--target", "native")
    Invoke-Moon -MoonArgs @("test", "--deny-warn", "--target", "wasm")
    Invoke-Moon -MoonArgs @("test", "--deny-warn", "--target", "wasm-gc")
    if (Get-Command node -ErrorAction SilentlyContinue) {
        Invoke-Moon -MoonArgs @("test", "--deny-warn", "--target", "js")
    } else {
        Write-Host "[quality] 未检测到 node，已跳过 JS target 测试；安装 Node.js 后可运行 moon test --deny-warn --target js（CI 已配置 Node 20）。" -ForegroundColor Yellow
    }
}

function Invoke-Complexity {
    Invoke-Moon -MoonArgs @(
        "run", "tools/quality", "--target", "native", "--",
        "complexity", "--max", "$MaxComplexity"
    )
}

function Invoke-Coverage {
    if ($DetailedCoverage) {
        Invoke-Moon -MoonArgs @("coverage", "analyze")
    } else {
        Invoke-Moon -MoonArgs @("coverage", "analyze", "--", "-f", "summary")
    }
}

function Invoke-Mutation {
    if ($ListMutants) {
        Invoke-Moon -MoonArgs @(
            "run", "tools/quality", "--target", "native", "--",
            "mutation", "--list", "--max-mutants", "$MaxMutants"
        )
    } else {
        Invoke-Moon -MoonArgs @(
            "run", "tools/quality", "--target", "native", "--",
            "mutation", "--max-mutants", "$MaxMutants",
            "--min-score", "$MinScore"
        )
    }
}

function Invoke-Verify {
    Invoke-Check
    Invoke-Tests
}

function Invoke-Gate {
    Invoke-Verify
    Invoke-Complexity
    Invoke-Coverage
}

try {
    if ($Task -eq "help") {
        Show-Usage
        exit 0
    }
    Require-Moon
    switch ($Task) {
        "check" { Invoke-Check }
        "test-fast" {
            Invoke-Check
            Invoke-Moon -MoonArgs @("test", "--deny-warn", "--target", "native")
        }
        "test" { Invoke-Tests }
        "verify" { Invoke-Verify }
        "complexity" { Invoke-Complexity }
        "mutation" { Invoke-Mutation }
        "coverage" { Invoke-Coverage }
        "quality" {
            Invoke-Complexity
            Invoke-Coverage
        }
        "gate" { Invoke-Gate }
        "all" {
            Invoke-Gate
            Invoke-Mutation
        }
        "build-frontend" {
            Invoke-Moon -MoonArgs @("build", "frontend", "--target", "js")
        }
        "run-backend" {
            Invoke-Moon -MoonArgs @("run", "backend", "--target", "native")
        }
    }
} finally {
    Pop-Location
}
