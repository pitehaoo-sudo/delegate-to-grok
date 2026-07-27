[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet("Check", "Implement", "Approve", "Release")]
    [string]$Action = "Check",

    [string]$RepoPath = (Get-Location).Path,
    [string]$TaskFile,
    [string]$ApprovalFile,

    [ValidateSet("GitHub", "Vps", "Both")]
    [string]$ReleaseTarget = "Both",

    [ValidateRange(5, 240)]
    [int]$ApprovalMinutes = 120,

    [ValidateRange(1, 500)]
    [int]$MaxTurns = 80,

    [switch]$Headless,
    [switch]$AllowDirty,
    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Get-ExecutablePath {
    param([Parameter(Mandatory)][string]$Name)

    $command = Get-Command $Name -ErrorAction SilentlyContinue
    if ($null -eq $command) {
        throw "Required executable '$Name' was not found on PATH."
    }
    return $command.Source
}

function Resolve-Repository {
    param([Parameter(Mandatory)][string]$Path)

    $resolved = (Resolve-Path -LiteralPath $Path).Path
    $output = & $script:GitPath -C $resolved rev-parse --show-toplevel 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "'$resolved' is not inside a Git repository: $($output -join [Environment]::NewLine)"
    }
    return [IO.Path]::GetFullPath(($output | Select-Object -Last 1).Trim())
}

function Get-GitOutput {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string[]]$Arguments
    )

    $output = & $script:GitPath -C $Repository @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "git $($Arguments -join ' ') failed: $($output -join [Environment]::NewLine)"
    }
    return ($output -join [Environment]::NewLine).Trim()
}

function Get-WorkingTreeStatus {
    param([Parameter(Mandatory)][string]$Repository)
    return Get-GitOutput -Repository $Repository -Arguments @(
        "status", "--porcelain=v1", "--untracked-files=all"
    )
}

function Resolve-RequiredFile {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Label
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw "$Label is required."
    }
    $resolved = Resolve-Path -LiteralPath $Path -ErrorAction SilentlyContinue
    if ($null -eq $resolved -or -not (Test-Path -LiteralPath $resolved.Path -PathType Leaf)) {
        throw "$Label '$Path' does not exist or is not a file."
    }
    return $resolved.Path
}

function Quote-DisplayArgument {
    param([Parameter(Mandatory)][string]$Value)
    if ($Value -notmatch '[\s"]') {
        return $Value
    }
    return '"' + ($Value -replace '"', '\"') + '"'
}

function Invoke-Grok {
    param(
        [Parameter(Mandatory)][string]$Repository,
        [Parameter(Mandatory)][string]$ResolvedTaskFile,
        [Parameter(Mandatory)][ValidateSet("Implement", "Release")][string]$Mode
    )

    $implementationRules = @"
Execute the supplied implementation task exactly. You may edit files and run local validation.
Do not push or publish Git changes. Do not deploy, use SSH/SCP/rsync, access a VPS, or mutate any remote service.
Do not weaken tests or security controls to make validation pass.
At the end, report changed files, commands run, test results, and remaining risks truthfully.
"@

    $releaseRules = @"
Execute only the supplied release task for the already validated commit.
Do not change source code or rewrite history. Stop on any unexpected commit, dirty tree, failed check, or unclear target.
Report the pushed commit, deployment commands, health checks, and rollback status truthfully.
"@

    $arguments = @(
        "--cwd", $Repository,
        "--always-approve",
        "--max-turns", $MaxTurns.ToString(),
        "--reasoning-effort", "high",
        "--no-plan"
    )

    if ($Mode -eq "Implement") {
        $arguments += @(
            "--sandbox", "workspace",
            "--rules", $implementationRules,
            "--deny", "Bash(git push)",
            "--deny", "Bash(git push *)",
            "--deny", "Bash(gh *)",
            "--deny", "Bash(ssh *)",
            "--deny", "Bash(scp *)",
            "--deny", "Bash(rsync *)",
            "--deny", "Bash(kubectl *)",
            "--deny", "Bash(helm *)",
            "--deny", "Bash(docker push *)",
            "--deny", "Bash(*deploy*)",
            "--deny", "Bash(rm -rf *)",
            "--deny", "Bash(Remove-Item *-Recurse*)",
            "--deny", "MCPTool(*)"
        )
    } else {
        $arguments += @(
            "--sandbox", "off",
            "--rules", $releaseRules,
            "--deny", "Bash(git reset --hard*)",
            "--deny", "Bash(git push --force*)",
            "--deny", "Bash(git push -f*)",
            "--deny", "Bash(rm -rf *)",
            "--deny", "Bash(Remove-Item *-Recurse*)"
        )
    }

    if ($Headless) {
        $arguments += @(
            "--prompt-file", $ResolvedTaskFile,
            "--output-format", "plain"
        )
    } else {
        $arguments += @(
            "--minimal",
            "Read and execute the task file at '$ResolvedTaskFile'. When finished, wait for review; use /quit to return control to Codex."
        )
    }

    if ($DryRun) {
        $display = @($script:GrokPath) + $arguments | ForEach-Object {
            Quote-DisplayArgument -Value $_
        }
        Write-Output ($display -join " ")
        return
    }

    Write-Host "Starting Grok $Mode in: $Repository" -ForegroundColor Cyan
    if (-not $Headless) {
        Write-Host "After Grok finishes, type /quit so Codex can validate the repository." -ForegroundColor Yellow
    }

    & $script:GrokPath @arguments
    if ($LASTEXITCODE -ne 0) {
        throw "Grok exited with code $LASTEXITCODE."
    }
}

