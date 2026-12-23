# First milestone — a repeatable LFS build

Use the [study guide](study-guide.md) for a self-paced walkthrough of the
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
failures. The systemd instructions give examples of tests that fail in
the LFS chroot. [LFS build overview][overview] · [LFS systemd tests][systemd]

### 5. Configure and verify the chroot (chapters 9–11)

Review Chapter 9 section by section. Apply filesystem-local settings
useful in the chroot, such as the locale and shell configuration, and
record which settings depend on booting a separate system. Write the
release metadata from Chapter 11.1. The proposed boot adaptation is to
use the WSL2 kernel and defer Chapter 10's boot filesystem table, kernel
image, and GRUB deployment, along with Chapter 11's reboot. The Linux API
headers in Chapter 5 and the GRUB package in Chapter 8 are part of the
userspace build plan. [LFS book][book] · [LFS release metadata][release]

## What counts as done?

For the proposed acceptance check, run the build twice from empty target
directories with the same pinned inputs and documented host setup. After
each build, reenter the finished chroot, start its Bash, and compile and
run a small dynamically linked C program with the installed toolchain.
The logs should identify the stage, package, and test or command when a
run fails.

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
[release]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter11/theend.html
