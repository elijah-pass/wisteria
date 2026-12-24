# Build the first milestone twice, then compare the evidence. The normal
# path requires two unused names. ReportOnly can revisit a completed pair.
[CmdletBinding()]
param(
    [ValidateRange(1, 2147483647)]
    [int]$Jobs = 4,

    [switch]$ReportOnly,

    [string]$StateDirectory = (Join-Path (Split-Path -Parent $PSScriptRoot) '.wisteria\wsl')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'wsl-common.ps1')

$repo = Split-Path -Parent $PSScriptRoot
$builds = @('build-004', 'build-005')
$jobCount = $Jobs.ToString([Globalization.CultureInfo]::InvariantCulture)

# Git is a Windows-side prerequisite only. Check the committed checkout
# between stages so an edit during a long build cannot silently enter the
# next stage. Include untracked files and exclude the ignored WSL disk.
function Get-BuildRevision {
    $revision = & git -C $repo rev-parse --verify HEAD
    if ($LASTEXITCODE -ne 0 -or $revision -cnotmatch '\A[0-9a-f]{40}\z') {
        throw 'A committed Git checkout is required for milestone verification.'
    }
    $changes = & git -C $repo status --porcelain=v1 --untracked-files=all
    if ($LASTEXITCODE -ne 0 -or $changes) {
        throw 'Commit the build inputs and start with a clean working tree.'
    }
    return $revision
}

$commit = Get-BuildRevision
function Assert-BuildRevision {
    if ((Get-BuildRevision) -cne $commit) {
        throw "The checkout changed during verification. Expected $commit."
    }
}

function Invoke-PairCheck {
    param([string]$Operation, [string]$Name)
    Assert-BuildRevision
    # Reuse the same WSL registration and mutex checks as the package
    # launchers. The Linux helper locks the workspace for each operation.
    Invoke-WisteriaBuildStage -StateDirectory $StateDirectory -ScriptName 'verify-milestone.sh' `
        -StageArguments @($Operation, $Name, $jobCount, $commit)
}

Write-Host "Milestone verification at $commit with $Jobs jobs."
if ($ReportOnly) {
    Invoke-PairCheck -Operation check -Name pair
} else {
    # Check both names before starting either build. Never erase a target
    # or silently resume an earlier attempt in a clean-build comparison.
    Invoke-PairCheck -Operation fresh -Name pair
}

foreach ($name in $builds) {
    Write-Host "Processing $name."
    if (-not $ReportOnly) {
        $parameters = @{ BuildName = $name; StateDirectory = $StateDirectory; Jobs = $Jobs }
        Assert-BuildRevision
        & (Join-Path $PSScriptRoot 'prepare-build.ps1') @parameters
        Invoke-PairCheck -Operation record -Name $name

        # Each launcher owns its package order, tests, logs and checkpoints.
        # A terminating error stops the pair at the failing stage.
        foreach ($stage in @('build-toolchain', 'prepare-chroot', 'build-chroot-tools',
                'finish-bootstrap', 'build-system', 'finish-system', 'configure-system')) {
            Assert-BuildRevision
            Write-Host "Running $stage for $name."
            & (Join-Path $PSScriptRoot "$stage.ps1") @parameters
        }
        Assert-BuildRevision
        & (Join-Path $PSScriptRoot 'verify-chapter9.ps1') -BuildName $name -StateDirectory $StateDirectory
        Assert-BuildRevision
        & (Join-Path $PSScriptRoot 'set-release.ps1') -BuildName $name -Codename wisteria -StateDirectory $StateDirectory
    }

    # The shared system runner validates all six receipts and runs the
    # probe against a private overlay of the finished target.
    Assert-BuildRevision
    Invoke-WisteriaBuildStage -StateDirectory $StateDirectory -ScriptName 'build-system.sh' `
        -StageArguments @($name, $jobCount, '--acceptance', $commit)
}

Invoke-PairCheck -Operation compare -Name pair
