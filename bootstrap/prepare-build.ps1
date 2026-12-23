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

if ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64') {
    throw 'This build host profile requires 64-bit PowerShell on x64 Windows.'
}
if (-not (Test-Path -LiteralPath $wsl -PathType Leaf)) {
    throw 'WSL2 is required. Enable WSL and run bootstrap\setup-wsl.ps1 first.'
}

# Use the same absolute state directory as host setup. The receipt identifies
# the specific WSL registration, including its disk path and pinned inputs.
# TrimEnd removes trailing separators so the recorded and requested paths use
# the same format even if the caller includes a trailing backslash.
if ($StateDirectory -notmatch '^[A-Za-z]:[\\/]') {
    throw 'StateDirectory must be an absolute path on a local Windows drive.'
}
$StateDirectory = [IO.Path]::GetFullPath($StateDirectory).TrimEnd('\', '/')
if ($StateDirectory.Length -le 3) { throw 'Choose a setup directory below the drive root.' }
$installDirectory = Join-Path $StateDirectory 'distribution'
$receiptPath = Join-Path $StateDirectory 'instance.json'

# Acquire the same named mutex used by setup-wsl.ps1. This keeps the host from
# being provisioned by one launcher while another uses it to prepare a build.
# WaitOne(0) acquires the mutex immediately or returns false if it is in use.
$userSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$setupLock = [Threading.Mutex]::new($false, "Global\WisteriaBuild-$userSid")
$lockHeld = $false
try {
    try { $lockHeld = $setupLock.WaitOne(0) } catch [Threading.AbandonedMutexException] { $lockHeld = $true }
    if (-not $lockHeld) { throw 'Another Wisteria host setup or build preparation is running for this Windows user.' }

    # Require a completed Windows-side host registration. Reject symlinks and
    # junctions in the state paths, then compare the registration with its receipt.
    Assert-PlainPath $receiptPath
    Assert-PlainPath (Join-Path $installDirectory 'ext4.vhdx')
    $receipt = Read-WslReceipt -ReceiptPath $receiptPath -InstallDirectory $installDirectory
    if (-not $receipt -or -not $receipt.RegistrationId) {
        throw 'Complete Wisteria build-host setup with bootstrap\setup-wsl.ps1 before preparing a build.'
    }
    $registration = Get-WslRegistration
    if (-not $registration) { throw "The recorded $distribution instance is missing from WSL." }
    Assert-WslRegistration -Registration $registration -Receipt $receipt -InstallDirectory $installDirectory

    # Always select the managed distribution and Linux root user explicitly.
    # The guest script verifies the host setup and handles Linux permissions.
    # --exec invokes the given program directly, avoiding the default shell.
    $guest = @('--distribution', $distribution, '--user', 'root', '--cd', '/', '--exec')
    $scriptPath = Join-Path $PSScriptRoot 'prepare-build.sh'
    # Convert the Windows repository path to its absolute Linux equivalent.
    # wslpath handles drive mounts and paths containing spaces.
    $linuxScriptPath = Invoke-Wsl -Arguments ($guest + @('/usr/bin/wslpath', '-a', '-u', $scriptPath))

    # Remove environment variables that tell noninteractive shells to load
    # startup scripts. Bash's options disable its normal profile and rc files.
    # The build name and job count are separate arguments, never shell code.
    Write-Host "Preparing $BuildName in $distribution."
    Invoke-Wsl -Arguments ($guest + @('/usr/bin/env', '-u', 'BASH_ENV', '-u', 'ENV',
        '/bin/bash', '--noprofile', '--norc', $linuxScriptPath.Trim(), $BuildName,
        $Jobs.ToString([Globalization.CultureInfo]::InvariantCulture)))
} finally {
    # Release the mutex and its .NET handle even if WSL returns an error.
    if ($lockHeld) { $setupLock.ReleaseMutex() }
    $setupLock.Dispose()
}
