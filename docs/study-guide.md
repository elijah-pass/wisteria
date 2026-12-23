# Wisteria Linux study guide

This is a self-paced companion to [Linux From Scratch 13.1-systemd][book]
and Wisteria's annotated scripts. It follows the project's
[first milestone](first-milestone.md) from host preparation all the way
to a working Linux userspace in WSL2.

Read one block at a time. Start with the linked LFS sections for the
concepts, then trace the corresponding Wisteria files using their inline
comments. The review questions give you a way to check your understanding
before continuing. You can do the reading independently of build and
implementation sessions.

**Current checkpoint:** Section 1 is implemented and its fresh-build,
rerun, cache-reuse, and interruption-recovery checks have passed.
Section 2 is complete in `build-001`. All 22 Chapter 5–6 recipes passed
their build and readiness checks, including healthy reruns and recovery
from a partial Binutils installation in `build-003`. The temporary target
provided the tools and native compiler used to enter the Chapter 7 chroot.
Section 3 Phase 1 (entering the chroot and preparing the filesystem) is
complete in `build-001`. Native C and C++ compilation and execution,
private namespace behavior, and checkpoint recovery have passed. The
remaining eight Chapter 7 package recipes in Phase 2 are complete and
their native checks and package-level checkpoint recovery have passed.
Section 3 Phase 3 cleanup, permanent backup publication and recovery
checks have also passed. The backup was independently extracted and
verified, and `build-001` is ready for Chapter 8. Sections 4–5 remain
planned.

## Getting oriented

Start with these three readings before exploring individual scripts.

1. [Wisteria README](../README.md) — the project's purpose and intended
   architecture.
2. [First milestone](first-milestone.md) — the decisions behind the
   Wisteria build and the boundaries of the initial milestone.
3. [LFS 1.1 — How to Build an LFS System][lfs-how] — the overall LFS
   sequence and the dependency between its stages.

The book's [quick rationale for each package][package-rationale] is a good
reference whenever a package name is unfamiliar during your reading.

### The build host and target

Keep these environments distinct as you follow the scripts.

```text
Windows development machine
    PowerShell launches Wisteria's scripts through WSL
        ↓
WisteriaBuild — pinned Debian 13 host, running the WSL2 kernel
    /var/lib/wisteria/
    ├── cache/lfs-13.1-systemd/     verified shared source inputs
    └── builds/build-001/
        ├── logs/                  evidence from each build stage
        ├── section1.state         Section 1 completion record
        └── rootfs/                $LFS, the new Linux filesystem
            ├── sources/          archives and patches
            ├── tools/            temporary cross-toolchain
            └── usr/              target programs and libraries
```

The host already has programs capable of compiling software. We use them
to bootstrap a new set of tools inside the target, gradually reducing our
dependence on Debian until we can build the final system using tools from
the target itself. From Chapter 7 onward, a `chroot` process sees the
target directory as `/` while continuing to use the WSL2 kernel.

### The whole process

| Milestone section | LFS chapters | Where the work runs | What the stage produces |
| --- | --- | --- | --- |
| 1. Host and inputs | 1–4 | Debian guest, root and `lfs` | Prepared target, verified inputs, clean build environment |
| 2. Cross-toolchain and temporary tools | 5–6 | Debian guest as `lfs` | Target-aware cross-compiler, target libraries, shell, utilities, and native temporary toolchain |
| 3. Enter chroot and finish bootstrapping | 7 | Guest root for mounts, then root in the target chroot | A fuller temporary environment capable of building the final packages |
| 4. Final base system | 8 | Target chroot | Final libraries, commands, toolchain, and system software |
| 5. Configuration and verification | 9–11 | Target chroot and build host | A configured, verifiable Linux userspace under WSL2 |

Each row depends on the preceding row. For example, Chapter 7 needs a
working target Bash and libraries before it can enter the chroot. The
chapter order is part of the bootstrap design.

## Section 1 — Preparing the host and inputs (Chapters 1–4)

**Status:** Implemented and validated.

By the end of this section, you should understand how we establish a known
starting point, protect the build host from installation mistakes, and
prepare the source inputs and environment needed to compile the first
package.

