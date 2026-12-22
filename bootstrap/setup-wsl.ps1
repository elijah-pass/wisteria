# The Windows-side entry point locates or imports the pinned Debian WSL2 guest,
# then calls the Bash provisioner inside it. CmdletBinding enables common
# PowerShell parameters. The repository-relative default uses the parent of
# $PSScriptRoot (the directory containing this script).
[CmdletBinding()]
param(
    [string]$StateDirectory = (Join-Path (Split-Path -Parent $PSScriptRoot) '.wisteria\wsl')
)

# Strict mode catches issues such as unset variables and missing properties.
# Stop turns PowerShell's normally non-terminating errors into exceptions.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# The guest name, exact root filesystem archive, SHA-256, and APT snapshot
# together define the selected build-host profile. Use Windows' own wsl.exe.
$distribution = 'WisteriaBuild'
$snapshot = '20261123T000000Z'
$archiveUrl = 'https://raw.githubusercontent.com/debuerreotype/docker-debian-artifacts/865e49bb5782df1fa4b4c4d8d474e3583b67bfda/trixie/oci/blobs/rootfs.tar.gz'
$archiveHash = '133e21d3e00f3d2179ee10bc16a86f143abd8d09d42089b8b8542a3f01c80448'
$wsl = Join-Path $env:SystemRoot 'System32\wsl.exe'

function Invoke-Wsl {
    param([string[]]$Arguments)

    # Native programs can write diagnostics to stderr while succeeding.
    # Handle the process exit code ourselves so a diagnostic alone is tolerated.
    $ErrorActionPreference = 'Continue'
    $PSNativeCommandUseErrorActionPreference = $false
    # & calls the executable, and @Arguments splats its individual arguments.
    if ($Arguments[0] -eq '--status') {
        # The Windows stub can emit UTF-16 diagnostics on stderr.
        # Merge stderr into stdout for status so the caller can report it.
        $output = & $wsl @Arguments 2>&1
        $code = $LASTEXITCODE
        $output | ForEach-Object { $_.ToString().Replace("`0", '') }
    } else {
        # Return stdout for Linux commands and let their stderr reach the console.
        # WSL can emit NUL characters when PowerShell captures UTF-16 output.
        & $wsl @Arguments | ForEach-Object { $_.ToString().Replace("`0", '') }
        $code = $LASTEXITCODE
    }
    # LASTEXITCODE holds the native program's exit status. Turn failures into
    # PowerShell exceptions so callers can stop setup or report useful context.
    if ($code -ne 0) {
        throw "wsl.exe $($Arguments[0]) exited with status $code."
    }
}

function Get-WslRegistration {
    # Microsoft documents BasePath here as the location of the distro disk.
    # HKCU is the current user's registry, where this user's WSL registrations live.
    $lxss = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss'
    if (-not (Test-Path -LiteralPath $lxss)) { return }

    foreach ($key in Get-ChildItem -LiteralPath $lxss) {
        if ($key.GetValue('DistributionName') -eq $distribution) {
            # Each registration key is named by its ID. Return a PowerShell object
            # with the ID, disk directory, and WSL version for later comparison.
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

    # Walk from the requested path up through its parents. LiteralPath avoids
    # wildcard expansion, and missing paths are fine during initial setup.
    while ($Path) {
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
        # -band tests the ReparsePoint attribute, which covers symlinks and
        # junctions that could redirect setup writes to a different location.
        if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Use a setup directory without junctions or symbolic links. Found: $Path"
        }
        $Path = Split-Path -Parent $Path
    }
}

function Save-Registration {
    param([string]$Id)

    # The receipt ties the managed WSL instance to its selected location and
    # pinned inputs. An empty registration ID marks an import still in progress.
    # An ordered hashtable gives the resulting JSON a consistent field order.
    $record = [ordered]@{
        Distribution = $distribution
        InstallDirectory = $installDirectory
        ImageSha256 = $archiveHash
        AptSnapshot = $snapshot
        RegistrationId = $Id
    }
    # NewGuid creates a unique name for the temporary receipt beside its target.
    $temporaryRecord = "$receiptPath.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        # Write the complete JSON first, then replace or move it into place.
        [IO.File]::WriteAllText($temporaryRecord, ($record | ConvertTo-Json))
        if ([IO.File]::Exists($receiptPath)) {
            # NullString passes a null backup filename to the .NET method.
            [IO.File]::Replace($temporaryRecord, $receiptPath, [NullString]::Value)
        } else {
            [IO.File]::Move($temporaryRecord, $receiptPath)
        }
    } finally {
        # finally also runs when an exception interrupts the receipt write.
        if ([IO.File]::Exists($temporaryRecord)) {
            [IO.File]::Delete($temporaryRecord)
        }
    }
}

