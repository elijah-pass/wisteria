# Explicitly discard Chapter 8 filesystem progress and restore the
# verified permanent Chapter 7 backup at the named build's original path.
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z')]
    [string]$BuildName,

    [string]$StateDirectory = (Join-Path (Split-Path -Parent $PSScriptRoot) '.wisteria\wsl')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'wsl-common.ps1')

# This is a deliberate reset of installed Chapter 8 files. PowerShell's
# standard confirmation and WhatIf support make the destructive scope clear.
# The permanent Chapter 7 archive and all external logs are retained.
if ($PSCmdlet.ShouldProcess("$distribution build $BuildName", 'Restore Chapter 7 backup and reset Chapter 8 progress')) {
    Invoke-WisteriaBuildStage -StateDirectory $StateDirectory -ScriptName 'build-system.sh' `
        -StageArguments @($BuildName, '0', '--restore-bootstrap')
}
