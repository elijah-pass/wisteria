# Build the additional temporary tools (Chapter 7, Phase 2)

Section 3 continues with LFS 13.1-systemd §§7.7–7.14. A named build must
first pass [chroot preparation](prepare-chroot.md). Each recipe now runs
as root inside the target, using the native compiler and libraries built
in Chapters 5–6. This supplies the languages, libraries and build tools
that the final system packages in Chapter 8 will require.
[LFS Chapter 7][chapter7]

## Run from Windows PowerShell

Use the existing prepared chroot. From the repository root, run all the
remaining temporary packages:

```powershell
.\bootstrap\build-chroot-tools.ps1 -BuildName build-001 -Jobs 4
```

For an incremental build, specify a package ID from the
[ordered Phase 2 plan](../profiles/lfs-13.1-systemd/section3-steps.txt):

```powershell
.\bootstrap\build-chroot-tools.ps1 -BuildName build-001 -Jobs 4 -Through 07-07-gettext
.\bootstrap\build-chroot-tools.ps1 -BuildName build-001 -Jobs 4 -Through 07-08-bison
.\bootstrap\build-chroot-tools.ps1 -BuildName build-001 -Jobs 4
```

`-Through` stops after the selected package's committed boundary. Omit
`-Jobs` to use the guest's available logical CPUs. The optional
`-StateDirectory` works as it does for earlier Windows launchers.

## Package sequence

The eight archives are already included in the pinned Chapter 3 source
set. Each package has its own annotated recipe and native smoke check.

| Step ID | LFS section | Recipe | Role |
| --- | --- | --- | --- |
| `07-07-gettext` | [7.7 Gettext 1.0][gettext] | [gettext.sh](../profiles/lfs-13.1-systemd/chapter07/gettext.sh) | Three message catalog utilities |
| `07-08-bison` | [7.8 Bison 3.8.2][bison] | [bison.sh](../profiles/lfs-13.1-systemd/chapter07/bison.sh) | Parser generator |
| `07-09-perl` | [7.9 Perl 5.44.0][perl] | [perl.sh](../profiles/lfs-13.1-systemd/chapter07/perl.sh) | Interpreter and core modules |
| `07-10-zlib` | [7.10 Zlib 1.3.2][zlib] | [zlib.sh](../profiles/lfs-13.1-systemd/chapter07/zlib.sh) | Compression library |
| `07-11-mpdecimal` | [7.11 mpdecimal 4.0.1][mpdecimal] | [mpdecimal.sh](../profiles/lfs-13.1-systemd/chapter07/mpdecimal.sh) | Decimal arithmetic library |
| `07-12-python` | [7.12 Python 3.14.7][python] | [python.sh](../profiles/lfs-13.1-systemd/chapter07/python.sh) | Interpreter and standard library |
| `07-13-texinfo` | [7.13 Texinfo 7.3][texinfo] | [texinfo.sh](../profiles/lfs-13.1-systemd/chapter07/texinfo.sh) | Documentation generation |
| `07-14-util-linux` | [7.14 Util-linux 2.42.2][util-linux] | [util-linux.sh](../profiles/lfs-13.1-systemd/chapter07/util-linux.sh) | Essential system utilities and libraries |

Gettext supplies only the three programs required at this temporary
stage. Zlib and mpdecimal are installed before Python so its compression
and decimal modules can use those libraries. Python comes from the
case-sensitive `Python-3.14.7.tar.xz` archive. The book expects optional
modules such as SSL to be unavailable during Chapter 7, and instructs us
to build them with the final dependency set in Chapter 8. Temporary
package recipes follow the pinned instructions and defer the full test
suites to the final builds. [Python instructions][python]

## Follow the runner

- [`build-chroot-tools.ps1`](../bootstrap/build-chroot-tools.ps1) selects
  Phase 2 through the same Windows-to-WSL launcher used for Phase 1.
- [`prepare-chroot.sh`](../bootstrap/prepare-chroot.sh) verifies the
  Section 2 and Phase 1 receipts, holds the workspace lock, and manages
  the Section 3 receipt. For Phase 2 it sources
  [`section3-packages.sh`](../bootstrap/section3-packages.sh), which
  reads the eight-package plan and manages each checkpoint boundary.
- [`run-in-chroot.sh`](../bootstrap/run-in-chroot.sh) supplies the same
  private mount and PID namespace lifecycle and sanitized native shell
  that was verified during Phase 1.