function Import-BuildHost {
    # Give the downloaded gzip archive and its unpacked tar file unique names
    # in the setup state directory to isolate each import attempt.
    $runId = [guid]::NewGuid().ToString('N')
    $gzipPath = Join-Path $StateDirectory "$runId.tar.gz"
    $tarPath = Join-Path $StateDirectory "$runId.tar"
    try {
        Write-Host 'Downloading and verifying the pinned Debian root filesystem.'
        Invoke-WebRequest -UseBasicParsing -Uri $archiveUrl -OutFile $gzipPath
        # Verify the archive against the selected SHA-256 before decompressing it.
        if ((Get-FileHash -Algorithm SHA256 -LiteralPath $gzipPath).Hash -ne $archiveHash) {
            throw 'The downloaded Debian root filesystem does not match its pinned SHA-256.'
        }

        # WSL import takes a plain tar file here. Open a .NET GZipStream to
        # decompress the data directly into the new file without buffering the
        # full archive in memory. The nested finally blocks close each stream.
        $archive = [IO.File]::OpenRead($gzipPath)
        try {
            $decompressor = [IO.Compression.GZipStream]::new($archive, [IO.Compression.CompressionMode]::Decompress)
            try {
                # CreateNew requires a fresh file and fails if the name exists.
                $tar = [IO.File]::Open($tarPath, [IO.FileMode]::CreateNew)
                try { $decompressor.CopyTo($tar) } finally { $tar.Dispose() }
            } finally { $decompressor.Dispose() }
        } finally { $archive.Dispose() }

        # [void] discards CreateDirectory's return value. Save a pending receipt
        # before importing so a later run can identify an interrupted import.
        [void][IO.Directory]::CreateDirectory($installDirectory)
        Save-Registration -Id ''
        Write-Host "Importing $distribution as WSL2."
        # Pass the distro name, install directory and verified tar to WSL.
        Invoke-Wsl -Arguments @('--import', $distribution, $installDirectory, $tarPath, '--version', '2')
    } finally {
        # The archive files are temporary inputs to this import attempt.
        [IO.File]::Delete($tarPath)
        [IO.File]::Delete($gzipPath)
    }
}

# The main setup flow resumes here after the helper definitions. The pinned
# guest targets AMD64 and requires WSL before setup can create its files.
if ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64') {
    throw 'This build host profile requires 64-bit PowerShell on x64 Windows.'
}
if (-not (Test-Path -LiteralPath $wsl -PathType Leaf)) {
    throw 'WSL2 is required. Enable WSL before running Wisteria build-host setup.'
}
# Collect the status command's diagnostic lines so an installation problem can
# be reported with its original WSL output. $_ is the current pipeline item.
$wslStatus = @()
try {
    Invoke-Wsl -Arguments @('--status') | ForEach-Object { $wslStatus += $_ }
} catch {
    throw "WSL2 must be available before running Wisteria build-host setup.`n$($wslStatus -join "`n")`n$($_.Exception.Message)"
}

