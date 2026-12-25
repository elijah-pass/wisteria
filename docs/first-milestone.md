# First milestone — a repeatable LFS build

Use the [Milestone 1 study guide](study-guide-milestone-1.md) for a self-paced walkthrough of the
build sequence, underlying concepts, and corresponding Wisteria code.

## Decisions

The first milestone is a repeatable build of **LFS 13.1-systemd**, with
the finished system running in a **chroot inside WSL2**. The versioned
book, published September 1, 2026, is the reference for source and patch
versions, build order, commands, and tests. [LFS 13.1-systemd book][book]

Use a dedicated Debian 13 WSL2 instance as the build host. The
[build host design](build-host.md) records the exact root filesystem,
APT snapshot, and setup behavior on reruns. Use Bash for the first pass
of the Linux build scripts.

The build should handle the repetitive package work and make it easy to
follow each stage, understand why it exists, and diagnose failures.

### Build workspace

Keep build data on the Linux filesystem inside `WisteriaBuild`, under
`/var/lib/wisteria`. Give each build a name and its own target root and
logs. The target root becomes `$LFS` for every stage of that build.

```text
/var/lib/wisteria/
├── cache/
│   └── lfs-13.1-systemd/
└── builds/
    ├── build-001/
    │   ├── logs/
    │   └── rootfs/
    └── build-002/
        ├── logs/
        └── rootfs/
```

This allows us to start another build with an empty target, retain earlier
builds for inspection and comparison, and reuse verified source downloads
from a shared cache. Keeping logs beside each target also makes them
accessible from the build host throughout the process.

### Build commands

Run the build commands from Windows PowerShell in the repository checkout,
following the same approach as `bootstrap/setup-wsl.ps1`. A PowerShell
launcher selects `WisteriaBuild`, passes the build name and other arguments
to Bash, and reports the result. The Bash scripts perform the Linux build
operations inside the guest and select the privileges appropriate to each
step.

### Package build steps

Use one annotated Bash recipe for each numbered package build operation
in the LFS book. Keep the release-specific recipes in
`profiles/lfs-13.1-systemd/`, grouped by chapter, and keep the Windows
launcher and shared build orchestration in `bootstrap/`. The build order
will be explicit and follow the book. Give repeated builds such as
Binutils pass 1, Binutils pass 2, and the separate GCC operations their
own recipe identities, progress records, and logs. This makes the actual
build sequence easy to follow alongside the book and the study guide.

### Package recovery

Keep one rolling filesystem checkpoint for the active package build.
Before running a recipe, save the complete target rootfs, including its
source copies, in a private checkpoint archive beside the target. Publish
a receipt identifying the active recipe and the checkpoint fingerprint
before allowing the recipe to write into the target. Keep the checkpoint
until the recipe, its required checks, and its source cleanup succeed and
the completed-step receipt is published.

After an interrupted or failed recipe, a rerun restores the checkpoint
into a clean filesystem at the same absolute `$LFS` path, preserving
filesystem metadata. It retries that recipe from a fresh extraction.
Logs and progress receipts live outside the target and survive recovery.
Use ordinary Linux filesystem and archive tooling on the guest's ext4
filesystem. The single rolling archive trades copying time and storage
for recovery at individual package boundaries.

### Source baseline

For the first milestone, use the sources, patches, and checksums published
with LFS 13.1-systemd on September 1, 2026. Keep the release's download and
checksum lists in the repository so each build uses the same inputs.
[LFS download list][download-list] · [LFS checksums][checksums]

The milestone produces a release-exact baseline for learning and testing
in the WSL2 chroot. Record applicable post-release security advisories and
defer their fixes to a subsequent build profile. Use the same file contents
and checksums when retrieving an archive from an alternate mirror.

#### Advisory review (December 22, 2026)

The release-specific errata lists zero miscellaneous corrections. The
official advisory search for version 13.1 returned 190 LFS and BLFS
advisories. Of these, 33 concern the following 15 package names present
in our baseline. [LFS errata][errata] · [LFS security advisories][advisories]

