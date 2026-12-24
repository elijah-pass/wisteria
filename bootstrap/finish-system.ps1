# Complete Chapter 8 cleanup after all 80 packages have been verified.
# The host runner checkpoints the named target before removing test files,
# obsolete compiler paths, Libtool archives and the temporary tester account.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z')]
    [string]$BuildName,

    [ValidateRange(0, 2147483647)]
    [int]$Jobs = 0,

    [string]$StateDirectory = (Join-Path (Split-Path -Parent $PSScriptRoot) '.wisteria\wsl')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'wsl-common.ps1')

# Share the package runner's registration checks, workspace lock, receipt
# and recovery procedure. An already finalized build is verified again.
$stageArguments = @($BuildName, $Jobs.ToString([Globalization.CultureInfo]::InvariantCulture), '--finalize')
Write-Host "Finishing Chapter 8 for $BuildName in $distribution."
Invoke-WisteriaBuildStage -StateDirectory $StateDirectory -ScriptName 'build-system.sh' `
    -StageArguments $stageArguments
