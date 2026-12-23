# Build the eight additional temporary tools in Chapter 7 using a prepared
# chroot. Through optionally stops after a named package in the pinned plan.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z')]
    [string]$BuildName,

    [ValidateRange(0, 2147483647)]
    [int]$Jobs = 0,

    [ValidatePattern('\A07-(0[789]|1[0-4])-[a-z0-9][a-z0-9+-]*\z')]
    [string]$Through,

    [string]$StateDirectory = (Join-Path (Split-Path -Parent $PSScriptRoot) '.wisteria\wsl')
)

# Phase 1 and Phase 2 share one guest runner, receipt and workspace lock.
# The --packages argument selects Phase 2 and requires a completed Phase 1.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'wsl-common.ps1')

$stageArguments = @($BuildName, $Jobs.ToString([Globalization.CultureInfo]::InvariantCulture), '--packages')
if ($Through) { $stageArguments += $Through }

Write-Host "Building Chapter 7 temporary tools for $BuildName in $distribution."
Invoke-WisteriaBuildStage -StateDirectory $StateDirectory -ScriptName 'prepare-chroot.sh' `
    -StageArguments $stageArguments