| Package | Baseline version | Advisory IDs (suffix of `sa-13.1-`) |
| --- | --- | --- |
| D-Bus | 1.16.2 | 123, 170 |
| Expat | 2.8.3 | 022, 045, 064, 103, 139 |
| Glibc | 2.44 | 043, 101, 126 |
| Libffi | 3.8.0 | 140, 171 |
| Linux | 7.1.8 | 102, 141 |
| OpenSSL | 4.0.1 | 021, 046, 172 |
| Patch | 2.8 | 087 |
| PCRE2 | 10.47 | 023, 047 |
| Pkgconf | 3.0.5 | 142 |
| Python | 3.14.7 | 044, 088, 089, 173 |
| Shadow | 4.20.2 | 143 |
| Util-linux | 2.42.2 | 048 |
| Vim | 9.2.1025 | 065, 086, 110 |
| Xz | 5.8.3 | 024, 174 |
| Zlib | 1.3.2 | 104 |

This is an inventory by package name. The descriptions confirm that
several issues affect the original versions, including Glibc (126),
Xz (024), Python (044), and Util-linux (048). Complete affected-version
ranges require further review for the other entries. The Linux tarball
provides API headers for this milestone, and WSL2 supplies the running
kernel. This dated review records the known security work for a future
profile.

## Proposed build approach

### 1. Prepare the host and inputs (chapters 1–4)

Provision the pinned Debian build host and run its unprivileged host
check. For a new build, start with an empty target at
`/var/lib/wisteria/builds/<build-name>/rootfs` and use that path as `$LFS`.
This takes the place of the book's partitioning and formatting steps.
[LFS host requirements][host]

Fetch the sources and patches using Chapter 3's versioned download list
and check the files against its checksum list. Make them available under
`$LFS/sources` so builds can find them after entering the chroot. Review
the release's errata and advisories and record applicable issues for the
release-exact baseline. Keep verified downloads in the shared cache for
clean rebuilds. [LFS source downloads][sources] ·
[LFS errata][errata] · [LFS security advisories][advisories]

Create the minimal LFS directory hierarchy and give the existing `lfs`
account access to the directories specified in Chapter 4. Start a fresh
unprivileged Bash process with the book's environment settings for the
selected build. This replaces the permanent changes to the account's
shell startup files and the host's Bash configuration. The
[build preparation guide](prepare-build.md) documents the implementation
and its acceptance checks. [LFS Chapter 4][environment]

### 2. Build the cross-toolchain and temporary tools (chapters 5–6)

As the unprivileged `lfs` user, use the WSL host's toolchain to build a
cross-toolchain that looks in the target filesystem for LFS headers and
libraries. Install the Linux API headers, then build Glibc and temporary
tools such as Bash and Coreutils in the book's order. The second Binutils
and GCC passes give the target its own toolchain to use in the chroot.
Keep the book's sanity checks at the points where it calls for them.
The [toolchain build guide](build-toolchain.md) documents the Section 2
implementation and its acceptance checks. [LFS toolchain notes][toolchain]

### 3. Enter the target and finish bootstrapping (chapter 7)

Use the [chroot preparation guide](prepare-chroot.md) for the implemented
first phase. Validate the completed Section 2 receipt, checkpoint the target,
set ownership, and prepare the kernel-backed mounts in a new private mount
namespace for each chroot session. Use a fresh PID namespace to bound the
worker process lifetime. Enter the target's Bash with a clean environment,
create its directories and essential accounts, then compile and execute
programs with its native C and C++ toolchain. Exit and release the mounts
after each operation, including on failure.

Continue with the eight temporary package builds in the pinned release,
one annotated recipe per package. The [Phase 2 build guide](build-chroot-tools.md)
covers the package runner, native smoke checks and rolling checkpoints
with the target unmounted at checkpoint and restore boundaries. The
[finalization guide](finish-bootstrap.md) covers the Chapter 7 cleanup
transaction and the retained `section3-ready.tar.xz` backup beside each
named target. Publish its SHA-256 in the ready receipt after verification,
before the final builds start overwriting the temporary system. [LFS
chroot setup][chroot] · [Saving the temporary system][backup]

