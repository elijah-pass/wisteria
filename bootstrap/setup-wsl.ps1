[CmdletBinding()]
param(
    [string]$StateDirectory = (Join-Path (Split-Path -Parent $PSScriptRoot) '.wisteria\wsl')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$distribution = 'WisteriaBuild'
$snapshot = '20261123T000000Z'
$archiveUrl = 'https://raw.githubusercontent.com/debuerreotype/docker-debian-artifacts/865e49bb5782df1fa4b4c4d8d474e3583b67bfda/trixie/oci/blobs/rootfs.tar.gz'
$archiveHash = '133e21d3e00f3d2179ee10bc16a86f143abd8d09d42089b8b8542a3f01c80448'
$wsl = Join-Path $env:SystemRoot 'System32\wsl.exe'

function Invoke-Wsl {
    param([string[]]$Arguments)

    # Native programs can write diagnostics to stderr while succeeding.
    $ErrorActionPreference = 'Continue'
    $PSNativeCommandUseErrorActionPreference = $false
    if ($Arguments[0] -eq '--status') {
        # The Windows stub can emit UTF-16 diagnostics on stderr.
        $output = & $wsl @Arguments 2>&1
        $code = $LASTEXITCODE
        $output | ForEach-Object { $_.ToString().Replace("`0", '') }
    } else {
        & $wsl @Arguments | ForEach-Object { $_.ToString().Replace("`0", '') }
        $code = $LASTEXITCODE
    }
    if ($code -ne 0) {
        throw "wsl.exe $($Arguments[0]) exited with status $code."
    }
}

function Get-WslRegistration {
    # Microsoft documents BasePath here as the location of the distro disk.
    $lxss = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss'
    if (-not (Test-Path -LiteralPath $lxss)) { return }

    foreach ($key in Get-ChildItem -LiteralPath $lxss) {
        if ($key.GetValue('DistributionName') -eq $distribution) {
            [pscustomobject]@{
                Id = $key.PSChildName
                Path = $key.GetValue('BasePath')
                Version = $key.GetValue('Version')
            }
        }
    }
}

function Assert-PlainPath {
    param([string]$Path)

    while ($Path) {
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
        if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Use a setup directory without junctions or symbolic links. Found: $Path"
        }
        $Path = Split-Path -Parent $Path
    }
}

function Save-Registration {
    param([string]$Id)

    $record = [ordered]@{
        Distribution = $distribution
        InstallDirectory = $installDirectory
        ImageSha256 = $archiveHash
        AptSnapshot = $snapshot
        RegistrationId = $Id
    }
    $temporaryRecord = "$receiptPath.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        [IO.File]::WriteAllText($temporaryRecord, ($record | ConvertTo-Json))
        if ([IO.File]::Exists($receiptPath)) {
            [IO.File]::Replace($temporaryRecord, $receiptPath, [NullString]::Value)
        } else {
            [IO.File]::Move($temporaryRecord, $receiptPath)
        }
    } finally {
        if ([IO.File]::Exists($temporaryRecord)) {
            [IO.File]::Delete($temporaryRecord)
        }
    }
}

function Import-BuildHost {
    $runId = [guid]::NewGuid().ToString('N')
    $gzipPath = Join-Path $StateDirectory "$runId.tar.gz"
    $tarPath = Join-Path $StateDirectory "$runId.tar"
    try {
        Write-Host 'Downloading and verifying the pinned Debian root filesystem.'
        Invoke-WebRequest -UseBasicParsing -Uri $archiveUrl -OutFile $gzipPath
        if ((Get-FileHash -Algorithm SHA256 -LiteralPath $gzipPath).Hash -ne $archiveHash) {
            throw 'The downloaded Debian root filesystem does not match its pinned SHA-256.'
        }

        $archive = [IO.File]::OpenRead($gzipPath)
        try {
            $decompressor = [IO.Compression.GZipStream]::new($archive, [IO.Compression.CompressionMode]::Decompress)
            try {
                $tar = [IO.File]::Open($tarPath, [IO.FileMode]::CreateNew)
                try { $decompressor.CopyTo($tar) } finally { $tar.Dispose() }
            } finally { $decompressor.Dispose() }
        } finally { $archive.Dispose() }

        [void][IO.Directory]::CreateDirectory($installDirectory)
        Save-Registration -Id ''
        Write-Host "Importing $distribution as WSL2."
        Invoke-Wsl -Arguments @('--import', $distribution, $installDirectory, $tarPath, '--version', '2')
    } finally {
        [IO.File]::Delete($tarPath)
        [IO.File]::Delete($gzipPath)
    }
}

if ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64') {
    throw 'This build host profile requires 64-bit PowerShell on x64 Windows.'
}
if (-not (Test-Path -LiteralPath $wsl -PathType Leaf)) {
    throw 'WSL2 is required. Enable WSL before running Wisteria build-host setup.'
}
$wslStatus = @()
try {
    Invoke-Wsl -Arguments @('--status') | ForEach-Object { $wslStatus += $_ }
} catch {
    throw "WSL2 must be available before running Wisteria build-host setup.`n$($wslStatus -join "`n")`n$($_.Exception.Message)"
}

if ($StateDirectory -notmatch '^[A-Za-z]:[\\/]') {
    throw 'StateDirectory must be an absolute path on a local Windows drive.'
}
$StateDirectory = [IO.Path]::GetFullPath($StateDirectory).TrimEnd('\', '/')
if ($StateDirectory.Length -le 3) { throw 'Choose a setup directory below the drive root.' }
$installDirectory = Join-Path $StateDirectory 'distribution'
$receiptPath = Join-Path $StateDirectory 'instance.json'
$userSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$setupLock = [Threading.Mutex]::new($false, "Global\WisteriaBuild-$userSid")
$lockHeld = $false
try {
    try { $lockHeld = $setupLock.WaitOne(0) } catch [Threading.AbandonedMutexException] { $lockHeld = $true }
    if (-not $lockHeld) { throw 'Another Wisteria build-host setup is running for this Windows user.' }

    Assert-PlainPath $receiptPath
    Assert-PlainPath (Join-Path $installDirectory 'ext4.vhdx')
    $registration = Get-WslRegistration
    $receipt = $null
    if (Test-Path -LiteralPath $receiptPath) {
        $receipt = Get-Content -Raw -LiteralPath $receiptPath | ConvertFrom-Json
        if ($receipt.Distribution -ne $distribution -or $receipt.InstallDirectory -ne $installDirectory -or
            $receipt.ImageSha256 -ne $archiveHash -or $receipt.AptSnapshot -ne $snapshot) {
            throw "Existing setup record does not match this build host profile: $receiptPath"
        }
    }

    if ($registration -and -not $receipt) {
        throw "A WSL instance named $distribution already exists without a matching setup record."
    }
    if (-not $registration) {
        if ($receipt -and $receipt.RegistrationId) {
            throw "The recorded $distribution instance is missing from WSL."
        }
        if ((Test-Path -LiteralPath $installDirectory) -and
            (Get-ChildItem -LiteralPath $installDirectory -Force | Select-Object -First 1)) {
            throw "The install directory contains files without a matching WSL registration: $installDirectory"
        }
        [void][IO.Directory]::CreateDirectory($StateDirectory)
        Import-BuildHost
        $registration = Get-WslRegistration
    }

    if (-not $registration) { throw "WSL did not register $distribution after import." }
    $registeredDirectory = [string]$registration.Path
    if ($registeredDirectory.StartsWith('\\?\')) { $registeredDirectory = $registeredDirectory.Substring(4) }
    if ($registration.Version -ne 2 -or -not $registration.Id -or
        $registeredDirectory.TrimEnd('\', '/') -ne $installDirectory -or
        ($receipt -and $receipt.RegistrationId -and $receipt.RegistrationId -ne $registration.Id)) {
        throw "The registered $distribution does not match the recorded WSL2 identity and install path."
    }

    $guest = @('--distribution', $distribution, '--user', 'root', '--cd', '/', '--exec')
    if (-not $receipt -or -not $receipt.RegistrationId) {
        $release = Invoke-Wsl -Arguments ($guest + @('/usr/bin/cat', '/etc/os-release'))
        $architecture = Invoke-Wsl -Arguments ($guest + @('/usr/bin/dpkg', '--print-architecture'))
        if ($release -notcontains 'ID=debian' -or $release -notcontains 'VERSION_CODENAME=trixie' -or
            ([string]$architecture).Trim() -ne 'amd64') {
            throw "The imported $distribution is not the expected Debian trixie amd64 guest."
        }
        Save-Registration -Id $registration.Id
    }

    $setup = Invoke-Wsl -Arguments ($guest + @('/usr/bin/wslpath', '-a', '-u', (Join-Path $PSScriptRoot 'setup-host.sh')))
    $check = Invoke-Wsl -Arguments ($guest + @('/usr/bin/wslpath', '-a', '-u', (Join-Path $PSScriptRoot 'check-host.sh')))
    Invoke-Wsl -Arguments ($guest + @('/bin/bash', '--noprofile', '--norc', $setup.Trim(), $snapshot, $check.Trim()))
} finally {
    if ($lockHeld) { $setupLock.ReleaseMutex() }
    $setupLock.Dispose()
}