# Require a drive-letter path, normalize it, and require a directory below the
# drive root. Keep the receipt beside the virtual disk's install directory so
# the import directory can start empty.
if ($StateDirectory -notmatch '^[A-Za-z]:[\\/]') {
    throw 'StateDirectory must be an absolute path on a local Windows drive.'
}
$StateDirectory = [IO.Path]::GetFullPath($StateDirectory).TrimEnd('\', '/')
if ($StateDirectory.Length -le 3) { throw 'Choose a setup directory below the drive root.' }
$installDirectory = Join-Path $StateDirectory 'distribution'
$receiptPath = Join-Path $StateDirectory 'instance.json'

# The named mutex serializes setup across PowerShell processes for this Windows
# user. The SID identifies the user, and false creates or opens the mutex
# without taking ownership until WaitOne is called.
$userSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
$setupLock = [Threading.Mutex]::new($false, "Global\WisteriaBuild-$userSid")
$lockHeld = $false
try {
    # WaitOne(0) acquires the lock immediately if it is available. If the prior
    # process died while holding it, this process owns it on abandonment.
    try { $lockHeld = $setupLock.WaitOne(0) } catch [Threading.AbandonedMutexException] { $lockHeld = $true }
    if (-not $lockHeld) { throw 'Another Wisteria build-host setup is running for this Windows user.' }

    # Check both paths before using them. Then look up the registered guest
    # and compare the receipt's name, location, archive hash, and snapshot pin.
    Assert-PlainPath $receiptPath
    Assert-PlainPath (Join-Path $installDirectory 'ext4.vhdx')
    $registration = Get-WslRegistration
    $receipt = $null
    if (Test-Path -LiteralPath $receiptPath) {
        # -Raw reads one string. ConvertFrom-Json exposes its fields as properties.
        $receipt = Get-Content -Raw -LiteralPath $receiptPath | ConvertFrom-Json
        if ($receipt.Distribution -ne $distribution -or $receipt.InstallDirectory -ne $installDirectory -or
            $receipt.ImageSha256 -ne $archiveHash -or $receipt.AptSnapshot -ne $snapshot) {
            throw "Existing setup record does not match this build host profile: $receiptPath"
        }
    }

    # A registration with a matching name must have Wisteria's receipt too.
    if ($registration -and -not $receipt) {
        throw "A WSL instance named $distribution already exists without a matching setup record."
    }
    if (-not $registration) {
        # A receipt with a saved ID refers to a specific imported instance.
        # If that registration is absent, report the mismatch and stop.
        if ($receipt -and $receipt.RegistrationId) {
            throw "The recorded $distribution instance is missing from WSL."
        }
        # A fresh or pending import can proceed only into an empty directory.
        # Select-Object -First 1 is enough to tell whether it contains any files.
        if ((Test-Path -LiteralPath $installDirectory) -and
            (Get-ChildItem -LiteralPath $installDirectory -Force | Select-Object -First 1)) {
            throw "The install directory contains files without a matching WSL registration: $installDirectory"
        }
        [void][IO.Directory]::CreateDirectory($StateDirectory)
        Import-BuildHost
        # Read the real registration that Windows assigned after import.
        $registration = Get-WslRegistration
    }

    # Normalize the extended-length Windows path prefix if present. Require a
    # WSL2 registration in our install directory, with the recorded ID when known.
    if (-not $registration) { throw "WSL did not register $distribution after import." }
    $registeredDirectory = [string]$registration.Path
    if ($registeredDirectory.StartsWith('\\?\')) { $registeredDirectory = $registeredDirectory.Substring(4) }
    if ($registration.Version -ne 2 -or -not $registration.Id -or
        $registeredDirectory.TrimEnd('\', '/') -ne $installDirectory -or
        ($receipt -and $receipt.RegistrationId -and $receipt.RegistrationId -ne $registration.Id)) {
        throw "The registered $distribution does not match the recorded WSL2 identity and install path."
    }

    # Common arguments for guest commands target the exact distro as root,
    # start in the Linux root directory, and --exec launches the named executable.
    $guest = @('--distribution', $distribution, '--user', 'root', '--cd', '/', '--exec')
    if (-not $receipt -or -not $receipt.RegistrationId) {
        # A fresh registration or one recovered from a pending import must
        # identify itself as Debian trixie amd64 before its ID is accepted.
        $release = Invoke-Wsl -Arguments ($guest + @('/usr/bin/cat', '/etc/os-release'))
        $architecture = Invoke-Wsl -Arguments ($guest + @('/usr/bin/dpkg', '--print-architecture'))
        if ($release -notcontains 'ID=debian' -or $release -notcontains 'VERSION_CODENAME=trixie' -or
            ([string]$architecture).Trim() -ne 'amd64') {
            throw "The imported $distribution is not the expected Debian trixie amd64 guest."
        }
        Save-Registration -Id $registration.Id
    }

    # wslpath -a -u converts each Windows script path to an absolute Linux path.
    # Pass the resulting paths and pinned snapshot to Bash, which provisions or
    # verifies the guest as appropriate. --noprofile and --norc disable Bash's
    # profile and interactive rc-file loading.
    $setup = Invoke-Wsl -Arguments ($guest + @('/usr/bin/wslpath', '-a', '-u', (Join-Path $PSScriptRoot 'setup-host.sh')))
    $check = Invoke-Wsl -Arguments ($guest + @('/usr/bin/wslpath', '-a', '-u', (Join-Path $PSScriptRoot 'check-host.sh')))
    Invoke-Wsl -Arguments ($guest + @('/bin/bash', '--noprofile', '--norc', $setup.Trim(), $snapshot, $check.Trim()))
} finally {
    # Return the lock if acquired and release the .NET mutex resource, including
    # when an earlier step throws an exception.
    if ($lockHeld) { $setupLock.ReleaseMutex() }
    $setupLock.Dispose()
}
