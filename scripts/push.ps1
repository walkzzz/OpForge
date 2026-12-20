#requires -Version 5.1
<#
.SYNOPSIS
opforge local push script (Windows PowerShell)

.DESCRIPTION
Checks the working tree and branch, fetches the remote, then pushes the
current branch and all local tags in one command:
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
opforge push script

Usage:
  .\scripts\push.cmd [options]

Options (PowerShell style and GNU style are both accepted):
  --dry-run / -DryRun          Preview refs without pushing
  --allow-dirty / -AllowDirty  Allow uncommitted changes (not recommended)
  --remote <name> / -Remote <name>   Remote name (default: origin)
  --branch <name> / -Branch <name>   Branch name (default: main)
  -h, --help                   Show this help

Behavior:
  1. Validate git, repository, current branch and remote.
  2. Abort if the working tree has uncommitted changes (unless --allow-dirty).
  3. Fetch remote and abort if local is behind remote (no force push).
  4. Push branch and all tags together: git push <remote> <branch> --tags.
  5. Print status, recent commits and remote refs after success.
"@
}

function Fail {
    param([string]$Message)
    Write-Host ("[push] " + $Message) -ForegroundColor Red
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
            if ($i + 1 -ge $scriptArgs.Count) { Fail ($arg + " requires a value") }
            $i++
            $Remote = [string]$scriptArgs[$i]
        }
        '^(--branch|-Branch)$' {
            if ($i + 1 -ge $scriptArgs.Count) { Fail ($arg + " requires a value") }
            $i++
            $Branch = [string]$scriptArgs[$i]
        }
        '^(-h|--help)$' {
            Show-Usage
            exit 0
        }
        default {
            Write-Host ("[push] Unknown argument: " + $arg) -ForegroundColor Red
            Show-Usage
            exit 2
        }
    }
    $i++
}

function Require-Git {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Fail "git command not found; install Git and add it to PATH."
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
            Write-Host ("[push] " + $FailureHint) -ForegroundColor Yellow
        }
        Write-Host ("[push] Failed with exit code " + $code) -ForegroundColor Red
        exit $code
    }
}

try {
    Require-Git

    if ((Get-GitOutput -GitArgs @("rev-parse", "--is-inside-work-tree")) -ne "true") {
        Fail ("Not a git repository: " + $Root)
    }

    $currentBranch = Get-GitOutput -GitArgs @("rev-parse", "--abbrev-ref", "HEAD")
    if ($currentBranch -ne $Branch) {
        Fail ("Current branch is '" + $currentBranch + "', not '" + $Branch + "'; switch branch or pass --branch " + $currentBranch + ".")
    }

    $remoteUrl = Get-GitOutput -GitArgs @("remote", "get-url", $Remote)
    if ([string]::IsNullOrEmpty($remoteUrl)) {
        Fail ("Remote '" + $Remote + "' not found; configure git remote first.")
    }
    Write-Host ("[push] Repo: " + $Root)
    Write-Host ("[push] Remote: " + $Remote + " (" + $remoteUrl + ")")
    Write-Host ("[push] Branch: " + $Branch)

    $dirty = Get-GitOutput -GitArgs @("status", "--porcelain")
    if (-not [string]::IsNullOrEmpty($dirty)) {
        Write-Host "[push] Working tree has uncommitted changes:" -ForegroundColor Yellow
        Write-Host $dirty
        if (-not $AllowDirty) {
            Fail "Commit or clean changes first, or pass --allow-dirty (use with caution)."
        }
        Write-Host "[push] --allow-dirty enabled; continuing (uncommitted changes are not pushed)." -ForegroundColor Yellow
    }

    Invoke-GitChecked -GitArgs @("fetch", $Remote) -FailureHint "fetch failed: check network, remote URL, or GitHub auth (gh auth status / gh auth login)."

    $remoteRef = $Remote + "/" + $Branch
    $hasRemoteBranch = -not [string]::IsNullOrEmpty((Get-GitOutput -GitArgs @("rev-parse", "--verify", "--quiet", $remoteRef)))
    $ahead = 0
    $behind = 0
    if ($hasRemoteBranch) {
        $aheadText = Get-GitOutput -GitArgs @("rev-list", "--count", $remoteRef + "..HEAD")
        $behindText = Get-GitOutput -GitArgs @("rev-list", "--count", "HEAD.." + $remoteRef)
        if (-not [string]::IsNullOrEmpty($aheadText)) { $ahead = [int]$aheadText }
        if (-not [string]::IsNullOrEmpty($behindText)) { $behind = [int]$behindText }
    } else {
        $aheadText = Get-GitOutput -GitArgs @("rev-list", "--count", "HEAD")
        if (-not [string]::IsNullOrEmpty($aheadText)) { $ahead = [int]$aheadText }
        Write-Host ("[push] Remote branch '" + $Branch + "' does not exist yet (will create it).") -ForegroundColor Yellow
    }
    Write-Host ("[push] Commits ahead: " + $ahead + ", behind: " + $behind)
    if ($behind -gt 0) {
        Fail ("Local branch is behind remote by " + $behind + " commit(s); run 'git pull --rebase " + $Remote + " " + $Branch + "' before pushing.")
    }

    $tagsText = Get-GitOutput -GitArgs @("tag", "--list")
    if (-not [string]::IsNullOrEmpty($tagsText)) {
        Write-Host "[push] Local tags:"
        Write-Host $tagsText
    } else {
        Write-Host "[push] No local tags."
    }

    if ($DryRun) {
        Invoke-GitChecked -GitArgs @("push", "--dry-run", $Remote, $Branch, "--tags") -FailureHint "dry-run failed: check GitHub auth and network."
        Write-Host "[push] dry-run finished; nothing was pushed." -ForegroundColor Green
        exit 0
    }

    Invoke-GitChecked -GitArgs @("push", $Remote, $Branch, "--tags") -FailureHint "push failed: check GitHub auth (gh auth status / gh auth login), network, or run git pull --rebase first."

    Write-Host "[push] Push succeeded." -ForegroundColor Green
    & git status --short --branch
    Write-Host "[push] Recent commits:"
    & git log --oneline -5
    $remoteHead = Get-GitOutput -GitArgs @("ls-remote", "--heads", $Remote, $Branch)
    if (-not [string]::IsNullOrEmpty($remoteHead)) {
        Write-Host ("[push] Remote branch: " + $remoteHead)
    }
    $remoteTags = Get-GitOutput -GitArgs @("ls-remote", "--tags", $Remote)
    if (-not [string]::IsNullOrEmpty($remoteTags)) {
        Write-Host "[push] Remote tags:"
        Write-Host $remoteTags
    }
} finally {
    Pop-Location
}
