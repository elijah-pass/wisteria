# Configure the named target's locale, Readline and login shells from Windows.
# The shared runner validates Chapter 8 before opening a Section 5 checkpoint.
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

# Keep the guest arguments separate so a build name is never interpreted as
# shell code. A zero job count lets the shared launcher select nproc.
$stageArguments = @($BuildName, $Jobs.ToString([Globalization.CultureInfo]::InvariantCulture), '--configure-shell')
Write-Host "Configuring Chapter 9 shell settings for $BuildName in $distribution."
Invoke-WisteriaBuildStage -StateDirectory $StateDirectory -ScriptName 'build-system.sh' `
    -StageArguments $stageArguments
