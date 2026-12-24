# Finish LFS §11.1 on a named build. Both release files use the same
# explicit codename, so repeating this command can verify the same identity.
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true, Position = 0)]
    [ValidatePattern('\A[A-Za-z0-9][A-Za-z0-9_-]{0,63}\z')]
    [string]$BuildName,

    [Parameter(Mandatory = $true)]
    [ValidateScript({ $_ -cmatch '\A[a-z][a-z0-9-]{0,31}\z' })]
    [string]$Codename,

    [string]$StateDirectory = (Join-Path (Split-Path -Parent $PSScriptRoot) '.wisteria\wsl')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'wsl-common.ps1')

# Pass the codename as an individual argument. The shared launcher checks
# the registered WSL instance and holds the Windows mutex for the whole run.
Write-Host "Setting LFS release metadata for $BuildName in $distribution with codename $Codename."
Invoke-WisteriaBuildStage -StateDirectory $StateDirectory -ScriptName 'build-system.sh' `
    -StageArguments @($BuildName, '0', '--set-release', $Codename)
