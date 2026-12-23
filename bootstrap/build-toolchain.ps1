# Build Chapters 5–6 from Windows using a previously prepared named target.
# Through optionally stops at an exact recipe ID, after committing that step.
# A later invocation with the same build name continues from its receipt.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z')]
    [string]$BuildName,

    [ValidateRange(0, 2147483647)]
    [int]$Jobs = 0,

    [ValidatePattern('\A0[56]-[0-9]{2}-[a-z0-9][a-z0-9+-]*\z')]
    [string]$Through,

    [string]$StateDirectory = (Join-Path (Split-Path -Parent $PSScriptRoot) '.wisteria\wsl')
)

# Fail on unset variables and PowerShell errors. Reuse the same pinned WSL
# identity, mutex and root invocation that the preparation launcher uses.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'wsl-common.ps1')

$stageArguments = @($BuildName, $Jobs.ToString([Globalization.CultureInfo]::InvariantCulture))
if ($Through) { $stageArguments += $Through }

Write-Host "Building the temporary toolchain and tools for $BuildName in $distribution."
Invoke-WisteriaBuildStage -StateDirectory $StateDirectory -ScriptName 'build-toolchain.sh' `
    -StageArguments $stageArguments
