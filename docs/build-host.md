# Debian build host on WSL2

`WisteriaBuild` is the dedicated Debian 13 WSL2 instance for building
the [first LFS milestone](first-milestone.md). The first profile targets
`amd64`, matching the Windows development machine. WSL2 supplies the
kernel. Record the running kernel in the host check and verify it against
the LFS 13.1-systemd requirements. [WSL2 kernel][wsl-kernel] ·
[LFS host requirements][lfs-host]

## Pinned inputs

Use the full Debuerreotype Debian **13.8 (`trixie`), `amd64`, 2026-11-23**
root filesystem from commit `865e49bb5782df1fa4b4c4d8d474e3583b67bfda`.
The published gzip archive is 49,409,288 bytes. Verify its SHA-256 before
decompressing it to a plain tar file for WSL2 import.
[Root filesystem download][rootfs] · [OCI manifest][oci] ·
[Base package inventory][packages] · [WSL import][wsl-import]

```text
133e21d3e00f3d2179ee10bc16a86f143abd8d09d42089b8b8542a3f01c80448
```

Use the image builder's APT cutoff **`20261123T000000Z`** for both
archives. Debian Snapshot resolves a requested cutoff to the latest
import at or before that time. [Image builder's snapshot sources][sources] ·
[Debian Snapshot][snapshot]

| Archive URL | Suites | Component |
| --- | --- | --- |
| `http://snapshot.debian.org/archive/debian/20261123T000000Z/` | `trixie`, `trixie-updates` | `main` |
| `http://snapshot.debian.org/archive/debian-security/20261123T000000Z/` | `trixie-security` | `main` |

Provision from these two historical sources. Replace the imported
image's live mirror entries with the managed snapshot entries. Use the
published HTTP endpoints to bootstrap from the base image, which ships
without `ca-certificates`. Keep APT's signature and hash verification
active with `Signed-By: /usr/share/keyrings/debian-archive-keyring.pgp`.
Set `Check-Valid-Until: no` on these entries only, since they intentionally
use historical metadata. An archive or verification error fails setup.
[Debian Snapshot usage][snapshot] · [APT source options][apt-sources] ·
[APT archive verification][apt-secure]

## Install WSL on a new Windows host

If WSL is missing, open PowerShell as Administrator and install just the
WSL platform. [Install WSL][wsl-install] · [WSL install options][wsl-install-options]

```powershell
wsl --install --no-distribution
```

Restart Windows, then open a regular PowerShell window and verify WSL is
available before running the Debian setup below.

```powershell
wsl --status
```

## Setup and reruns

From the repository root in 64-bit Windows PowerShell, with WSL2 enabled,
run the launcher twice to exercise setup and its healthy rerun path.
The second run should report `Wisteria build host already configured.`
Both runs should report `LFS host check passed.`

```powershell
.\bootstrap\setup-wsl.ps1
.\bootstrap\setup-wsl.ps1
```

The launcher uses `.wisteria/wsl` under the checkout for the WSL disk and
Windows setup record. To use another designated location, pass the same
absolute `-StateDirectory` on both runs. The launcher uses the fixed WSL
name `WisteriaBuild`. It invokes `setup-host.sh` as root in that guest and
the provisioner invokes `check-host.sh` as `lfs`. Guest setup state and
the installed package inventory are recorded in `/var/lib/wisteria-bootstrap`.

1. **Register the instance from Windows.** A short PowerShell launcher
   checks that WSL is available and uses a designated install directory.
   On a fresh run, record the pending import with its instance name,
   install location, and pinned inputs in Wisteria's setup state, then
   verify the archive and import it as WSL2. Target `WisteriaBuild`
   explicitly for all subsequent commands. Confirm Debian `trixie` and
   `amd64` inside the guest before provisioning it. Serialize setup
   invocations for this instance.
2. **Provision the identified guest.** Run the Bash provisioner with
   the privileges needed to configure APT, install prerequisites, create
   the `lfs` build account, and set the tool selections required by LFS.
   This includes Bash for `/bin/sh`, GNU Awk for `awk`, and Bison for
   `yacc`. Converge the managed files and settings by checking their
   effective state before changing them. Record the installed package
   versions when provisioning succeeds. [LFS host requirements][lfs-host]
3. **Verify as the build user.** Run `check-host.sh` as `lfs`. Check the
   kernel, tool versions and selections, and compile and link a small
   C++ program. Mark setup ready only after this check succeeds.
4. **Reuse a ready instance.** On a healthy rerun, verify the instance
   identity, the managed account and settings, and the recorded package
   state. Run the host check again. Skip import, APT refresh and install,
   and file or account rewrites when the checks pass.
5. **Resume known partial work.** If setup was interrupted, resume from
   the actual registration, package, and configuration state. Reuse the
   guest only if ownership can be established from the pending import
   record and the actual instance. Finish missing setup steps and any
   recoverable package configuration from the same pinned sources, then
   run the host check.
6. **Stop on a conflict.** A name collision, ambiguous instance identity,
   changed pin, or package version drift in a completed setup reports
   what differed and exits before changing the guest. Changing the host
   pin or replacing an instance is an explicit operation. A nonempty
   install directory without a WSL registration also requires inspection.

## Acceptance checks

- Provision one clean instance and run setup again. Compare the package
  inventory, managed configuration, and account settings across runs.
  The second setup should make zero changes to those and pass the same
  unprivileged host check.
- Interrupt provisioning after import and partway through package setup.
  Verify that a rerun on the same managed instance reaches the same
  state as a successful fresh run.
- Provision another fresh instance with the same pins and compare its
  installed package versions and managed settings to the first. Keep
  LFS target creation in the subsequent build step so each clean LFS
  build starts with an empty target directory.

The launcher verifies the downloaded archive against the published hash
before import. An end-to-end acceptance run needs an enabled WSL2 platform
and access to the pinned archives. Implementation checks verified the
archive digest and all three APT `InRelease` signatures using the keyring
from that archive. Fixtures exercised fresh setup, reruns, and recovery.
The Windows test host reported that WSL was unavailable, so the live WSL2
acceptance run is pending.

[wsl-kernel]: https://learn.microsoft.com/en-us/windows/wsl/compare-versions#full-linux-kernel
[lfs-host]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter02/hostreqs.html
[rootfs]: https://raw.githubusercontent.com/debuerreotype/docker-debian-artifacts/865e49bb5782df1fa4b4c4d8d474e3583b67bfda/trixie/oci/blobs/rootfs.tar.gz
[oci]: https://raw.githubusercontent.com/debuerreotype/docker-debian-artifacts/865e49bb5782df1fa4b4c4d8d474e3583b67bfda/trixie/oci/blobs/image-manifest.json
[packages]: https://raw.githubusercontent.com/debuerreotype/docker-debian-artifacts/865e49bb5782df1fa4b4c4d8d474e3583b67bfda/trixie/rootfs.manifest
[wsl-import]: https://learn.microsoft.com/en-us/windows/wsl/use-custom-distro
[wsl-install]: https://learn.microsoft.com/en-us/windows/wsl/install
[wsl-install-options]: https://learn.microsoft.com/en-us/windows/wsl/basic-commands#install
[sources]: https://raw.githubusercontent.com/debuerreotype/docker-debian-artifacts/865e49bb5782df1fa4b4c4d8d474e3583b67bfda/trixie/rootfs.debian-sources-snapshot
[snapshot]: https://snapshot.debian.org/
[apt-sources]: https://manpages.debian.org/trixie/apt/sources.list.5.en.html
[apt-secure]: https://manpages.debian.org/trixie/apt/apt-secure.8.en.html
