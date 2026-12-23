# Enter the Chapter 7 preparation phase for an existing named build. The
# guest runner handles the ownership change, isolated mounts and verification.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z')]
    [string]$BuildName,

    [ValidateRange(0, 2147483647)]
    [int]$Jobs = 0,

    [string]$StateDirectory = (Join-Path (Split-Path -Parent $PSScriptRoot) '.wisteria\wsl')
)

# Use the existing WSL registration receipt and Windows mutex. Invoking the
# Linux runner through this helper also explicitly selects root in our guest.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'wsl-common.ps1')

Write-Host "Preparing the Chapter 7 chroot for $BuildName in $distribution."
Invoke-WisteriaBuildStage -StateDirectory $StateDirectory -ScriptName 'prepare-chroot.sh' `
    -StageArguments @($BuildName, $Jobs.ToString([Globalization.CultureInfo]::InvariantCulture))
