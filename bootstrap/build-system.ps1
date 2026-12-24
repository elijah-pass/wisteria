# Build the implemented Chapter 8 package prefix from a completed Chapter 7
# backup boundary. Through optionally stops at one exact package ID.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z')]
    [string]$BuildName,

    [ValidateRange(0, 2147483647)]
    [int]$Jobs = 0,

    [ValidatePattern('\A08-(0[3-9]|[1-7][0-9]|8[0-2])-[a-z0-9][a-z0-9+-]*\z')]
    [string]$Through,

    [string]$StateDirectory = (Join-Path (Split-Path -Parent $PSScriptRoot) '.wisteria\wsl')
)

# Reuse the pinned guest registration identity and Windows launcher mutex.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'wsl-common.ps1')

$stageArguments = @($BuildName, $Jobs.ToString([Globalization.CultureInfo]::InvariantCulture))
if ($Through) { $stageArguments += $Through }

Write-Host "Building Chapter 8 system packages for $BuildName in $distribution."
Invoke-WisteriaBuildStage -StateDirectory $StateDirectory -ScriptName 'build-system.sh' `
    -StageArguments $stageArguments