### 4. Build the final base system (chapter 8)

Inside the chroot, build the final package set in order, including the
final toolchain, systemd, and the GRUB package. Follow the book's testing
and cleanup instructions. Capture a log for each package and distinguish
expected failures named by the book from unexpected build or test
failures. The Glibc, Binutils and GCC test suites provide critical
toolchain evidence, and unexpected failures require review before the
affected package is committed. The systemd instructions give examples of
tests that fail in the LFS chroot. [LFS build overview][overview] ·
[LFS systemd tests][systemd]

Keep the existing private mount and PID namespace lifecycle and the
uncompressed rolling checkpoint procedure. A separate `section4.state`
records the immutable Section 3 receipt and backup fingerprints, complete
ordered Chapter 8 plan, active checkpoint and completed package recipe
fingerprints. The first run compares the untouched Chapter 7 target with
its verified permanent backup. Later invocations verify the historical
receipts and new Section 4 progress as packages advance the filesystem.

Chapter 8 recovery has two explicit paths. Ordinary package failures
restore the active rolling checkpoint and resume at that package. A
confirmed [`restore-bootstrap.ps1`](../bootstrap/restore-bootstrap.ps1)
operation restores the retained Chapter 7 archive and resets Chapter 8
progress, preserving earlier receipts, the permanent backup and external
build and test logs. The reset receipt is published before filesystem
replacement so stale completion records cannot survive a restored target.

Keep installed debugging symbols by omitting the book's optional stripping
step in section 8.84. Use UTC for the baseline timezone and enable the
optional loader configuration include directory during Glibc setup.
The [Chapter 8 build guide](build-system.md) records the agreed phase
boundaries and the verified first four phases.
Phase 2 includes the book's optional Readline and Tcl documentation and
its Ninja job-limit adaptation. The same selected job count also limits
Meson's test workers during the temporary Pkgconf bootstrap. Phase 3
runs the final GCC and Gawk suites using the temporary unprivileged
`tester` account. For the chroot-only milestone, apply the Shadow account
configuration and keep root password authentication locked. Defer the
book's interactive root password selection until a login-enabled
configuration is needed. The guide covers commands, test handling and
acceptance checks, including the final toolchain suites, their reviewed
test dispositions and the final native GCC hardening and LTO probes.
Phase 4 replaces additional temporary utilities, installs the final Perl
interpreter and its system-library bindings, and provides Autoconf and
Automake for subsequent source builds. It includes the optional Ncurses
and Expat documentation. The source-built baseline uses the wide-character
Ncurses ABI with the book's compatibility links; the conditional legacy
ABI 5 build is reserved for workloads requiring it. Bash's terminal-bound
suite runs as `tester` using Expect. Shell replacement is followed by a
fresh managed chroot session. Inetutils tests use private UTS and network
namespaces for the hostname and interface operations. Perl and Automake
tests honor the selected job count. The verified `build-001` prefix now
contains 46 of 80 Chapter 8 package operations through Automake. The
Gperf interruption exercise verified rollback of an installed package
before commit, and the final rerun rechecked the full prefix.