### 1A. Provision a known Linux build host

**Read the book:** [§2.2 Host System Requirements][host-reqs].

**Follow Wisteria in this order:**

1. [Build host guide](build-host.md) — why we use a dedicated Debian WSL2
   guest, and how the root filesystem and APT snapshot are pinned.
2. [`setup-wsl.ps1`](../bootstrap/setup-wsl.ps1) — follow the import and
   registration flow. Notice how the launcher verifies the guest's
   identity before running Linux commands.
   [`wsl-common.ps1`](../bootstrap/wsl-common.ps1) contains shared WSL
   identity, receipt, and command-execution helpers.
3. [`setup-host.sh`](../bootstrap/setup-host.sh) — read the package list,
   snapshot configuration, account setup and shell selections. Then follow
   the distinction between initial provisioning and the ready-state
   validation path on a rerun.
4. [`check-host.sh`](../bootstrap/check-host.sh) — see how the LFS tool
   requirements are checked and why an actual C++ compile-and-link probe
   is useful alongside version checks.

**Understand:** Debian supplies a known starting toolchain and build
utilities. Pinning its filesystem image and package repository snapshot
allows later builds to start with a consistent set of host packages.

### 1B. Prepare a named target and build workspace

**Read the book:** [§2.3 Building LFS in Stages][stages], followed by
[§2.4 Creating a New Partition][partition],
[§2.5 Creating a File System][filesystem],
[§2.6 the LFS variable and umask][about-lfs], and
[§2.7 Mounting the New Partition][mounting].

**Follow Wisteria:**

1. [Build preparation guide](prepare-build.md) — review the layout and
   find where target files, logs and state records live.
2. [`prepare-build.ps1`](../bootstrap/prepare-build.ps1) — trace the
   build name argument through the WSL launcher and into Bash.
3. [`prepare-build.sh`](../bootstrap/prepare-build.sh) — start with the
   variables that define the workspace and `$LFS`. Read the path and
   mount validation, workspace lock, preparation state, and Chapter 2
   blocks. Return to the Chapter 3 and Chapter 4 blocks below.

**Understand:** LFS uses a Linux filesystem for its target. Our WSL2
adaptation uses a named directory on the guest's ext4 filesystem in place
of creating and mounting a separate disk partition. A single build name
identifies the same `$LFS` directory throughout preparation. Root owns
the workspace metadata, and the preparation receipt records progress
and the exact input manifests. A new state is published atomically when
the required operations finish.

### 1C. Pin, download and verify the sources

**Read the book:** [§3.1 Packages and Patches introduction][sources], with
[§3.2 All Packages][packages] and [§3.3 Needed Patches][patches] as
references.

**Follow Wisteria:**

1. Open [`wget-list-systemd`](../profiles/lfs-13.1-systemd/wget-list-systemd)
   and [`md5sums`](../profiles/lfs-13.1-systemd/md5sums). Pick a few
   packages and locate each filename in both files. These are the 94
   release-exact inputs selected for our first milestone.
2. [`prepare-sources.sh`](../bootstrap/prepare-sources.sh) — follow the
   checks on both lists, then the existing cache checks. Trace one
   missing archive through downloading as `lfs`, staging, checksum
   validation, publication to the cache, and copying to the target.
3. Return to the Chapter 3 block of [`prepare-build.sh`](../bootstrap/prepare-build.sh)
   to see when it validates a ready build or resumes incomplete work.

**Understand:** The shared cache keeps verified inputs available across
independent builds. Each target receives separate copies so its sources
will still be available within the chroot. Temporary staging paths and
atomic renames protect the verified cache from partial downloads. The
book's checksums identify the release files, and the build receipt also
records SHA-256 fingerprints of the two manifests.

### 1D. Establish the filesystem layout and build environment

**Read the book:** [§4.2 Minimal Directory Layout][layout],
[§4.3 Adding the LFS User][adding-user], and
[§4.4 Setting Up the Environment][environment]. Finish with
[§4.5 Standard Build Units][sbus] and [§4.6 Test Suites][tests] as a bridge
to compiling packages.

