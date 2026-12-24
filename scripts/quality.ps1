#requires -Version 5.1
<#
.SYNOPSIS
opforge local quality script (Windows PowerShell)

.DESCRIPTION
Runs MoonBit checks, tests, cyclomatic complexity, coverage and mutation
testing from the repository root (parent of this script directory).

.EXAMPLE
  .\scripts\quality.ps1 complexity
  .\scripts\quality.ps1 complexity --max 15
  .\scripts\quality.ps1 mutation
  .\scripts\quality.ps1 mutation --list --max-mutants 20
  .\scripts\quality.ps1 coverage --detailed
  .\scripts\quality.ps1 gate
  .\scripts\quality.ps1 all

.EXAMPLE
  Use the cmd wrapper to avoid PowerShell execution policy restrictions:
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
opforge local quality script

Usage:
  .\scripts\quality.cmd <task> [options]

Tasks:
  check           moon check --deny-warn --target all
  test-fast       check + native tests (fast inner loop)
  test            check + native/wasm/wasm-gc tests; js only when node is found
  verify          check + tests
  complexity      cyclomatic complexity gate (default max 15)
  coverage        coverage summary (--detailed for per-line report)
  diff-coverage   changed-line coverage gate cDelta (base origin/main, floor 80%)
  mutation        mutation testing (default sample 20, min score 80)
  quality         complexity + coverage
  gate            verify + complexity + coverage
  all             gate + mutation (slow)
  build-frontend  build frontend JS bundle
  run-backend     run backend on 127.0.0.1:8080 (override with OPFORGE_ADDR)
  help            show this help

Options (PowerShell style and GNU style are both accepted):
  --max N / -MaxComplexity N          complexity threshold (default 15)
  --max-mutants N / -MaxMutants N     mutation sample size (default 20)
  --min-score N / -MinScore N         minimum mutation score percent (default 80)
  --list / -ListMutants               list mutants only, do not run tests
  --detailed / -DetailedCoverage      per-line coverage output (default summary)
"@
}

function Fail-Usage {
    param([string]$Message)
    Write-Host ("[quality] " + $Message) -ForegroundColor Red
    Show-Usage
    exit 2
}

$scriptArgs = @($args)
$taskSet = $false
$i = 0
while ($i -lt $scriptArgs.Count) {
    $arg = [string]$scriptArgs[$i]
    switch -Regex ($arg) {
        '^(--max|-MaxComplexity)$' {
            if ($i + 1 -ge $scriptArgs.Count) { Fail-Usage ($arg + " requires a value") }
            $i++
            $value = 0
            if (-not [int]::TryParse([string]$scriptArgs[$i], [ref]$value)) {
                Fail-Usage ($arg + " requires a non-negative integer")
            }
            $MaxComplexity = $value
        }
        '^(--max-mutants|-MaxMutants)$' {
            if ($i + 1 -ge $scriptArgs.Count) { Fail-Usage ($arg + " requires a value") }
            $i++
            $value = 0
            if (-not [int]::TryParse([string]$scriptArgs[$i], [ref]$value)) {
                Fail-Usage ($arg + " requires a non-negative integer")
            }
            $MaxMutants = $value
        }
        '^(--min-score|-MinScore)$' {
            if ($i + 1 -ge $scriptArgs.Count) { Fail-Usage ($arg + " requires a value") }
            $i++
            $value = 0
            if (-not [int]::TryParse([string]$scriptArgs[$i], [ref]$value)) {
                Fail-Usage ($arg + " requires a non-negative integer")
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
                Fail-Usage ("Unknown option: " + $arg)
            }
            if ($taskSet) {
                Fail-Usage ("Unexpected extra task: " + $arg)
            }
            $Task = $arg
            $taskSet = $true
        }
    }
    $i++
}

$ValidTasks = @(
    "all", "check", "test-fast", "test", "complexity", "mutation",
    "coverage", "diff-coverage", "quality", "gate", "verify", "build-frontend",
    "run-backend", "help"
)
if ($ValidTasks -notcontains $Task) {
    Fail-Usage ("Unknown task: " + $Task)
}

function Require-Moon {
    if (-not (Get-Command moon -ErrorAction SilentlyContinue)) {
        Write-Host "[quality] moon command not found; install MoonBit toolchain and add it to PATH." -ForegroundColor Red
        exit 1
    }
}

function Invoke-Moon {
    param([string[]]$MoonArgs)
    Write-Host ("[quality] moon " + ($MoonArgs -join " ")) -ForegroundColor Cyan
    & moon @MoonArgs
    $code = $LASTEXITCODE
    if ($code -ne 0) {
        Write-Host ("[quality] Failed with exit code " + $code) -ForegroundColor Red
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
        Write-Host "[quality] node not found; skipped JS target tests. Install Node.js to run moon test --deny-warn --target js (CI uses Node 20)." -ForegroundColor Yellow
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

function Invoke-DiffCoverage {
    New-Item -ItemType Directory -Force -Path ".csiv" | Out-Null
    Invoke-Moon -MoonArgs @("coverage", "report", "-f", "coveralls", "-o", ".csiv/cov-coveralls.json")
    & python scripts/diff-coverage-gate.py --repo $Root --base origin/main --head HEAD --threshold 80 --coverage-json ".csiv/cov-coveralls.json"
    $code = $LASTEXITCODE
    if ($code -ne 0) {
        Write-Host ("[quality] diff-coverage failed with exit code " + $code) -ForegroundColor Red
        exit $code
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
        "diff-coverage" { Invoke-DiffCoverage }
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
