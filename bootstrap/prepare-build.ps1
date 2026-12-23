# Start Section 1 from Windows. The build name identifies a target directory
# inside the managed WSL2 guest. Jobs sets the parallel build limit for the
# temporary tools, with 0 selecting the guest's available logical CPUs.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z')]
    [string]$BuildName,

    [ValidateRange(0, 2147483647)]
    [int]$Jobs = 0,

    [string]$StateDirectory = (Join-Path (Split-Path -Parent $PSScriptRoot) '.wisteria\wsl')
)

# Fail on unset variables and PowerShell errors. Dot-sourcing the common file
# makes the same pinned profile and WSL helpers available as during host setup.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'wsl-common.ps1')

# Share host identity validation and guest execution with later build stages.
# Format the job count consistently regardless of the Windows locale.
Write-Host "Preparing $BuildName in $distribution."
Invoke-WisteriaBuildStage -StateDirectory $StateDirectory -ScriptName 'prepare-build.sh' `
    -StageArguments @($BuildName, $Jobs.ToString([Globalization.CultureInfo]::InvariantCulture))