**Follow Wisteria:**

1. Read the Chapter 4 block of [`prepare-build.sh`](../bootstrap/prepare-build.sh).
   Locate the actual directories, the relative `bin`, `lib`, and `sbin`
   symbolic links, and the transfer of ownership to `lfs`.
2. [`run-as-lfs.sh`](../bootstrap/run-as-lfs.sh) — trace the named build
   and account verification, followed by the clean shell created through
   `runuser`, `env -i`, and Bash with startup files disabled.
3. Pay particular attention to the environment variables below. The
   script's checks explain how to verify that each is in effect.

| Setting | Reason to study it |
| --- | --- |
| `LFS` | Absolute path to the selected target filesystem |
| `LFS_TGT` | Target identifier used by the cross-compilation tools |
| `PATH` | Gives the emerging cross-toolchain priority over the host programs |
| `LC_ALL` | Provides predictable locale behavior during builds |
| `CONFIG_SITE` | Prevents host distribution configuration defaults from leaking into the build |
| `MAKEFLAGS` | Controls the number of parallel build jobs |
| `umask 022` | Establishes the expected default permissions for new files and directories |
| `set +h` | Stops Bash from remembering older executable locations as new tools appear |

**Understand:** The `lfs` user can build in selected target directories
while root controls the target's root directory. The sticky `sources`
directory permits unpacking and compiling while protecting the root-owned
archives. Wisteria creates the environment for each build invocation in
place of permanent shell startup file changes. This supports independent
named targets and reduces host environment contamination.

### Section 1 checkpoint

The completed preparation runs provide real examples to read. Use the
log and state inspection commands in the
[build preparation guide](prepare-build.md). The logs are saved under
`/var/lib/wisteria/builds/<build-name>/logs/` inside `WisteriaBuild`.

| Build | Observed result |
| --- | --- |
| `build-001` | All 94 inputs downloaded and verified. A healthy rerun passed without downloading them again. |
| `build-002` | A new target reused all 94 cached files and passed preparation. |
| `build-003` | A deliberately interrupted download left 44 completed target files and the receipt in `stage=preparing`. Resuming reused 93 cached files, redownloaded one and verified all 94. |

All three preparation receipts reached `stage=ready`. The recovery test
also verified that the redownload was byte-identical to its preserved
backup and that the cache contained no incomplete staging files.

Try explaining these questions in your own words:

- Where do the PowerShell launcher, Debian host, target filesystem, and
  source cache live?
- What is the difference between pinning the host packages and pinning
  the sources that will become the LFS system?
- Why can `lfs` write and extract files in some target directories while
  the target root and archive files belong to root?
- How does a preparation interruption preserve completed work, and what
  does `stage=ready` certify?
- Why will placing `$LFS/tools/bin` first on `PATH`, clearing inherited
  variables, and disabling command hashing matter in the next stage?

## Section 2 — Building the cross-toolchain and temporary tools (Chapters 5–6)

**Status:** Implemented and validated through the Chapter 6 boundary.
All 22 recipes, final target readiness, a healthy rerun and recovery
from a partial package installation have passed.

Section 1 supplies the prepared target and clean `lfs` environment. This
section creates the first toolchain that can build programs against the
target's headers and libraries and then builds the basic tools we need to
enter the target independently of Debian's userspace.

The recipe layout gives each of the 22 numbered build steps its own
annotated Bash script, grouped by chapter in the LFS 13.1-systemd profile.
Read each recipe alongside its corresponding section of the book. The
[toolchain build guide](build-toolchain.md) contains the Windows commands
and acceptance checks for this stage.

### 2A. Understand cross-compilation

Read these before starting the package-specific instructions, in order.

1. [Part III introduction][part3] — the purpose of the temporary system.
2. [Toolchain Technical Notes][toolchain] — how the bootstrap isolates
   the target from the host's libraries and tools.
3. [General Compilation Instructions][compilation] — conventions repeated
   for every package, including extraction, build directories and cleanup.

