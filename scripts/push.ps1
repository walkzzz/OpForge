#requires -Version 5.1
<#
.SYNOPSIS
opforge 本地推送脚本（Windows PowerShell）

.DESCRIPTION
检查工作区与分支状态，先 fetch 远端，然后一次性推送当前分支与全部本地标签：
  git push <remote> <branch> --tags

.EXAMPLE
  .\scripts\push.ps1 --dry-run
  .\scripts\push.ps1
  .\scripts\push.cmd --dry-run
  .\scripts\push.cmd
#>

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
Push-Location $Root

$Remote = "origin"
$Branch = "main"
$DryRun = $false
$AllowDirty = $false

function Show-Usage {
    Write-Host @"
opforge 推送脚本

用法：
  .\scripts\push.cmd [options]

选项（PowerShell 风格与 GNU 风格均可用）：
  --dry-run / -DryRun        只预览将要推送的引用，不实际推送
  --allow-dirty / -AllowDirty 允许工作区存在未提交改动（不建议）
  --remote <name> / -Remote <name>   远端名（默认 origin）
  --branch <name> / -Branch <name>   分支名（默认 main）
  -h, --help                 显示帮助

脚本行为：
  1. 校验 git、仓库、当前分支与远端；
  2. 若工作区有未提交改动则中止（除非 --allow-dirty）；
  3. git fetch 后检查是否落后远端（落后则中止，避免覆盖他人提交）；
  4. git push <remote> <branch> --tags 一次性推送提交与全部标签；
  5. 打印推送后的状态、最近提交与远端引用。
"@
}

function Fail {
    param([string]$Message)
    Write-Host "[push] $Message" -ForegroundColor Red
    exit 1
}

$scriptArgs = @($args)
$i = 0
while ($i -lt $scriptArgs.Count) {
    $arg = [string]$scriptArgs[$i]
    switch -Regex ($arg) {
        '^(--dry-run|-DryRun)$' { $DryRun = $true }
        '^(--allow-dirty|-AllowDirty)$' { $AllowDirty = $true }
        '^(--remote|-Remote)$' {
            if ($i + 1 -ge $scriptArgs.Count) { Fail "$arg 需要参数" }
            $i++
            $Remote = [string]$scriptArgs[$i]
        }
        '^(--branch|-Branch)$' {
            if ($i + 1 -ge $scriptArgs.Count) { Fail "$arg 需要参数" }
            $i++
            $Branch = [string]$scriptArgs[$i]
        }
        '^(-h|--help)$' {
            Show-Usage
            exit 0
        }
        default {
            Write-Host "[push] 未知参数：$arg" -ForegroundColor Red
            Show-Usage
            exit 2
        }
    }
    $i++
}

function Require-Git {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Fail "未找到 git 命令，请先安装 Git 并加入 PATH。"
    }
}

function Get-GitOutput {
    param([string[]]$GitArgs)
    $output = & git @GitArgs 2>$null
    if ($LASTEXITCODE -ne 0) {
        return $null
    }
    return (($output | Out-String).Trim())
}

function Invoke-GitChecked {
    param([string[]]$GitArgs, [string]$FailureHint = "")
    Write-Host ("[push] git " + ($GitArgs -join " ")) -ForegroundColor Cyan
    & git @GitArgs
    $code = $LASTEXITCODE
    if ($code -ne 0) {
        if ($FailureHint -ne "") {
            Write-Host "[push] $FailureHint" -ForegroundColor Yellow
        }
        Write-Host ("[push] 失败，退出码 {0}" -f $code) -ForegroundColor Red
        exit $code
    }
}

