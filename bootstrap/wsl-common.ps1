# Shared Windows-side identity and WSL helpers. Both launchers dot-source
# this file so they agree on the pinned build host and its setup receipt.
$distribution = 'WisteriaBuild'
$snapshot = '20261123T000000Z'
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
    # PowerShell exceptions so callers can stop or report useful context.
    if ($code -ne 0) {
        throw "wsl.exe $($Arguments[0]) exited with status $code."
    }
}

function Get-WslRegistration {
    # HKCU is the current user's registry, where this user's WSL registrations
    # live. BasePath is the location of the distro disk.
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
        # junctions that could redirect operations to a different location.
        if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Use a setup directory without junctions or symbolic links. Found: $Path"
        }
        $Path = Split-Path -Parent $Path
    }
}

function Read-WslReceipt {
    param([string]$ReceiptPath, [string]$InstallDirectory)

    # A missing receipt is normal during initial setup. A present receipt must
    # identify this exact profile and its expected installation directory.
    if (-not (Test-Path -LiteralPath $ReceiptPath)) { return }
    $receipt = Get-Content -Raw -LiteralPath $ReceiptPath | ConvertFrom-Json
    if ($receipt.Distribution -ne $distribution -or $receipt.InstallDirectory -ne $InstallDirectory -or
        $receipt.ImageSha256 -ne $archiveHash -or $receipt.AptSnapshot -ne $snapshot) {
        throw "Existing setup record does not match this build host profile: $ReceiptPath"
    }
    $receipt
}

function Assert-WslRegistration {
    param($Registration, $Receipt, [string]$InstallDirectory)

    # Normalize the extended-length Windows path prefix if present. The
    # registration ID identifies a particular import even if its name is reused.
    # During initial setup the receipt may still have an empty registration ID.
    $registeredDirectory = [string]$Registration.Path
    if ($registeredDirectory.StartsWith('\\?\')) { $registeredDirectory = $registeredDirectory.Substring(4) }
    if ($Registration.Version -ne 2 -or -not $Registration.Id -or
        $registeredDirectory.TrimEnd('\', '/') -ne $InstallDirectory -or
        ($Receipt -and $Receipt.RegistrationId -and $Receipt.RegistrationId -ne $Registration.Id)) {
        throw "The registered $distribution does not match the recorded WSL2 identity and install path."
    }
}