Pay attention to the distinction between build, host and target systems
in compiler and configure terminology. Learn the roles of the assembler,
linker, compiler, C library, kernel API headers, and dynamic linker. These
concepts explain why LFS performs several passes even on the same CPU
architecture.

**Follow Wisteria:** First read the
[`section2-steps.txt`](../profiles/lfs-13.1-systemd/section2-steps.txt)
build plan, which gives the recipe order, source archive, and extracted
directory for each operation. Then follow
[`build-toolchain.ps1`](../bootstrap/build-toolchain.ps1) into
[`build-toolchain.sh`](../bootstrap/build-toolchain.sh). Find how the
runner uses the Section 1 receipt to validate its starting target and
uses [`run-as-lfs.sh`](../bootstrap/run-as-lfs.sh) to invoke
[`run-build-step.sh`](../bootstrap/run-build-step.sh). The latter handles
fresh extraction, recipe execution, and cleanup for each operation.

### 2B. Build the first cross-toolchain

Start with the [Chapter 5 introduction][chapter5], then read the packages
in order:

| LFS reading | Wisteria recipe |
| --- | --- |
| [Binutils pass 1][binutils-pass1] | [`binutils-pass1.sh`](../profiles/lfs-13.1-systemd/chapter05/binutils-pass1.sh) |
| [GCC pass 1][gcc-pass1] | [`gcc-pass1.sh`](../profiles/lfs-13.1-systemd/chapter05/gcc-pass1.sh) |
| [Linux API headers][linux-headers] | [`linux-headers.sh`](../profiles/lfs-13.1-systemd/chapter05/linux-headers.sh) |
| [Glibc][glibc-cross] | [`glibc.sh`](../profiles/lfs-13.1-systemd/chapter05/glibc.sh) |
| [Libstdc++][libstdcpp] | [`libstdc++.sh`](../profiles/lfs-13.1-systemd/chapter05/libstdc++.sh) |

As you read, distinguish `--prefix`, `--target`, `--host`, `--with-sysroot`,
and `DESTDIR`. Follow where each package's files are installed and what
the tools are intended to compile or link against. The Linux API headers
describe the kernel interfaces that userspace programs use. The running
kernel for this milestone continues to come from WSL2. Read the Glibc
recipe's sanity checks particularly closely to see how the generated
executable's interpreter, header paths, and linker searches establish
that the cross-toolchain is using the intended target files.

### 2C. Build the target's temporary tools

Start with the [Chapter 6 introduction][chapter6]. Follow the individual
package instructions in order, paying particular attention to
[Bash][bash-temp], [Binutils pass 2][binutils-pass2] and
[GCC pass 2][gcc-pass2]. These show how the first cross-toolchain leads to
tools that can run inside the target chroot.

**Follow Wisteria:** Read the
[`chapter06/` recipes](../profiles/lfs-13.1-systemd/chapter06) in the order
listed in the build plan. Compare [`m4.sh`](../profiles/lfs-13.1-systemd/chapter06/m4.sh),
which seeds `config.site`, [`ncurses.sh`](../profiles/lfs-13.1-systemd/chapter06/ncurses.sh)
and [`file.sh`](../profiles/lfs-13.1-systemd/chapter06/file.sh), which first
build host-native tools that the target builds need, and
[`gcc-pass2.sh`](../profiles/lfs-13.1-systemd/chapter06/gcc-pass2.sh),
which installs the compiler that will run in the future LFS system.
Revisit the toolchain technical notes after following these package builds.

### 2D. Understand package checkpoints and recovery

Read the recovery section of the [toolchain build guide](build-toolchain.md)
alongside [`section2-checkpoint.sh`](../bootstrap/section2-checkpoint.sh).
Then trace the step loop and state updates in
[`build-toolchain.sh`](../bootstrap/build-toolchain.sh).

Pay attention to when the checkpoint is written and validated, when the
active step is recorded, and when the completed record replaces it. LFS
package installations can change shared directories and earlier libraries
as well as their own files. A command failure or interruption can leave
those changes incomplete. The rolling checkpoint preserves the whole
pre-step target, including filesystem metadata, until every operation
succeeds. Our restore process extracts a clean tree and places it at the
original `$LFS` path because the cross-toolchain's prefixes and sysroot
refer to that path.

