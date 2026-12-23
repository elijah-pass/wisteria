# Complete Chapter 7 cleanup and retain a permanent compressed backup of
# the temporary system before starting the Chapter 8 package builds.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z')]
    [string]$BuildName,

    [ValidateRange(0, 2147483647)]
    [int]$Jobs = 0,

    [string]$StateDirectory = (Join-Path (Split-Path -Parent $PSScriptRoot) '.wisteria\wsl')
)

# All three Section 3 launchers share the named WSL instance, workspace
# lock and receipt. --finalize requires every Chapter 7 package to be ready.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'wsl-common.ps1')

$stageArguments = @($BuildName, $Jobs.ToString([Globalization.CultureInfo]::InvariantCulture), '--finalize')
Write-Host "Finishing Chapter 7 and saving the temporary system for $BuildName in $distribution."
Invoke-WisteriaBuildStage -StateDirectory $StateDirectory -ScriptName 'prepare-chroot.sh' `
    -StageArguments $stageArguments