$script:GrokPath = Get-ExecutablePath -Name "grok.exe"
$script:GitPath = Get-ExecutablePath -Name "git.exe"

if ($Action -eq "Check") {
    & $script:GrokPath --version
    if ($LASTEXITCODE -ne 0) {
        throw "Unable to run Grok."
    }
    & $script:GrokPath models
    if ($LASTEXITCODE -ne 0) {
        throw "Grok is installed but not authenticated. Run 'grok login' in the terminal."
    }
    return
}

$repository = Resolve-Repository -Path $RepoPath

if ($Action -eq "Implement") {
    $resolvedTask = Resolve-RequiredFile -Path $TaskFile -Label "TaskFile"
    $status = Get-WorkingTreeStatus -Repository $repository
    if (-not $AllowDirty -and -not [string]::IsNullOrWhiteSpace($status)) {
        throw "The repository is dirty. Codex must inspect existing changes before rerunning with -AllowDirty.`n$status"
    }
    Invoke-Grok -Repository $repository -ResolvedTaskFile $resolvedTask -Mode "Implement"
    return
}

if ($Action -eq "Approve") {
    $status = Get-WorkingTreeStatus -Repository $repository
    if (-not [string]::IsNullOrWhiteSpace($status)) {
        throw "Release approval requires a clean working tree.`n$status"
    }

    $commit = Get-GitOutput -Repository $repository -Arguments @("rev-parse", "HEAD")
    if ([string]::IsNullOrWhiteSpace($ApprovalFile)) {
        $approvalDirectory = Join-Path ([IO.Path]::GetTempPath()) "codex-grok-approvals"
        [IO.Directory]::CreateDirectory($approvalDirectory) | Out-Null
        $repoName = Split-Path -Leaf $repository
        $stamp = [DateTimeOffset]::UtcNow.ToString("yyyyMMddTHHmmssZ")
        $ApprovalFile = Join-Path $approvalDirectory "$repoName-$stamp.json"
    } else {
        $approvalDirectory = Split-Path -Parent ([IO.Path]::GetFullPath($ApprovalFile))
        if (-not [string]::IsNullOrWhiteSpace($approvalDirectory)) {
            [IO.Directory]::CreateDirectory($approvalDirectory) | Out-Null
        }
    }

    $approval = [ordered]@{
        schemaVersion = 1
        repository = $repository
        commit = $commit
        scopes = @("github", "vps")
        issuedAtUtc = [DateTimeOffset]::UtcNow.ToString("o")
        expiresAtUtc = [DateTimeOffset]::UtcNow.AddMinutes($ApprovalMinutes).ToString("o")
    }
    $approval | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $ApprovalFile -Encoding UTF8
    Write-Output ([IO.Path]::GetFullPath($ApprovalFile))
    return
}

$resolvedReleaseTask = Resolve-RequiredFile -Path $TaskFile -Label "TaskFile"
$resolvedApproval = Resolve-RequiredFile -Path $ApprovalFile -Label "ApprovalFile"
$approvalData = Get-Content -LiteralPath $resolvedApproval -Raw | ConvertFrom-Json

if ($approvalData.schemaVersion -ne 1) {
    throw "Unsupported approval schema."
}
if (-not [string]::Equals(
        [IO.Path]::GetFullPath([string]$approvalData.repository),
        $repository,
        [StringComparison]::OrdinalIgnoreCase
    )) {
    throw "Approval repository does not match the requested repository."
}

$currentCommit = Get-GitOutput -Repository $repository -Arguments @("rev-parse", "HEAD")
if (-not [string]::Equals([string]$approvalData.commit, $currentCommit, [StringComparison]::OrdinalIgnoreCase)) {
    throw "Approval commit does not match HEAD. Revalidate and create a new approval."
}

$expiry = [DateTimeOffset]::Parse([string]$approvalData.expiresAtUtc)
if ($expiry -le [DateTimeOffset]::UtcNow) {
    throw "Release approval has expired."
}

$requiredScopes = switch ($ReleaseTarget) {
    "GitHub" { @("github") }
    "Vps" { @("vps") }
    default { @("github", "vps") }
}
$approvedScopes = @($approvalData.scopes | ForEach-Object { ([string]$_).ToLowerInvariant() })
foreach ($scope in $requiredScopes) {
    if ($approvedScopes -notcontains $scope) {
        throw "Release approval does not include scope '$scope'."
    }
}

$releaseStatus = Get-WorkingTreeStatus -Repository $repository
if (-not [string]::IsNullOrWhiteSpace($releaseStatus)) {
    throw "Release requires a clean working tree.`n$releaseStatus"
}

Invoke-Grok -Repository $repository -ResolvedTaskFile $resolvedReleaseTask -Mode "Release"