The first validated builds provide real examples to study. In `build-001`,
look at the Binutils pass 1 package log and the completed recipe receipt.
In `build-003`, compare the intentionally interrupted installation log
with the successful retry log. The stage log records how the interrupted
step's checkpoint was restored before the fresh attempt. Both builds
reached one completed step, and their checkpoint files were discarded.
`build-001` then completed GCC pass 1 and reached two completed steps.
The cross-compiler produced valid C and C++ object files, selected the
target sysroot and cross-linker, and installed the expected `limits.h`.
`build-001` then installed 1,032 Linux 7.1.8 API headers and reached three
completed steps. A C compilation probe confirmed that the cross-compiler
resolved these headers from `$LFS/usr/include`. The running kernel is
still supplied by WSL2. `build-001` then built Glibc 2.44 and passed every
toolchain sanity check from Section 5.5. The independent linked-program
probe confirmed the cross-compiler selected the target's C library,
headers, startup objects, and dynamic loader. Review the Glibc package
log's final sanity-check block to see the actual search paths. Finally,
Libstdc++ supplied the C++ standard library and headers. An independent
`iostream` probe linked with the target Libstdc++ and Glibc and requested
the target dynamic loader. All five Chapter 5 steps are complete, so the
cross-toolchain is ready to build the temporary tools in Chapter 6.

M4 was the first target utility installed in Chapter 6. Its executable
requests the target Glibc dynamic loader and library. The recipe also
creates persistent `config.site` answers for Glibc's POSIX spawn
directory-change functions. The configure log shows the explicitly
selected LFS host triplet and one of the cached answers, and a separate
probe confirmed both functions were available through the target Glibc.
Ncurses then demonstrated why some cross-compiled packages also need a
host-native program during the build. Its native `tic` generates terminal
descriptions, and the target gets its own `tic` and Ncurses libraries. A
wide-character C probe verified that `curses.h` and `libncurses.so`
resolve to the target wide-character interface and library.

The remaining Chapter 6 packages install the shell, filesystem and text
utilities, compression tools and build tools needed inside the chroot.
Review the Coreutils recipe's relocation of `chroot` and the Bash
recipe's `sh` symlink. File uses a host-native `file` executable during
its own build to generate the target's magic database, another example
of a build-time dependency on a tool that runs on the host.

Binutils pass 2 installs the target's assembler and linker. GCC pass 2
installs the target's own C and C++ compilers, compiler helpers and
runtime libraries. The pass 2 GCC build took roughly 15 minutes with
four make jobs. By the end of Chapter 6, all 22 recipes had completed.
The final verification used the Debian host's `readelf` to inspect 37
target executables and recursively check their shared-library
dependencies against the target filesystem. Observe the distinction
between the compiler installed under `$LFS/tools` in Chapter 5 and the
native compiler installed under `$LFS/usr/bin` in Chapter 6. The latter
will be available as `/usr/bin/gcc` when the chroot becomes our build
environment in Chapter 7.

The final receipt has `stage=ready` and no active checkpoint. A healthy
rerun validated all the committed recipes and their inputs without
building again. Native execution inside the target begins in Chapter 7.