Phase 5 adds OpenSSL, Libelf, Libffi, SQLite, mpdecimal, the final
Python interpreter and five Python packages through Meson. The final
Python build uses the pinned OpenSSL 4 patch, system Expat, bundled
pip and optional HTML documentation. The local wheel recipes use
the installed backends and keep pip offline. Their shared build helper
is part of each package fingerprint. On `build-001`, a controlled
interruption after mpdecimal installation restored the 50-package
checkpoint. The [Phase 5 results](build-system.md#observed-phase-5-validation)
record the two documented Python network failures and the successful
verification of all 57 installed packages.

The [Phase 6 results](build-system.md#observed-phase-6-validation)
cover the 15 installations through Vim, including GRUB for BIOS and
x86-64 UEFI. The Coreutils suite ran with a private device directory.
Recovery restored the 63-package checkpoint after a controlled Gzip
interruption and the 71-package checkpoint after Vim's first test run.
Vim passed with a private pseudo-terminal. The full rerun verified all
72 packages. Vim's upstream installer strips its own binaries. The
milestone skips the optional system-wide stripping pass in §8.84.

The [Phase 7 results](build-system.md#observed-phase-7-validation)
cover the final packages MarkupSafe, Jinja2, Systemd, D-Bus,
Man-DB, Procps-ng, Util-linux and E2fsprogs. Systemd presets are applied
offline in the target. The service and filesystem tests use private
devices and namespaces. D-Bus recovery preserved the target machine
ID and restored all 75 preceding packages. A healthy rerun verified
all 80 installations.

[Phase 8 finalization](build-system.md#observed-phase-8-validation)
completed §8.85 on `build-001`. A controlled interruption restored
the pre-cleanup files and tester account. The successful run removed
the temporary tools and account, preserved the native binary inventory
and reverified all 80 packages. The Section 4 receipt is ready for
Chapter 9.
[LFS Glibc configuration][glibc] ·
[LFS Shadow configuration][shadow] · [LFS stripping][strip]

### 5. Configure and verify the chroot (chapters 9–11)

The first [Chapter 9 configuration step](configure-system.md) implements
§§9.7–9.9. It selects `en_US.UTF-8` by default and `C.UTF-8` for
`TERM=linux`, installs the book's Readline settings and lists
`/bin/sh` and `/bin/bash` as login shells. The four files share a
rolling checkpoint. On `build-001`, recovery restored the target after
an interruption between the locale and Readline recipes. Both login
shells, all 12 Readline bindings and a healthy rerun passed.

The [final Chapter 9 checks](configure-system.md#verify-chapter-9) passed
on `build-001`. The target and all five receipts matched their pre-run
fingerprints. The checks cover local name
resolution, the Chapter 7 hostname alias, UTC, systemd defaults and
shell behavior. The [boot decisions](configure-system.md#decisions-deferred-until-boot)
defer hardware and service configuration. WSL2 supplies the kernel, so
Chapter 10's boot filesystem table, kernel image and GRUB deployment
and Chapter 11's reboot await boot testing. The Linux API headers in
Chapter 5 and the GRUB package in Chapter 8 are part of the userspace
build plan. [LFS book][book]

The [§11.1 release metadata step](release-metadata.md) passed on
`build-001`. It records LFS 13.1-systemd in three files and uses
`wisteria` for both codename fields. Recovery restored the Chapter 8
placeholder after a partial installation. A healthy rerun verified all
three files without rewriting them. Use the same codename for both
acceptance builds. [LFS release metadata][release]

## What counts as done?

The [acceptance driver](acceptance.md) runs the full sequence twice
from empty target directories using the same commit, host, job count
and pinned inputs. It reenters each finished chroot, starts its Bash,
and compiles and runs a dynamically linked C program with its final
toolchain. The side-by-side report compares the build records, package
tests, installed files and probe results. A failed stage should identify
the affected build, package and test or command in its logs.

The [acceptance results](acceptance.md#observed-results) confirm
repeatability on the registered WSL2 host. Both clean runs at
`bf279e6` matched all 113 ordered recipe records, native test
dispositions and release files. Each chroot compiled and ran the
probe successfully. The filesystem comparison recorded differences
in generated files and binaries.

## Build runner

Use explicit chapter order and readable Bash steps with references to
the book. Once there are build stages to coordinate, a small runner can
call them in order and collect logs. Before implementing the LFS build,
review the complete sequence against the book and record each WSL2
adaptation with its reason.

[book]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/
[host]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter02/hostreqs.html
[sources]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter03/introduction.html
[download-list]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/wget-list-systemd
[checksums]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/md5sums
[errata]: https://www.linuxfromscratch.org/lfs/errata/13.1-systemd/
[advisories]: https://linuxfromscratch.org/advisories/
[environment]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter04/settingenvironment.html
[toolchain]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/partintro/toolchaintechnotes.html
[chroot]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/kernfs.html
[backup]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/cleanup.html
[overview]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter01/how.html
[systemd]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/systemd.html
[glibc]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/glibc.html
[shadow]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/shadow.html
[strip]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/stripping.html
[release]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter11/theend.html