- [`run-chroot-build-step.sh`](../bootstrap/run-chroot-build-step.sh)
  validates the staged recipe and archive, extracts a fresh source tree
  under `/sources`, runs the package commands, verifies the installation,
  and removes the extracted tree. The native wrapper uses `tar` with
  `--no-same-owner` because extraction now runs as root. This retains the
  archived source files while assigning ownership to target root.
- [`verify-packages.sh`](../profiles/lfs-13.1-systemd/chapter07/verify-packages.sh)
  runs lightweight checks using the installed native tools. It exercises
  Gettext message catalog generation, Bison parser generation and C
  compilation, Perl's interpreter and core configuration, a Zlib
  compression round trip, mpdecimal library linkage, Python's Zlib and
  decimal modules, Texinfo conversion, and Util-linux mount inspection
  and UUID generation.

## Checkpoints and progress

The same `section3.state` receipt and rolling archive used in Phase 1
continue into Phase 2. The following stages track the progress.

| Stage | Meaning |
| --- | --- |
| `chroot-ready` | Phase 1 complete, package builds can start |
| `building-packages` | Phase 2 in progress, completed package records preserved |
| `packages-ready` | All eight temporary packages installed and verified |

Phase 2 adds the SHA-256 of its ordered package plan and one completed
record per successful package. Its Phase 1 record and Section 2 receipt
link are preserved. A changed completed package recipe or plan requires a
new build. An active package recipe can be corrected after a failed attempt.

As in Section 2, a complete rootfs checkpoint is taken before each
package and its active step is recorded before it starts. The trusted
wrapper, verifier, and recipe copies are placed in `/.wisteria-step`
after the checkpoint, then executed in a fresh chroot. The package's
source extraction, installation, native smoke check, source cleanup and
mount teardown must all succeed before progress is committed. The runner
then checks the source manifests, clears staging, syncs the filesystem,
publishes the completion receipt and discards the checkpoint.

If the command fails or is interrupted, its package log, active receipt
and checkpoint remain. Inspect the log, correct the issue if necessary,
and rerun the same command. The runner restores the unmounted target to
its exact pre-package state, validates its previous package installations
and source set, then retries the failed recipe from a fresh extraction.
The workspace lock and private namespaces retain the lifecycle behavior
verified during Phase 1. Every successful or failed attempt log remains
beside the target.

## Acceptance checks

The following checks validate the Phase 2 implementation on WisteriaBuild.

1. Complete Gettext using `-Through 07-07-gettext`. Confirm the native
   message catalog smoke test, one completed package record, and no active
   checkpoint or temporary mounts. A repeat through that boundary should
   verify the installation without rebuilding Gettext.
2. Continue through Bison, then use the remaining steps in plan order.
   Review Python's expected optional-module notices and confirm each native
   package check passes. The runner verifies all 94 source inputs after
   every installation.
3. Exercise recovery from an interrupted or failed package in a separate
   Chapter 7-ready build. Confirm that the prior completed package records
   are preserved, the active checkpoint is restored, and the failed
   package retries from a fresh source tree.
4. When all eight packages are complete, expect a `stage=packages-ready`
   receipt with the Phase 1 record and eight package records, no active
   checkpoint, and no remaining staging directory or mounts. The final
   verification includes the original native toolchain probes and every
   package's smoke check.
5. A healthy full rerun should report `Section 3 Phase 2 already complete`
   after native verification without rebuilding packages.

### Observed Phase 2 validation

`build-001` completed all eight native package recipes with four make
jobs. The successful recipe times totaled 494 seconds. Each successful
attempt recorded its native smoke check, removal of the extracted source
tree, and verification of all 94 target and cached source inputs.

| Recipe | Time (seconds) | Successful package log |
| --- | ---: | --- |
| Gettext | 213 | `07-07-gettext.OpldzEei.log` |
| Bison | 28 | `07-08-bison.X7Xv1SYw.log` |
| Perl | 85 | `07-09-perl.uMcrRo4A.log` |
| Zlib | 2 | `07-10-zlib.f1qQO7B5.log` |
| mpdecimal | 4 | `07-11-mpdecimal.SyZno0E7.log` |
| Python | 85 | `07-12-python.VLUUK6iJ.log` |
| Texinfo | 38 | `07-13-texinfo.5vCwyLRk.log` |
| Util-linux | 39 | `07-14-util-linux.mNFDHbAB.log` |