try {
    Require-Git

    if ((Get-GitOutput -GitArgs @("rev-parse", "--is-inside-work-tree")) -ne "true") {
        Fail "当前目录不是 Git 仓库：$Root"
    }

    $currentBranch = Get-GitOutput -GitArgs @("rev-parse", "--abbrev-ref", "HEAD")
    if ($currentBranch -ne $Branch) {
        Fail ("当前分支是 '{0}'，不是目标分支 '{1}'；请先切换分支或使用 --branch {0}。" -f $currentBranch, $Branch)
    }

    $remoteUrl = Get-GitOutput -GitArgs @("remote", "get-url", $Remote)
    if ([string]::IsNullOrEmpty($remoteUrl)) {
        Fail "未找到远端 '$Remote'；请先配置 git remote。"
    }
    Write-Host "[push] 仓库：$Root"
    Write-Host "[push] 远端：$Remote ($remoteUrl)"
    Write-Host "[push] 分支：$Branch"

    $dirty = Get-GitOutput -GitArgs @("status", "--porcelain")
    if (-not [string]::IsNullOrEmpty($dirty)) {
        Write-Host "[push] 工作区存在未提交改动：" -ForegroundColor Yellow
        Write-Host $dirty
        if (-not $AllowDirty) {
            Fail "请先提交/清理改动，或显式传入 --allow-dirty（风险自负）。"
        }
        Write-Host "[push] 已启用 --allow-dirty，继续（未提交改动不会被推送）。" -ForegroundColor Yellow
    }

    Invoke-GitChecked -GitArgs @("fetch", $Remote) -FailureHint "fetch 失败：请检查网络、远端地址或 GitHub 认证（gh auth status / gh auth login）。"

    $remoteRef = "$Remote/$Branch"
    $hasRemoteBranch = -not [string]::IsNullOrEmpty((Get-GitOutput -GitArgs @("rev-parse", "--verify", "--quiet", $remoteRef)))
    $ahead = 0
    $behind = 0
    if ($hasRemoteBranch) {
        $aheadText = Get-GitOutput -GitArgs @("rev-list", "--count", "$remoteRef..HEAD")
        $behindText = Get-GitOutput -GitArgs @("rev-list", "--count", "HEAD..$remoteRef")
        if (-not [string]::IsNullOrEmpty($aheadText)) { $ahead = [int]$aheadText }
        if (-not [string]::IsNullOrEmpty($behindText)) { $behind = [int]$behindText }
    } else {
        $aheadText = Get-GitOutput -GitArgs @("rev-list", "--count", "HEAD")
        if (-not [string]::IsNullOrEmpty($aheadText)) { $ahead = [int]$aheadText }
        Write-Host "[push] 远端尚无分支 '$Branch'（将创建新分支）。" -ForegroundColor Yellow
    }
    Write-Host ("[push] 待推送提交：{0} 个；落后远端：{1} 个" -f $ahead, $behind)
    if ($behind -gt 0) {
        Fail ("本地落后远端 {0} 个提交，请先执行 git pull --rebase {1} {2} 后再推送，避免覆盖远端提交。" -f $behind, $Remote, $Branch)
    }

    $tagsText = Get-GitOutput -GitArgs @("tag", "--list")
    if (-not [string]::IsNullOrEmpty($tagsText)) {
        Write-Host "[push] 本地标签："
        Write-Host $tagsText
    } else {
        Write-Host "[push] 本地没有标签。"
    }

    if ($DryRun) {
        Invoke-GitChecked -GitArgs @("push", "--dry-run", $Remote, $Branch, "--tags") -FailureHint "dry-run 预览失败：请检查认证与网络。"
        Write-Host "[push] dry-run 完成，未实际推送。" -ForegroundColor Green
        exit 0
    }

    Invoke-GitChecked -GitArgs @("push", $Remote, $Branch, "--tags") -FailureHint "推送失败：请检查 GitHub 认证（gh auth status / gh auth login）、网络，或先 git pull --rebase。"

    Write-Host "[push] 推送成功。" -ForegroundColor Green
    & git status --short --branch
    Write-Host "[push] 最近提交："
    & git log --oneline -5
    $remoteHead = Get-GitOutput -GitArgs @("ls-remote", "--heads", $Remote, $Branch)
    if (-not [string]::IsNullOrEmpty($remoteHead)) {
        Write-Host "[push] 远端分支：$remoteHead"
    }
    $remoteTags = Get-GitOutput -GitArgs @("ls-remote", "--tags", $Remote)
    if (-not [string]::IsNullOrEmpty($remoteTags)) {
        Write-Host "[push] 远端标签："
        Write-Host $remoteTags
    }
} finally {
    Pop-Location
}