Use the [toolchain build guide's](build-toolchain.md) inspection commands
to find these files under `/var/lib/wisteria/builds/<build-name>/logs/section2/`
and read `section2.state`.

**Learning checkpoint:** Why does an x86-64 to x86-64 cross-compiler help
isolate the new system from Debian? Why can a program be configured for
`/usr` while its installation is placed under `$LFS`? What changes
between the first and second passes of Binutils and GCC? Why must we
keep the checkpoint until after publishing the completed step receipt,
and why does restoring the target at its original path matter?

## Section 3 — Entering chroot and finishing the bootstrap (Chapter 7)

**Status:** Section 3 is complete and validated in `build-001`. All eight
native temporary package builds, the cleanup and the permanent backup
passed verification, including recovery from controlled failures.

The temporary tools from Section 2 allow us to enter the target and
continue building with its own userspace. Follow the [chroot preparation
guide](prepare-chroot.md) for the first Windows command and acceptance
checks. Read the following sections before the individual temporary
package builds.

### 3A. Enter the chroot and prepare the filesystem

1. [Chapter 7 introduction][chapter7] and [§7.2 Changing Ownership][ownership].
2. [§7.3 Preparing Virtual Kernel File Systems][kernfs] and
   [§7.4 Entering the Chroot Environment][chroot].
3. [§7.5 Creating Directories][creating-dirs] and
   [§7.6 Creating Essential Files and Symlinks][creating-files].
4. The remaining Chapter 7 package instructions, followed by
   [§7.15 Cleaning Up and Saving the Temporary System][saving].

Study why ownership changes before entering the chroot, how the process's
filesystem root and tool lookup change, and why `/dev`, `/proc`, `/sys`,
and `/run` must be made available. The guest and target continue sharing
the WSL2 kernel.

**Follow Wisteria:** [`prepare-chroot.sh`](../bootstrap/prepare-chroot.sh)
validates the Section 2 receipt and uses a rolling checkpoint for the whole
first phase. Read the [ownership recipe](../profiles/lfs-13.1-systemd/chapter07/changing-ownership.sh)
alongside §7.2. Then trace [`run-in-chroot.sh`](../bootstrap/run-in-chroot.sh),
which creates private mount and PID namespaces, mounts the kernel-backed
filesystems, runs a recipe through the target Bash, and releases the mounts.
The namespace restricts mount visibility to the worker's session. The
chroot changes its filesystem root. Both are important to understand as we
build the rest of the system.

Read [creating-directories.sh](../profiles/lfs-13.1-systemd/chapter07/creating-directories.sh)
and [creating-essential-files.sh](../profiles/lfs-13.1-systemd/chapter07/creating-essential-files.sh)
alongside the book's directory and account instructions. Pay attention to
root and temporary directory permissions, the `tester` account for later
package tests, and the symlinks to `/run` and `/proc`. Finally, study
[`verify-chroot.sh`](../profiles/lfs-13.1-systemd/chapter07/verify-chroot.sh).
For the first time our checks executed programs produced with the target's
own compiler and dynamic loader inside the target environment. The Phase 1
logs show the two programs running with the native GCC and G++ 16.2.0.
They also record a recovery exercise: after deliberately failing the
essential-files recipe, the next invocation restored the pre-chapter
checkpoint and replayed the setup. A subsequent verifier correction and
second restoration ended at `stage=chroot-ready`. The healthy rerun did
only the native checks. Host-side inspection during that rerun confirmed
the worker had its own mount and PID namespaces and that all six kernel
filesystem mounts were private. A temporary interruption probe also
verified cleanup after SIGTERM. See the [observed validation results](prepare-chroot.md#observed-phase-1-validation)
for the log filenames and further details to study.

### 3B. Build the additional native temporary tools

Read the [Phase 2 build guide](build-chroot-tools.md) alongside the package
instructions in the pinned book. The build guide links all eight sections
in order and to the matching annotated recipes. Pay particular attention
to Gettext's temporary install of three programs, the Perl module paths,
and how Zlib and mpdecimal precede Python so its native modules can use
those libraries. Python's temporary build defers additional modules until
their dependencies are installed in Chapter 8.

**Follow Wisteria:** [`section3-steps.txt`](../profiles/lfs-13.1-systemd/section3-steps.txt)
lists the archive, expected source directory, and recipe for each package.
Follow [`section3-packages.sh`](../bootstrap/section3-packages.sh) to see
how its package records extend the original Phase 1 receipt. Then trace
[`run-chroot-build-step.sh`](../bootstrap/run-chroot-build-step.sh), which
extracts and verifies the source, runs the recipe within the native shell,
and removes the extracted directory after its smoke check. Compare this
wrapper with Chapter 5–6's `run-build-step.sh`. The native recipes can
install directly under `/usr` because the target is already their root.

Review [`verify-packages.sh`](../profiles/lfs-13.1-systemd/chapter07/verify-packages.sh)
to see how we exercise each installed tool or library inside the chroot.
For example, the Zlib check links a small compression program, while the
Python check imports that library and the C decimal module. Notice where
the runner restores an active package's checkpoint and when it publishes
the new completion record. In `build-001`, Gettext, Bison and Perl finished
before we deliberately failed Zlib after installation. The saved checkpoint
contained the earlier tools, but no Zlib installation. Rerunning restored
that exact package boundary, reverified the first three installed tools,
then retried Zlib and completed the remaining packages. Python verified
its native `zlib` and `_decimal` modules using the libraries from the two
preceding recipes. The final native checks for all eight packages and a
healthy rerun passed, and the receipt now says `stage=packages-ready`.
See the [observed Phase 2 results](build-chroot-tools.md#observed-phase-2-validation)
for the successful package logs and recovery example.

### 3C. Clean up and save the temporary system

Read [§7.15 Cleaning Up and Saving the Temporary System][saving] and the
[Chapter 7 finalization guide](finish-bootstrap.md). The cleanup removes
the temporary documentation, libtool archives and `/tools`. At this point,
the native compiler and libraries under `/usr` must support the remaining
builds without anything from the earlier cross-toolchain.

**Follow Wisteria:** [`cleanup.sh`](../profiles/lfs-13.1-systemd/chapter07/cleanup.sh)
implements the book's three cleanup operations. Read
[`verify-cleanup.sh`](../profiles/lfs-13.1-systemd/chapter07/verify-cleanup.sh)
to see the native C/C++ checks repeated after `/tools` is removed. Then
trace [`section3-finalize.sh`](../bootstrap/section3-finalize.sh). It
commits successful cleanup as a separate recovery boundary, and
[`section3-backup.sh`](../bootstrap/section3-backup.sh) creates the
compressed archive beside the target. Observe why backup creation and
comparison happen after exiting the chroot, releasing its mounts and
clearing temporary script staging. The archive includes the sources and
preserves filesystem metadata. It is retained for Chapter 8, separate
from the rolling checkpoint that protects one active operation.

The [observed Phase 3 results](finish-bootstrap.md#observed-phase-3-validation)
record recovery from three separate boundaries in `build-001`. A failed
cleanup restored the complete pre-cleanup checkpoint, losing none of the
previously installed packages. An actual interruption of XZ compression
left the cleaned target committed and allowed archive creation to restart.
Finally, an interruption after publishing the permanent archive but before
writing the ready receipt was recovered by verifying and adopting the
existing file. Native compiler and tool checks after cleanup passed, and
the permanent `section3-ready.tar.xz` (about 1.14 GiB) was independently
extracted into a clean sibling directory. The complete contents, metadata,
hardlink relationships and pinned input checksums matched the live target.
The temporary restore was removed and the retained backup is now our
starting recovery point for Chapter 8.

**Learning checkpoint:** What changes when the target becomes `/` for a
chroot process? Which interfaces still come from the WSL2 kernel, and
why are they needed by the package builds? How does a private mount
namespace affect the view of those interfaces from the Debian host? Why
do we create the checkpoint before changing ownership and mounting them?
Why are the Zlib and mpdecimal libraries needed before Python, and why
does a failed installation require restoring the filesystem before retrying?
Why can we now delete `/tools`? What distinguishes the retained Chapter 7
backup from the rolling package checkpoint?

## Section 4 — Building the final base system (Chapter 8)

**Status:** Planned.

Chapter 8 builds the final base system with the temporary environment
completed in Chapter 7. It is the largest package-building phase. Its
introduction, package order and testing guidance are especially important.

Start with [Chapter 8 introduction][chapter8] and
[§8.2 Package Management][pkgmgt]. Follow the package instructions in
book order. When reviewing this stage as a whole, pay particular attention
to [Glibc][glibc-final], [Binutils][binutils-final], [GCC][gcc-final], and
[Systemd][systemd]. Use [Appendix C — Dependencies][dependencies] as a
reference to understand build, runtime and test dependencies. Finish with
the chapter's [debugging symbols][debug], [stripping][stripping] and
[cleanup][cleanup] sections.

Study the difference between temporary builds and final installations,
why package tests matter for the central toolchain, and how build logs
distinguish expected chroot-related test failures from unexpected ones.
The milestone follows the book's complete package sequence, including
the GRUB userspace package.

**Learning checkpoint:** Why are libraries and toolchain packages built
again in Chapter 8? What evidence would make you confident that the final
compiler, linker, libraries and other packages work together?

## Section 5 — Configuring and verifying the system (Chapters 9–11)

**Status:** Planned.

These chapters turn the installed packages into a configured Linux system.
Read them with the first milestone's WSL2 chroot goal in mind.

1. [Chapter 9 — System Configuration][chapter9]. Review each subsection
   to understand configuration of networking, devices, the clock and
   console, locale, shell behavior, and systemd. Pay particular attention
   to [locale][locale], [inputrc][inputrc], and [shells][shells], which
   affect the userspace experience inside the chroot.
2. [Chapter 10 — Making the LFS System Bootable][chapter10]. Read
   [fstab][fstab], [building the kernel][kernel], and [GRUB setup][grub]
   to understand what a separately bootable system requires. The initial
   milestone's proposed adaptation defers the separate boot filesystem
   table, kernel image, bootloader deployment and reboot until boot
   testing becomes part of the project.
3. [§11.1 The End][end] describes release metadata. The remaining
   Chapter 11 sections cover rebooting and further work with a completed
   LFS system.

The milestone's proposed end-to-end acceptance check is to perform two
clean builds from the same pinned inputs, enter each completed chroot, and
compile and run a dynamically linked C program using its final toolchain.

**Learning checkpoint:** What components make up a usable Linux userspace,
and what additional components and configuration are needed to boot a
standalone distribution? What does creating and running a dynamically
linked C executable inside our chroot demonstrate?

[book]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/
[lfs-how]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter01/how.html
[package-rationale]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/prologue/package-choices.html
[host-reqs]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter02/hostreqs.html
[stages]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter02/stages.html
[partition]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter02/creatingpartition.html
[filesystem]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter02/creatingfilesystem.html
[about-lfs]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter02/aboutlfs.html
[mounting]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter02/mounting.html
[sources]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter03/introduction.html
[packages]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter03/packages.html
[patches]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter03/patches.html
[layout]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter04/creatingminlayout.html
[adding-user]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter04/addinguser.html
[environment]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter04/settingenvironment.html
[sbus]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter04/aboutsbus.html
[tests]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter04/abouttestsuites.html
[part3]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/partintro/introduction.html
[toolchain]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/partintro/toolchaintechnotes.html
[compilation]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/partintro/generalinstructions.html
[chapter5]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter05/introduction.html
[binutils-pass1]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter05/binutils-pass1.html
[gcc-pass1]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter05/gcc-pass1.html
[linux-headers]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter05/linux-headers.html
[glibc-cross]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter05/glibc.html
[libstdcpp]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter05/gcc-libstdc%2B%2B.html
[chapter6]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/introduction.html
[bash-temp]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/bash.html
[binutils-pass2]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/binutils-pass2.html
[gcc-pass2]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/gcc-pass2.html
[chapter7]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/introduction.html
[ownership]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/changingowner.html
[kernfs]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/kernfs.html
[chroot]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/chroot.html
[creating-dirs]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/creatingdirs.html
[creating-files]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/createfiles.html
[saving]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/cleanup.html
[chapter8]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/introduction.html
[pkgmgt]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/pkgmgt.html
[glibc-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/glibc.html
[binutils-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/binutils.html
[gcc-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gcc.html
[systemd]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/systemd.html
[dependencies]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/appendices/dependencies.html
[debug]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/aboutdebug.html
[stripping]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/stripping.html
[cleanup]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/cleanup.html
[chapter9]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter09/introduction.html
[locale]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter09/locale.html
[inputrc]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter09/inputrc.html
[shells]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter09/etcshells.html
[chapter10]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter10/introduction.html
[fstab]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter10/fstab.html
[kernel]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter10/kernel.html
[grub]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter10/grub.html
[end]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter11/theend.html
