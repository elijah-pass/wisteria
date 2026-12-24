# Verify the completed Chapter 9 configuration from Windows. This command
# requires a ready receipt and runs the probes in a disposable chroot view.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z')]
    [string]$BuildName,

    [string]$StateDirectory = (Join-Path (Split-Path -Parent $PSScriptRoot) '.wisteria\wsl')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'wsl-common.ps1')

# Use the same registered guest, Windows mutex and named build as the
# configuration command. Zero lets the shared runner select the CPU count.
Write-Host "Verifying Chapter 9 for $BuildName in $distribution."
Invoke-WisteriaBuildStage -StateDirectory $StateDirectory -ScriptName 'build-system.sh' `
    -StageArguments @($BuildName, '0', '--verify-chapter9')