- The first invocation deliberately returned status 97 after installing
  Zlib and removing its static library. The receipt kept Gettext, Bison,
  and Perl recorded as complete and named `07-10-zlib` as the active
  package. The 4,732,067,840-byte checkpoint was mode 0600 and its
  SHA-256 matched the receipt independently. The archive contained all
  three earlier installed tools and excluded Zlib's installed shared
  library, header, extracted directory and script staging area. All six
  private mounts were released and the lock was available. The failed
  target retained the partial installation and extracted files for
  inspection. The original Zlib recipe was restored byte-for-byte.
- The next invocation restored the checkpoint into a clean sibling
  directory and replaced the target at its original path. It reverified
  the three committed packages, the native C/C++ compiler probes, and all
  94 source inputs, then retried Zlib from its original archive. Zlib's
  compression round trip passed and the build continued through
  Util-linux. Only one attempt log exists for each of the first three
  packages, confirming that recovery did not rebuild them.
- The successful recipe logs were reviewed for fatal diagnostics. None
  were found. The nonfatal warnings include optional dependency notices,
  compiler diagnostics and staged-library relinking notices. Python's
  configure and build reported the expected missing OpenSSL and optional
  modules (11 optional modules unavailable, zero failed on import).
  The installed interpreter successfully imported both its native
  `zlib` and `_decimal` modules and verified the expected library versions
  and arithmetic/compression results. Independent host-side ELF inspection
  confirmed that those extensions link to `libz.so.1` and `libmpdec.so.4`.
  A broader static audit covered 98 distinct ELF objects, including 15
  representative executables and all 65 installed Python extension
  modules. All 16 recursively declared library dependency names resolved
  within the target. Texinfo's scripts use the installed Perl interpreter.
  The expected temporary-package omissions (including Python's SSL
  extension and pip) were confirmed. There are 27 libtool `.la` files
  under `/usr/lib` and one in `/usr/libexec`; all await the book's Phase 3
  cleanup.
- The final package log records a repeat of the Phase 1 native C/C++
  verification and all eight package smoke checks. The final receipt
  recorded `stage=packages-ready`, the eight completed package IDs and
  exact recipe fingerprints, the unchanged Phase 1 record and Section 2
  receipt link, and no active step or checkpoint. The target contains
  the verified source set and no extracted directories or script staging.
  No virtual mount, workspace lock, checkpoint or restore remnant remains.
- A healthy full rerun repeated all native verification and reported
  `Section 3 Phase 2 already complete` without rebuilding packages. A
  request through the already-completed Gettext boundary also repeated
  verification and preserved the receipt. The Phase 1 launcher correctly
  rejected the advanced package stage. Interruptions while the checkpoint
  itself is being created or restored and stopping through a future
  package boundary in a fresh Phase 2 build remain to be exercised.

Read the failed and resumed stage logs alongside the completed package
logs to study the exact recovery sequence.

| Log | Observed result |
| --- | --- |
| `section3.CNtZ3KNM.log` | First three packages complete; controlled Zlib failure |
| `07-10-zlib.QWWwB3bK.log` | Partial Zlib installation and mount cleanup |
| `section3.Ft7uLZxm.log` | Checkpoint restoration and remaining package builds |
| `section3.DA2iuEGG.log` | Healthy full rerun, all native checks passed |
| `section3.OEXNqEte.log` | Completed Gettext boundary, receipt preserved |

Inspect progress and logs from Windows:

```powershell
wsl -d WisteriaBuild -u root --exec cat /var/lib/wisteria/builds/build-001/section3.state
wsl -d WisteriaBuild -u root --exec ls -lt /var/lib/wisteria/builds/build-001/logs/section3
```

The completed `build-001` package boundary provided the starting point
for Phase 3, the Chapter 7 cleanup and permanent temporary-system backup
recorded in the [finalization guide](finish-bootstrap.md).

[chapter7]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/introduction.html
[gettext]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/gettext.html
[bison]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/bison.html
[perl]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/perl.html
[zlib]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/zlib.html
[mpdecimal]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/mpdecimal.html
[python]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/Python.html
[texinfo]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/texinfo.html
[util-linux]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/util-linux.html
