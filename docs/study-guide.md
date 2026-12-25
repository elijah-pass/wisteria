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
verified. Section 4 Phase 1 is complete in `build-001`, with the first
three Chapter 8 packages installed and checked. Glibc's critical test
suite, the package checkpoint recovery, a healthy rerun, and the
permanent Chapter 7 reset on a disposable copy all passed. Section 4
Phase 2 is also complete in `build-001`. All 16 new packages passed their
native readiness checks and applicable tests. Interrupted Lz4 recovery,
Tcl's test-evidence recovery, and a healthy rerun of all 19 Chapter 8
packages passed. Section 4 Phase 3 is complete in `build-001`, with
30 of 80 Chapter 8 packages committed. The final Binutils and GCC test
results were reviewed against the release reference, the installed native
toolchain passed its sanity checks, and MPC's interrupted installation
was recovered from its rolling checkpoint. A healthy rerun verified
all 30 committed packages and preserved their completion records.
Section 4 Phase 4 is complete through Automake, with 46 of 80 Chapter 8
packages installed and verified. The Gperf rollback preserved all prior
package records and test files. A healthy rerun verified the full prefix.
Phase 5 installed and verified 11 more packages through Meson. The
mpdecimal recovery restored the first 50 packages and a healthy rerun
verified all 57. Phase 6 installed and verified the next 15 packages
through Vim. Phase 7 installed the final eight Chapter 8 packages.
The full rerun verified all 80. Phase 8 completed cleanup and verified
rollback and symbol retention. Section 5 begins with §§9.7–9.9.
Both login shells, the Readline checks, checkpoint recovery and a healthy
rerun passed on `build-001`.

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

**Status:** Phases 1–7 (§§8.3–8.82) are implemented and validated in
`build-001`, with all 80 Chapter 8 packages committed through E2fsprogs.
Phase 8 completed cleanup and verified all 80 installations again.

Chapter 8 builds the final base system with the temporary environment
completed in Chapter 7. It is the largest package-building phase. Its
introduction, package order and testing guidance are especially important.

Start with [Chapter 8 introduction][chapter8] and
[§8.2 Package Management][pkgmgt], then revisit [§4.6 About the Test
Suites][tests]. Use [Appendix C — Dependencies][dependencies] as a
reference to understand build, runtime and test dependencies.

### 4A. Establish the final C library and its supporting data

Read the first three package instructions in order and follow the
[system build guide](build-system.md) for the Windows command, the
checkpoint procedure and the Phase 1 acceptance checks.

1. [§8.3 Man-pages][man-pages-final] supplies the documentation for
   Linux's system calls, C library interfaces and related conventions.
2. [§8.4 Iana-Etc][iana-etc-final] supplies the names and numbers used to
   identify network protocols and services.
3. [§8.5 Glibc][glibc-final] builds, tests and installs the final native
   C library. The section also creates the locale archive, timezone
   data and name service and dynamic-loader configuration.

**Follow Wisteria** by reading
[`section4-steps.txt`](../profiles/lfs-13.1-systemd/section4-steps.txt),
which records all 80 packages in book order. Trace
[`build-system.ps1`](../bootstrap/build-system.ps1) into
[`build-system.sh`](../bootstrap/build-system.sh), and then read
[`section4-handoff.sh`](../bootstrap/section4-handoff.sh). Observe how
the new runner checks the completed Chapter 7 receipt and the permanent
backup before publishing the first Section 4 state. The rolling
checkpoint still protects each active package. The retained Chapter 7
backup provides a way to restart the whole chapter if needed.

Read [`run-system-build-step.sh`](../bootstrap/run-system-build-step.sh)
alongside the individual
[`chapter08/` recipes](../profiles/lfs-13.1-systemd/chapter08).
This wrapper extracts a fresh tree and checks the archive against the
pinned manifest. Its source-input helper also verifies supplemental
archives and patches, such as those used by Glibc. The host collects
detailed test outputs alongside each recipe log under the named build,
so that recovery can restore a checkpoint and retain the test evidence.

Study [`glibc.sh`](../profiles/lfs-13.1-systemd/chapter08/glibc.sh)
and [`glibc-tests.sh`](../profiles/lfs-13.1-systemd/chapter08/glibc-tests.sh)
closely. Glibc's test suite is critical because nearly every native
program relies on this library. The recipe runs it before installation,
preserves the suite's results and treats unexplained failures as build
failures. The book documents a few specific failures and timeout cases.
Its [published test logs][lfs-test-results] provide a reference when
reviewing the results of the first build.

After installation, the configuration files establish local account
and service resolution, standard library lookup locations, and the locale
data later package tests need. Wisteria uses UTC as the default local
timezone for this milestone. Read
[`verify-phase1.sh`](../profiles/lfs-13.1-systemd/chapter08/verify-phase1.sh)
to see how a new chroot process can exercise the replacement C library
with compiled native C and C++ programs. It compares Iana-Etc data to
the pinned archive and checks representative manual pages against their
archived contents after applying the upstream version-header substitution.
It also exercises Glibc's loader, name service databases, locales and
timezone.

The implementation passed Bash syntax checks and PowerShell parsing.
Before the Chapter 8 handoff, a read-only inspection of `build-001`
matched all 20,635 entries in the cleaned rootfs against the unchanged
Chapter 7 backup. The 80 planned archive names and expected extraction
directories match the cached inputs.

**Observed Phase 1 validation**

- Man-pages installed 3,096 entries. Its initial verification failed
  after installation because the verifier had expected raw archived page
  contents. After a checkpoint rollback, the corrected verifier reproduced
  the upstream version-header substitution and passed. Iana-Etc's installed
  databases matched the pinned archive exactly.
- A controlled SIGTERM after Iana-Etc installation preserved the completed
  Man-pages record, the checkpoint and the interruption diagnostic. All
  private mounts and the workspace lock were released. The next invocation
  restored the checkpoint and committed Iana-Etc after verification.
- Glibc's successful package attempt took 1,429 seconds. Its full test
  summary recorded 7,375 results, comprising 6,767 PASS, 16 XFAIL,
  591 UNSUPPORTED and one FAIL. The only failure was `io/tst-lchmod`,
  accepted after its diagnostic confirmed the book's documented
  descriptor-path issue inside the chroot. There were no XPASS, unresolved
  or unexplained failures.
  The complete suite evidence is preserved alongside the build log.
- The final native C and C++ execution probes, name service and dynamic
  loader checks, all 34 required locales, and the UTC timezone passed.
  ELF inspection also confirmed the `.debug_info`, `.debug_line` and
  `.symtab` sections in both libc and its dynamic loader.
- A healthy rerun verified the installed packages and preserved the three
  completion records at the Phase 1 boundary. The receipt recorded
  `stage=building`, an inactive step and no checkpoint. All temporary and
  staged work paths and target mounts were cleaned up. The Chapter 7
  receipt and backup digests remained intact.
- The permanent reset passed on a disposable copy with two committed
  Chapter 8 packages. Its restored filesystem matched all 20,635 archive
  entries and verified all 94 release inputs. The prior receipt was saved,
  the reset receipt recorded zero packages, and the main build and its
  archive were preserved.

Use the [system build guide](build-system.md) to find the actual logs,
including the Glibc test evidence and the reset verification, and trace
the recovery decisions back to the code.

### 4B. Prepare the final development libraries and toolchain test infrastructure

Phase 2 builds sixteen packages in book order, beginning with compression
libraries used by later programs and ending with Pkgconf. It prepares the
dependencies and test infrastructure for the final Binutils and GCC
installations in Phase 3. Read the following groups in order, then trace
each individual recipe.

**Compression libraries and tools (§§8.6–8.10)**

- [Zlib][zlib-final] provides the DEFLATE compression API used by many
  other programs. Its [`zlib.sh`](../profiles/lfs-13.1-systemd/chapter08/zlib.sh)
  recipe tests both library forms before removing the installed static
  archive according to the book.
- [Bzip2][bzip2-final] provides another compressor and shared library.
  Follow [`bzip2.sh`](../profiles/lfs-13.1-systemd/chapter08/bzip2.sh) to
  understand why the shared and normal builds have separate Makefiles,
  how the pinned patch installs documentation and how compatibility links
  preserve the expected library and executable names.
- [Xz][xz-final], [Lz4][lz4-final] and [Zstd][zstd-final] provide three
  more compression formats. Compare
  [`xz.sh`](../profiles/lfs-13.1-systemd/chapter08/xz.sh),
  [`lz4.sh`](../profiles/lfs-13.1-systemd/chapter08/lz4.sh) and
  [`zstd.sh`](../profiles/lfs-13.1-systemd/chapter08/zstd.sh) to see how
  different build systems select the installation prefix, build shared
  libraries and run native tests. Lz4's checks use one job as specified
  by the book.

**File identification, terminal input and regular expressions
(§§8.11–8.13)**

- Read [File][file-final] and
  [`file.sh`](../profiles/lfs-13.1-systemd/chapter08/file.sh). The native
  program and `libmagic` classify file contents using a signature
  database. With the compression libraries in place, configure can
  discover their development headers and libraries automatically.
- [Readline][readline-final] and
  [`readline.sh`](../profiles/lfs-13.1-systemd/chapter08/readline.sh)
  introduce command-line editing and history. Pay attention to the
  explicit dependency on wide-character Ncurses, the removal of embedded
  library search paths, and the input-handling source correction. The
  optional formatted documentation is installed for later reading.
- [PCRE2][pcre2-final] and
  [`pcre2.sh`](../profiles/lfs-13.1-systemd/chapter08/pcre2.sh) show how
  those earlier dependencies come together. PCRE2 supports Unicode and
  just-in-time regular expression compilation. Its `pcre2grep` can search
  Zlib- and Bzip2-compressed files and its interactive `pcre2test` program
  uses Readline.

**Language processing and development utilities (§§8.14–8.16)**

- [M4][m4-final] expands macros and is used by GNU build tooling. Compare
  the final [`m4.sh`](../profiles/lfs-13.1-systemd/chapter08/m4.sh) with
  its earlier Chapter 6 recipe to understand how the native environment
  permits ordinary configure-time feature detection.
- [Bc][bc-final] installs the arbitrary-precision calculator and the
  reverse-Polish calculator `dc`. Read
  [`bc.sh`](../profiles/lfs-13.1-systemd/chapter08/bc.sh) to see why the
  book excludes tests that require an already installed calculator to
  generate their reference data and how Readline provides line editing.
- [Flex][flex-final] generates programs that recognize lexical patterns
  in text. Review [`flex.sh`](../profiles/lfs-13.1-systemd/chapter08/flex.sh)
  and distinguish the generator, the code it emits and the associated
  shared library. The `lex` links support older software that calls the
  scanner generator by its traditional name.

**The toolchain test stack (§§8.17–8.19)**

Read [Tcl][tcl-final], [Expect][expect-final] and [DejaGNU][dejagnu-final]
together. Tcl is the scripting language that Expect extends with
automation of interactive programs. Expect needs working pseudoterminals
(PTYs) so a script can drive a program as a terminal user would. DejaGNU
uses Expect to coordinate and report test cases, including the upcoming
Binutils and GCC suites.

Trace [`tcl.sh`](../profiles/lfs-13.1-systemd/chapter08/tcl.sh) to see the
installation of private headers needed by Expect, the replacement of
temporary source paths in the configuration scripts and the use of a
UTF-8 locale for testing. The recipe runs the complete test target
serially so Tcl's core and bundled extension summaries remain distinct.
Observe how the result parser accounts for the three optional database
drivers whose client libraries are outside the pinned LFS base system.
The optional Tcl HTML documentation is extracted from its independently
checksum-verified archive. Then study
[`expect.sh`](../profiles/lfs-13.1-systemd/chapter08/expect.sh), which
checks the PTY interface and applies the pinned compiler compatibility
patch. Finally, read
[`dejagnu.sh`](../profiles/lfs-13.1-systemd/chapter08/dejagnu.sh) to see
how the test harness and its documentation are built and tested.
Revisit [§7.3 Preparing Virtual Kernel File Systems][kernfs] if the PTY
probe's dependency on `devpts` is unfamiliar.

**Build execution and package metadata (§§8.20–8.21)**

- [Ninja][ninja-final] executes a dependency graph and runs independent
  build commands in parallel. Read
  [`ninja.sh`](../profiles/lfs-13.1-systemd/chapter08/ninja.sh) to follow
  the native bootstrap self-build and the book's optional `NINJAJOBS`
  adaptation. This allows later projects that invoke Ninja internally to
  honor the selected Wisteria job count. Ninja's full upstream suite
  requires CMake, so the book uses the bootstrap self-build at this stage.
- [Pkgconf][pkgconf-final] queries library metadata in `.pc` files, such
  as include directories and linker options. It is installed before the
  final Meson package, even though the Pkgconf release now needs Meson
  to build. Follow
  [`pkgconf.sh`](../profiles/lfs-13.1-systemd/chapter08/pkgconf.sh) to see
  the checksum-verified Meson 1.12.0 archive unpacked inside Pkgconf's
  source tree. The recipe runs the pinned Python entry point directly,
  builds and tests Pkgconf with Ninja, and the ordinary source cleanup
  removes that temporary Meson copy. The final Meson installation later in
  Chapter 8 can then use Pkgconf. The recipe also sets Meson's separate
  test-worker count and preserves its registered test list and results.

**Follow Wisteria** through
[`build-system.sh`](../bootstrap/build-system.sh) and its ordered package
plan again. Phase 2 extends the supported prefix to 19 packages. Each
recipe runs the prescribed upstream tests in the private chroot and
preserves its console and available detailed reports. Test omissions
specified by the book, including Readline's absent test suite and Ninja's
bootstrap-based validation, are explained by their recipes. An unexplained
failure stops the package at its rolling checkpoint.

After a successful installation and source cleanup, the runner stages
[`verify-phase1.sh`](../profiles/lfs-13.1-systemd/chapter08/verify-phase1.sh)
and
[`verify-phase2.sh`](../profiles/lfs-13.1-systemd/chapter08/verify-phase2.sh)
in a fresh chroot. The Phase 2 verifier adds compression round trips,
native programs compiled against installed headers and shared libraries,
scanner generation, scripting and test-harness exercises, and build and
metadata probes. Observe how the verifier inspects headers, shared
libraries, ELF dependencies and symlinks as well as executing programs.
Successful earlier packages keep their completion records during a later
package failure and retry.

**Observed Phase 2 validation**

- Zlib completed its three compression tests and Bzip2's six sample
  comparisons passed. Xz passed all 19 tests, and Zstd's suite completed
  successfully. Lz4 ran all seven prescribed test groups. A controlled
  SIGTERM after its successful suite and installation left a verified
  rolling checkpoint and preserved its actual test log and interruption
  diagnostic. Recovery restored the six earlier committed packages and
  retried Lz4 successfully. The original and recovery copies of the test
  log and diagnostic were byte-identical.
- File classified all 83 pinned fixtures with results matching the
  archive. Readline has no upstream test suite in this release, and its
  installed editing and history APIs and shared-library linkage passed
  native verification. PCRE2 passed all four upstream test groups,
  including internal matching and JIT cases, and its native probes
  verified Unicode, all three code-unit widths and compressed input.
- M4's portability suite recorded 334 PASS and 48 SKIP, and its macro
  suite recorded 236 passes and seven feature-dependent skips. Bc and Dc
  passed the selected upstream arithmetic and error-handling tests. Flex
  passed all 114 tests, and a generated scanner was compiled, linked with
  the installed library and run successfully.
- Tcl's initial run completed its available assertions, but the result
  parser stopped installation on error diagnostics from optional TDBC
  database drivers. The pinned LFS system lacks the external MySQL,
  ODBC and PostgreSQL client libraries these drivers load at runtime.
  After rolling checkpoint recovery, a corrected, serial execution of the
  complete suite recorded 48,269 assertions with 44,729 PASS, 3,540 SKIP
  and zero failed assertions. The five unavailable backend suite runs
  had zero assertions and the exact missing-library and test-file
  diagnostics. The parser accounted for each of these dependency
  exclusions individually, and the six available suite groups passed.
  The initial test evidence was preserved unchanged through recovery.
- Expect's PTY preflight passed, all 29 upstream tests passed and its
  installed terminal dialogue worked. DejaGNU recorded 604 top-level
  passes across four test groups. Ninja rebuilt itself and executed the
  installed dependency-graph probe. Pkgconf's 32 Meson-registered test
  groups all passed. Within its integration groups, 421 of 425 pinned
  test fixtures passed and four declared Windows-only cases were skipped
  on Unix. The installed `.pc` metadata queries and compatibility links
  passed, and the temporary Meson build sources were cleaned up.
- The completed receipt records all 19 package fingerprints in order,
  with the Chapter 7 receipt and permanent backup digests intact. The
  healthy rerun verified the entire prefix without recompiling packages
  and preserved the receipt's bytes, inode and modification time. All
  94 pinned source inputs passed their checksum checks. The rolling
  checkpoint, temporary build trees, staging and restore paths were
  cleaned up, all private mounts were released, and the workspace lock
  was available. ELF checks confirmed the final Glibc debugging sections
  remained present.

Use the [system build guide](build-system.md) for the Windows commands,
package boundaries, detailed test evidence, log locations and recovery
checks. The verified Phase 2 boundary prepares `build-001` for the final
compiler and linker builds in Phase 3.

**Learning checkpoint:** Why do a compression library's C API and its
command-line utility both need checks? How does a shared library's ELF
dependency differ from a `.pc` file's metadata? Why does Expect depend
on a kernel PTY interface when its Tcl scripts run in userspace? How do
Tcl's saved test summaries distinguish a failed assertion, a skipped
assertion and an unavailable optional backend? What breaks the
Pkgconf–Meson dependency cycle, and why do Ninja and its test runner
need appropriate job limits?

### 4C. Install the final native compiler and system libraries

Phase 3 builds eleven packages in book order. Its final Binutils and GCC
installations use the native build environment established in Chapter 7,
the final Glibc in Phase 1 and the supporting libraries and test tools
in Phase 2. These final compiler and linker tools become the foundation
for the rest of Chapter 8. Read the following groups in order and trace
the corresponding recipes.

**Final assembler, linker and binary tools (§8.22)**

Read [Binutils][binutils-final] and then
[`binutils.sh`](../profiles/lfs-13.1-systemd/chapter08/binutils.sh).
Compare this build to the two temporary Binutils passes in Section 2
of this guide. The final configuration uses the standard target
library directories, shared libraries, the native Zlib and plugin
support. GCC will later use the plugin mechanism for link-time
optimization (LTO). Pay attention to the distinction between an ELF
object file, a static archive, a shared library and an executable, and
how `as`, `ar`, `ld`, `nm` and `readelf` participate in handling them.
The runner stages
[`binutils-tests.sh`](../profiles/lfs-13.1-systemd/chapter08/binutils-tests.sh)
alongside the recipe. It preserves the DejaGNU `.sum` and `.log` files
for the independent suites, including assembler, linker and profiling
tools, and checks that the suites actually completed.

**Compiler mathematical dependencies (§§8.23–8.25)**

GCC relies on three distinct mathematical libraries. Read their package
instructions in order, alongside their Wisteria recipes.

- [GMP][gmp-final] provides arbitrary-precision integer and rational
  arithmetic and a floating-point interface. Study
  [`gmp.sh`](../profiles/lfs-13.1-systemd/chapter08/gmp.sh) for the C and
  C++ interfaces, the compiler-probe source correction and the critical
  tests, including the book's minimum passing-test count.
- [MPFR][mpfr-final] builds on GMP for multiple-precision floating-point
  arithmetic with controlled rounding. Read
  [`mpfr.sh`](../profiles/lfs-13.1-systemd/chapter08/mpfr.sh) to understand
  the thread-safe build and its required test coverage.
- [MPC][mpc-final] uses GMP and MPFR for multiple-precision complex
  arithmetic. Read
  [`mpc.sh`](../profiles/lfs-13.1-systemd/chapter08/mpc.sh) to see the
  native shared-library installation and test suite.

Each recipe keeps the individual Automake test reports, so test results
can be checked against their corresponding diagnostics. The generated
HTML documentation is installed for later reading.

**Filesystem attributes, access control and capabilities (§§8.26–8.28)**

- [Attr][attr-final] and
  [`attr.sh`](../profiles/lfs-13.1-systemd/chapter08/attr.sh) introduce
  extended attributes (xattrs), named metadata associated with files and
  directories. The upstream test suite exercises the extended-attribute
  support provided by the WSL2 kernel on the target's ext4 filesystem.
- [ACL][acl-final] and
  [`acl.sh`](../profiles/lfs-13.1-systemd/chapter08/acl.sh) add POSIX
  access control lists, which extend ordinary owner, group and other
  permissions with entries for named users and groups. The book explains
  one known failure of its copy-preservation test because the temporary
  Coreutils package was built before ACL support became available. Study
  the recipe's result and diagnostic checks for that specific failure,
  and the upstream expected-failure records for the NFS tests.
- [Libcap][libcap-final] and
  [`libcap.sh`](../profiles/lfs-13.1-systemd/chapter08/libcap.sh) install
  the user-space tools and shared libraries for Linux capabilities,
  which partition privilege into individually managed permissions. The
  book's library and thread tests exercise capability handling without
  requiring the separately provided privileged test target.

Notice the kinds of filesystem and kernel interfaces each package needs.
The native verifier works in its temporary probe directory, using
extended attribute and ACL round trips and setting, reading and removing
a capability on a disposable file. The capability probe does not need
to launch a file with an assigned capability.

**Password hashing, account management and text processing (§§8.29–8.31)**

- Read [Libxcrypt][libxcrypt-final] and
  [`libxcrypt.sh`](../profiles/lfs-13.1-systemd/chapter08/libxcrypt.sh).
  The library provides one-way password hashing, including Yescrypt.
  The pinned procedure enables the specified modern and compatible
  algorithms and uses the current `libcrypt.so.2` ABI. The book's optional
  second build to supply the older `libcrypt.so.1` ABI for prebuilt
  programs is outside the source-built milestone. Its test suite
  distinguishes actual failures from cases involving disabled algorithms.
- Read [Shadow][shadow-final] and
  [`shadow.sh`](../profiles/lfs-13.1-systemd/chapter08/shadow.sh). Study
  `login.defs`, the conversion to protected user and group databases,
  the default user group and the subordinate ID files. Shadow supplies
  the account tools and `su` needed for the following compiler tests.
  Section 8.30.3 calls for selecting a root password interactively. The
  chroot-only milestone defers that step and explicitly keeps root locked
  until the user configures password authentication. The recipe and
  verifier check the lock and protected database metadata without printing
  password fields. The unprivileged `tester` account from Chapter 7
  remains available to root through `su` for the later test suites.
- Read [Gawk][gawk-final] and
  [`gawk.sh`](../profiles/lfs-13.1-systemd/chapter08/gawk.sh). Gawk
  provides field-oriented text processing and now uses the final GMP
  and MPFR libraries for multiple-precision arithmetic. The recipe
  transfers ownership of its extracted source tree to `tester` for the
  book's native test suite and installs the optional documentation.

**Final GCC and native toolchain checks (§8.32)**

Read [GCC][gcc-final] and
[`gcc.sh`](../profiles/lfs-13.1-systemd/chapter08/gcc.sh), which builds
the final native C and C++ compilers and their runtime libraries. The
configuration uses the final Binutils linker and mathematical libraries.
Pay particular attention to position-independent executables (PIE),
stack-smashing protection (SSP), the compiler's include search paths
and the standard target library directory. GCC begins with the existing
native temporary compiler, so this final recipe uses the book's
non-bootstrap configuration.

Study [`gcc-tests.sh`](../profiles/lfs-13.1-systemd/chapter08/gcc-tests.sh)
alongside the book's critical test instructions. The recipe transfers
the generated build tree to the unprivileged `tester` account to
execute the full suite using the Tcl, Expect and DejaGNU infrastructure
installed in Phase 2. The root-owned attempt logs preserve the native
test evidence and the upstream summary output. The book identifies
certain expected failures involving the compiler's default hardening
options or processor instructions. The classifier uses the reported
test and diagnostic evidence to distinguish those cases from unexplained
failures.

Before committing GCC, the recipe saves the book's verbose compiler and
linker sanity diagnostics. Review the startup objects, header and
library search paths and ELF interpreter, as well as the installed LTO
plugin connection to Binutils. Then read
[`verify-phase3.sh`](../profiles/lfs-13.1-systemd/chapter08/verify-phase3.sh)
for the fresh-chroot checks of the installed packages. Its final GCC
verification compiles a native program with the default PIE and SSP
settings and exercises LTO across an archive. The verifier reuses the
earlier phase checks as part of the complete 30-package prefix. Wisteria
continues to retain debugging symbols.

**Follow Wisteria** through the updated
[`build-system.sh`](../bootstrap/build-system.sh) runner and
[`section4-steps.txt`](../profiles/lfs-13.1-systemd/section4-steps.txt)
package plan. The rolling package checkpoints and saved test evidence
continue to protect completed work. The staged Binutils and GCC test
helpers contribute to the corresponding recipe fingerprints, because
changes to their result classification matter to a completion record.
Refer to the [observed Phase 3 validation](build-system.md#observed-phase-3-validation)
for the actual test dispositions, recovery exercises and acceptance
checks. Study how the failed Binutils profiling test was matched to its
reference diagnostic, and how the MPC interruption demonstrated a full
package rollback. The GCC compile and test suite completed before a
false-positive classifier check blocked installation. The specific
AddressSanitizer test deliberately exhausts its address space and
expects the resulting diagnostic. The preserved logs allowed us to
correct and replay the classifier, then finish the same tested build
while retaining its checkpoint until installation and verification
succeeded. The complete GCC suite recorded 511,240 passes. All 72
failures and two unexpected successes matched documented release cases.
The standard runner then reverified all 30 packages without rebuilding.

**Learning checkpoint:** Why do GCC's integer, floating-point and complex
arithmetic dependencies need different libraries? How do user and group
ACL entries relate to ordinary mode bits, and how are Linux capabilities
distinct from those permissions? What is the difference between storing
an account's password hash in `/etc/shadow` and hashing a synthetic input
as part of a library test? Why are the GCC tests run as an unprivileged
account? How can a native link test demonstrate that the final compiler
selects the correct headers, startup objects and runtime interpreter?
What makes LTO depend on both the compiler and linker?

### 4D. Build the final terminal, language and build tools (Phase 4)

The native compiler is complete. Phase 4 replaces the temporary terminal,
text processing and shell programs and introduces libraries and developers'
utilities that the rest of Chapter 8 builds against. This is also where
Perl graduates from a temporary interpreter into a final shared, threaded
installation, and the GNU build tools become available together.

Read these groups in book order, then trace the linked annotated recipes.
The [Phase 4 build guide](build-system.md#phase-4-package-instructions-and-verification)
records each package's tests and Wisteria's adaptations.

**Terminal libraries, text and processes**

1. [§8.33 Ncurses][ncurses-final] and
   [`ncurses.sh`](../profiles/lfs-13.1-systemd/chapter08/ncurses.sh).
   Ncurses provides a terminal capability database (terminfo) and a
   programming interface for screen and terminal applications. The wide
   library supports multibyte text. The recipe combines a staged
   installation (`DESTDIR`) with a copy that removes existing destinations
   before replacement. Read how this lets a shell finish using its old
   mapped shared library while future shells load the new file. Observe
   the header adjustment, compatibility symlinks and pkg-config aliases.
   The optional documentation is installed. The additional legacy ABI 5
   build is for binary-only software or LSB compatibility, neither of
   which is required for this source-built milestone.
2. [§8.34 Sed][sed-final] and
   [`sed.sh`](../profiles/lfs-13.1-systemd/chapter08/sed.sh).
   Sed transforms streams of text with pattern matching and editing
   commands. Its final build installs HTML documentation and runs its
   upstream suite under the unprivileged `tester` account.
3. [§8.35 Psmisc][psmisc-final] and
   [`psmisc.sh`](../profiles/lfs-13.1-systemd/chapter08/psmisc.sh).
   These tools inspect processes, their hierarchy and open resources.
   Revisit how the private PID namespace used by the build limits the
   process view available through `/proc`.
4. [§8.36 Gettext][gettext-final] and
   [`gettext.sh`](../profiles/lfs-13.1-systemd/chapter08/gettext.sh).
   Trace how translators' message catalogs become compiled files and how
   programs select messages for a locale. The installed development tools
   also generate localization infrastructure for later source packages.
5. [§8.37 Bison][bison-final] and
   [`bison.sh`](../profiles/lfs-13.1-systemd/chapter08/bison.sh).
   Bison translates a grammar into parser code. Compare this with Flex
   in Phase 2, which recognizes tokens. The verifier generates a small
   parser and compiles it with the new native C compiler.

**Shell and library tools**

6. [§8.38 Grep][grep-final] and
   [`grep.sh`](../profiles/lfs-13.1-systemd/chapter08/grep.sh).
   Compare basic, extended, fixed-string and Perl-compatible matching.
   The book's small patch to the legacy wrapper warning matters because
   subsequent package test harnesses compare program output.
7. [§8.39 Bash][bash-final] and
   [`bash.sh`](../profiles/lfs-13.1-systemd/chapter08/bash.sh).
   The final Bash uses the Readline library installed in Phase 2. Study
   how Expect starts its unprivileged test suite with a pseudoterminal,
   using the Tcl/Expect infrastructure installed earlier. The shell
   needs a controlling terminal for tests of interactive behavior.
   The book's manual shell restart becomes the runner's fresh invocation
   of the installed Bash after source cleanup and log collection.
8. [§8.40 Libtool][libtool-final] and
   [`libtool.sh`](../profiles/lfs-13.1-systemd/chapter08/libtool.sh).
   Libtool gives build systems a portable way to produce shared libraries,
   while Libltdl supports dynamic loading. Revisit ELF shared objects,
   library SONAMEs and how a program can load a module at runtime.
9. [§8.41 GDBM][gdbm-final] and
   [`gdbm.sh`](../profiles/lfs-13.1-systemd/chapter08/gdbm.sh).
   This library stores and retrieves key-value records. Its compatibility
   interface provides older DBM functions, which later scripting libraries
   may use. Native probes create and read disposable databases.
10. [§8.42 Gperf][gperf-final] and
    [`gperf.sh`](../profiles/lfs-13.1-systemd/chapter08/gperf.sh).
    Gperf generates a hash function for a predefined set of keys. Study
    how the test harness compares its generated output to expected files,
    and how the verifier compiles the generated lookup code.

**XML, network clients, pager and Perl**

11. [§8.43 Expat][expat-final] and
    [`expat.sh`](../profiles/lfs-13.1-systemd/chapter08/expat.sh).
    Expat is a streaming XML parser. It reports parsing events through
    callbacks, allowing an application to work through an input stream.
    The library and `xmlwf` utility verify the format and error handling.
12. [§8.44 Inetutils][inetutils-final] and
    [`inetutils.sh`](../profiles/lfs-13.1-systemd/chapter08/inetutils.sh).
    This package adds the book's selected network clients and tools.
    The test suite includes commands that could change the shared WSL
    hostname or network interface state. Read how the recipe creates a
    private UTS namespace for the hostname and a private network namespace
    with only its own loopback interface. This builds on the mount and
    PID namespace concepts from Chapter 7.
13. [§8.45 Less][less-final] and
    [`less.sh`](../profiles/lfs-13.1-systemd/chapter08/less.sh).
    Less is an interactive text pager. It uses the terminal facilities
    from Ncurses and becomes Perl's configured pager in the next package.
14. [§8.46 Perl][perl-final] and
    [`perl.sh`](../profiles/lfs-13.1-systemd/chapter08/perl.sh).
    Compare with the minimal Perl from Chapter 7. The final interpreter
    uses system compression libraries, enables threads and shared Libperl,
    and defines module paths for core, local site and vendor modules.
    Study how the harness runs independent tests with `TEST_JOBS` and
    how the native verifier inspects the installed configuration and modules.

**GNU Autotools**

15. [§8.47 Autoconf][autoconf-final] and
    [`autoconf.sh`](../profiles/lfs-13.1-systemd/chapter08/autoconf.sh).
    Autoconf uses M4 and a project description (`configure.ac`) to generate
    a portable `configure` shell script. Follow a native compiler feature
    probe and the resulting configuration outputs.
16. [§8.48 Automake][automake-final] and
    [`automake.sh`](../profiles/lfs-13.1-systemd/chapter08/automake.sh).
    Automake turns a Makefile description (`Makefile.am`) into templates
    consumed by `configure`. Follow the complete path through `aclocal`,
    Autoconf, Automake, configure, Make and the final compiled program.
    Both its suite and Perl's can use the selected build job count for
    parallel testing.

**Follow Wisteria** through
[`verify-phase4.sh`](../profiles/lfs-13.1-systemd/chapter08/verify-phase4.sh)
and [`build-system.sh`](../bootstrap/build-system.sh). The newest verifier
adds native interface probes and delegates the earlier 30 package checks
to their existing verifiers. The rolling checkpoints still protect every
package transaction. Read how different upstream harnesses record summaries
and preserve their individual outcomes, with additional reports saved
before any restoration. The Phase 4 boundary now has all 46 packages
committed and a successful verification-only rerun.

Read the [observed Phase 4 results](build-system.md#observed-phase-4-validation)
and trace the recovery examples. Sed's installer returned success even
though a race left its manual page missing. The fresh verifier caught it.
Bash's test shell inherited a workspace lock on descriptor 10, which
shifted its dynamically allocated descriptors. Follow how the recipe
isolates just the test child while the supervising processes keep the lock.
In the Gperf exercise, the executable was present before the interruption.
After restoration it was absent, all 39 previous records matched, and
all 51 saved test files survived. The next run rebuilt Gperf from source.

For Inetutils, compare the private loopback address probes with the
suite's automatic address-family detection. Glibc excludes loopback
addresses from the `AI_ADDRCONFIG` check, so the recipe first proves
that both local addresses work and then enables the corresponding test
groups. Finally, compare Automake's top-level summary with the nested
example suites in its detailed log. The 1,347 registered scripts produced
2,960 outcomes, including 39 expected failures and 160 skips. Ncurses'
extra post-install checks covered ten headers, four setup cases and 396
terminal capability combinations. Its interactive demonstrations remain
available for a separate terminal session.

**Learning checkpoint:** What difference is there between replacing the
contents of a mapped library and unlinking it before copying a new one?
Why do shell tests need a pseudoterminal? What kernel state is isolated
by a mount, PID, UTS or network namespace? How do parser and hash-code
generators assist later source builds? Why does Perl have core, site and
vendor module directories? What do Autoconf and Automake each generate,
and where does the system compiler enter the resulting build process?

### 4E. Build the final Python environment and Meson (Phase 5)

Read the [Phase 5 build guide](build-system.md#phase-5-package-instructions-and-verification)
and the pinned book pages alongside each recipe. The native libraries
come first because Python discovers several of them during configuration.

**Native libraries and the interpreter**

1. [§8.49 OpenSSL][openssl-final] and [`openssl.sh`](../profiles/lfs-13.1-systemd/chapter08/openssl.sh).
   OpenSSL installs the shared libraries that Python's `ssl` and `hashlib`
   modules will load. Trace how the configuration chooses `/etc/ssl`, the
   system library directory and dynamic Zlib support. Compare the test
   harness worker count with Make's job count.
2. [§8.50 Libelf from Elfutils][libelf-final] and [`libelf.sh`](../profiles/lfs-13.1-systemd/chapter08/libelf.sh).
   Use the ELF tools built in Phase 3 to recall what an object file
   contains. Libelf exposes those structures to C programs. Follow the
   distinction between building the wider Elfutils test suite and
   installing just Libelf.
3. [§8.51 Libffi][libffi-final] and [`libffi.sh`](../profiles/lfs-13.1-systemd/chapter08/libffi.sh).
   Libffi describes a function's arguments and return type at runtime. Its
   calling convention support lets Python's `ctypes` call C libraries.
   Review why the book uses native CPU tuning for this build.
4. [§8.52 SQLite][sqlite-final] and [`sqlite.sh`](../profiles/lfs-13.1-systemd/chapter08/sqlite.sh).
   SQLite provides a database engine inside the process that uses it. Study
   how the recipe checks the separate documentation ZIP, enables full-text
   search and configures the shared library. The native probe exercises its
   SQL features.
5. [§8.53 mpdecimal][mpdecimal-final] and [`mpdecimal.sh`](../profiles/lfs-13.1-systemd/chapter08/mpdecimal.sh).
   Compare exact decimal arithmetic with binary floating point. Follow the
   local tests for both the C and C++ libraries and see where Python's
   decimal module uses the installed library.
6. [§8.54 Python][python-final] and [`python.sh`](../profiles/lfs-13.1-systemd/chapter08/python.sh).
   Compare this build with the temporary interpreter from Chapter 7. Read
   the verified OpenSSL patch step, the system Expat option, profile-guided
   optimization and the per-test timeout. Trace how the final build
   supplies pip and installs the optional HTML manual.

**Building Python packages offline**

7. [§8.55 Flit-Core][flit-core-final] and [`flit-core.sh`](../profiles/lfs-13.1-systemd/chapter08/flit-core.sh).
   Flit-Core is the first build backend. Its `pyproject.toml` points to its
   own source tree, which lets it produce a wheel before the rest of the
   packaging tools exist.
8. [§8.56 Packaging][packaging-final] and [`packaging.sh`](../profiles/lfs-13.1-systemd/chapter08/packaging.sh).
   Packaging interprets version strings, requirements and wheel
   compatibility tags. Trace a requirement check in the native verifier and
   compare it with the build requirements of the next package.
9. [§8.57 Wheel][wheel-final] and [`wheel.sh`](../profiles/lfs-13.1-systemd/chapter08/wheel.sh).
   Wheel provides tools to inspect and unpack the archive format used by
   pip. Review the generated archive's `.dist-info` metadata and the
   `RECORD` file that inventories its contents.
10. [§8.58 Setuptools][setuptools-final] and [`setuptools.sh`](../profiles/lfs-13.1-systemd/chapter08/setuptools.sh).
   Setuptools provides its own build backend. The pinned source also
   supplies a `distutils` compatibility shim. Its archive omits the
   historical `pkg_resources` module listed in the book.
11. [§8.59 Meson][meson-final] and [`meson.sh`](../profiles/lfs-13.1-systemd/chapter08/meson.sh).
   Meson reads a project's `meson.build` and generates a Ninja build.
   Follow the native probe from configuration through compiling and testing
   a tiny program. The upstream suite requires additional packages outside
   the base system.

Read [`python-wheel.sh`](../profiles/lfs-13.1-systemd/chapter08/python-wheel.sh)
alongside the last five recipes. The helper uses local sources and the
installed build backends, saves the wheel and pip transcripts, and installs
from the local directory. Each corresponding receipt includes the helper's
fingerprint. Then follow [`verify-phase5.sh`](../profiles/lfs-13.1-systemd/chapter08/verify-phase5.sh)
to see how an import, a linked library or a compiled program can check
the installation independently of the build tree.

Read the [observed Phase 5 results](build-system.md#observed-phase-5-validation)
alongside the [acceptance checks](build-system.md#phase-5-acceptance-checks).
Start with the interrupted mpdecimal install. Compare the library hashes
before installation, after installation and after rollback. The last
comparison shows how to verify that the old files came back even when
the same paths existed throughout.

Next, trace Python's two network failures from the JUnit report to the
test classifier. The FTP traceback names the resolver error directly.
The HTTP test tries to read a status code from the resulting exception.
Look for the skipped test on the same host that connects the two.
Finish with the saved Meson wheel and its installed `RECORD`. The empty
initializer illustrates why a file's hash can tell you more than its size.

**Learning checkpoint:** Why does Python need its native dependencies
before configuration? What does the initial profiling run contribute to
the final interpreter? How can a backend build its own wheel? Which
options keep pip offline? How do Meson and Ninja divide the work of
preparing and running a native build?

### 4F. Build system utilities, GRUB and Vim (Phase 6)

The final build tools from Phase 5 now build the programs used to
administer the target. Start with the [Phase 6 build guide](build-system.md#phase-6-package-instructions-and-verification).
All 15 packages passed native verification. Read the book and scripts
together in this order.

1. [§8.60 Kmod](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/kmod.html) and [`kmod.sh`](../profiles/lfs-13.1-systemd/chapter08/kmod.sh).
    Trace how Meson and Ninja build the module tools and Libkmod.
2. [§8.61 Coreutils](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/coreutils.html) and [`coreutils.sh`](../profiles/lfs-13.1-systemd/chapter08/coreutils.sh).
    Follow the multibyte patch through Autoreconf, the two test accounts and the move of chroot into `/usr/sbin`.
3. [§8.62 Diffutils](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/diffutils.html) and [`diffutils.sh`](../profiles/lfs-13.1-systemd/chapter08/diffutils.sh).
    Read a unified diff and find the exit code that signals a difference.
4. [§8.63 Findutils](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/findutils.html) and [`findutils.sh`](../profiles/lfs-13.1-systemd/chapter08/findutils.sh).
    Compare a live search with a locate database. Why does xargs need a NUL delimiter for arbitrary names?
5. [§8.64 Groff](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/groff.html) and [`groff.sh`](../profiles/lfs-13.1-systemd/chapter08/groff.sh).
    Follow the serial build and trace how a paragraph becomes terminal output.
6. [§8.65 GRUB](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/grub.html) and [`grub.sh`](../profiles/lfs-13.1-systemd/chapter08/grub.sh).
    Compare the two firmware targets. Find the boundary between installing modules and deploying a bootloader.
7. [§8.66 Gzip](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gzip.html) and [`gzip.sh`](../profiles/lfs-13.1-systemd/chapter08/gzip.sh).
    Follow the compression and integrity probes.
8. [§8.67 IPRoute2](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/iproute2.html) and [`iproute2.sh`](../profiles/lfs-13.1-systemd/chapter08/iproute2.sh).
    Trace the runtime namespace path and the read-only netlink request.
9. [§8.68 Kbd](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/kbd.html) and [`kbd.sh`](../profiles/lfs-13.1-systemd/chapter08/kbd.sh).
    Read the Backspace patch and see how the verifier inspects a compressed keymap.
10. [§8.69 Libpipeline](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libpipeline.html) and [`libpipeline.sh`](../profiles/lfs-13.1-systemd/chapter08/libpipeline.sh).
    Follow the C probe from two commands to one output file.
11. [§8.70 Make](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/make.html) and [`make.sh`](../profiles/lfs-13.1-systemd/chapter08/make.sh).
    Compare the temporary Make used to build the package with the final binary tested in the source tree.
12. [§8.71 Patch](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/patch.html) and [`patch.sh`](../profiles/lfs-13.1-systemd/chapter08/patch.sh).
    Use the Diffutils output format to understand what Patch applies.
13. [§8.72 Tar](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/tar.html) and [`tar.sh`](../profiles/lfs-13.1-systemd/chapter08/tar.sh).
    Follow the ACL fix and compare the metadata before and after extraction.
14. [§8.73 Texinfo](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/texinfo.html) and [`texinfo.sh`](../profiles/lfs-13.1-systemd/chapter08/texinfo.sh).
    Trace a Texinfo source file through makeinfo and the Info reader.
15. [§8.74 Vim](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/vim.html) and [`vim.sh`](../profiles/lfs-13.1-systemd/chapter08/vim.sh).
    Read the system vimrc and see why the suite needs both a terminal type and a UTF-8 locale.

**Follow Wisteria** from the [chroot launcher](../bootstrap/run-in-chroot.sh)
to the [Coreutils recipe](../profiles/lfs-13.1-systemd/chapter08/coreutils.sh).
Find the private device directory and the two test transcripts. The root
suite needs privileges for some checks. The tester suite relies on the
ordinary user's permissions and a temporary supplementary group. Compare
the device-related skips with the release log when you run the suite.

Read [the shared test helper](../profiles/lfs-13.1-systemd/chapter08/phase6-tests.sh)
alongside the individual Findutils and Tar classifiers. Compare how they
use the suite's exit code, individual outcomes and aggregate counts.
Then read [the native verifier](../profiles/lfs-13.1-systemd/chapter08/verify-phase6.sh)
to see how a new chroot checks a package after the build tree is gone.

Read the [observed Phase 6 results](build-system.md#observed-phase-6-validation)
alongside the [acceptance checks](build-system.md#phase-6-acceptance-checks).
Compare Gzip's binary hash before installation, after the interruption
and after recovery. The two hard-linked command names and the removed
manual pages provide independent evidence that the old tree came back.

For Vim, compare the two test summaries. The first run recorded 24
failures. Follow the three isolated replays and the Expect wrapper in
the recipe. The private pseudo-terminal let Vim wait for input, and
the Bash shell let its subprocess tests run. The full retry executed
7,886 tests with zero failures. The final rerun verified all 72 packages.

**Learning checkpoint:** Why can a root test require fewer devices than
the host provides? How can a test report a known failure while an
installation probe passes? What files would you compare after an
interrupted install to demonstrate that rollback worked?

### 4G. Install the service and filesystem tools (Phase 7)

Start with the [Phase 7 build guide](build-system.md#phase-7-package-instructions-and-verification).
The last eight recipes complete the package list. Follow the book and
the scripts in order.

1. [§8.75 MarkupSafe](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/markupsafe.html) and [`markupsafe.sh`](../profiles/lfs-13.1-systemd/chapter08/markupsafe.sh).
   Follow the native wheel from Setuptools to the escaping function. How can a wheel build succeed when the extension is missing?
2. [§8.76 Jinja2](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/jinja2.html) and [`jinja2.sh`](../profiles/lfs-13.1-systemd/chapter08/jinja2.sh).
   Read the installed-backend setting and render a template. Identify the boundary between ordinary text and already escaped HTML.
3. [§8.77 Systemd](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/systemd.html) and [`systemd.sh`](../profiles/lfs-13.1-systemd/chapter08/systemd.sh).
   Trace the Jinja2 build dependency, udev rules, test namespaces and offline presets. Find the commands that initialize the target identity and install the separate manual archive.
4. [§8.78 D-Bus](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/dbus.html) and [`dbus.sh`](../profiles/lfs-13.1-systemd/chapter08/dbus.sh).
   Follow the six base tests and the machine-ID link. The message probe constructs a method call locally, before any service is running.
5. [§8.79 Man-DB](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/man-db.html) and [`man-db.sh`](../profiles/lfs-13.1-systemd/chapter08/man-db.sh).
   Compare the program and manual suites. Follow the systemctl manual from its archive to formatted output.
6. [§8.80 Procps-ng](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/procps-ng.html) and [`procps-ng.sh`](../profiles/lfs-13.1-systemd/chapter08/procps-ng.sh).
   Trace the use of the systemd libraries, the tester account and the separate process suites. Find the one accounting case that can interrupt Make.
7. [§8.81 Util-linux](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/util-linux.html) and [`util-linux.sh`](../profiles/lfs-13.1-systemd/chapter08/util-linux.sh).
   Read the warning on the root suite. Find where the recipe verifies tester's UID, creates a temporary fstab and removes it. Check which tools come from Shadow.
8. [§8.82 E2fsprogs](https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/e2fsprogs.html) and [`e2fsprogs.sh`](../profiles/lfs-13.1-systemd/chapter08/e2fsprogs.sh).
   Compare the named tests with the marker files. Trace the disposable image through creation, a read-only check, identification by blkid and a library call.

**Follow Wisteria** through the [chroot launcher](../bootstrap/run-in-chroot.sh)
and the [systemd recipe](../profiles/lfs-13.1-systemd/chapter08/systemd.sh).
A private mount namespace confines temporary mounts. The private network
and UTS namespaces confine interface, route and hostname changes. Compare
the available character devices with the loop-device tests in E2fsprogs.
The test logs show which cases need hardware outside the chroot.

Read the [Phase 7 verifier](../profiles/lfs-13.1-systemd/chapter08/verify-phase7.sh)
alongside the [observed results](build-system.md#observed-phase-7-validation).
Start with Systemd's two namespace setup errors. Compare the mount
table before and after the nested sysfs mount. Find the 1,862 test
verdicts and the seven differences from the release reference.

Follow the D-Bus interruption from the new identity link to the restored
75-package receipt. The link disappeared on rollback and the underlying
machine ID stayed the same. Then compare the failing and successful
Procps-ng and Util-linux attempts. Observe how a visible session ID,
a private root mount and a working terminal multiplexer affect the tests.

Finally, compare E2fsprogs' 407 cases with the 392 success markers.
One skipped case writes a marker, and one passing case logs both a
setup result and a final result. The final rerun verified all 80
packages without rebuilding.

**Learning checkpoint:** Why does Systemd need Jinja2 during compilation?
What does a preset change on disk? Why do D-Bus and Systemd share one
machine ID? How can you verify an ext4 image without mounting it?

### 4H. Review debugging symbols and clean up (Phase 8)

Finish the chapter by reviewing
[§8.83 About Debugging Symbols][debug], [§8.84 Stripping][stripping] and
[§8.85 Cleaning Up][cleanup]. Wisteria skipped the optional system-wide
stripping pass. Compare that decision with Vim's own installation log,
which shows its installer stripping `vim` and `xxd`. Final cleanup
removed temporary tools, test files and the `tester` account.

Read the [final cleanup guide](build-system.md#phase-8-final-cleanup-and-debugging-symbols)
before following [`finish-system.ps1`](../bootstrap/finish-system.ps1)
into [`build-system.sh`](../bootstrap/build-system.sh). Find the
`finalize_system` function and trace the receipt from `building`
through `cleaning` to `ready`. The cleanup record follows the 80
package records.

Read [`section4-symbols.sh`](../bootstrap/section4-symbols.sh) and
compare its two checks. Section names tell you what debugging data a
sample contains. The inventory digest tells you whether the files
changed. Follow the temporary target name `x86_64-lfs-linux-gnu`
through the [cleanup recipe](../profiles/lfs-13.1-systemd/chapter08/cleanup.sh).
Compare it with the final compiler's `x86_64-pc-linux-gnu` name.

Finish with the [post-cleanup checks](../profiles/lfs-13.1-systemd/chapter08/verify-cleanup.sh).
Find how the [package verifier](../profiles/lfs-13.1-systemd/chapter08/verify-phase7.sh)
selects the account checks after `tester` is removed. The pre-cleanup
inventory found 66 entries under `/tmp`, 77 Libtool archives and 11
temporary compiler paths. In the [observed Phase 8 results](build-system.md#observed-phase-8-validation),
trace the interruption after deletion and compare the restored files
with those original counts. Then compare the inventory digest before
and after successful cleanup. All 2,489 ELF files and 35 archives
matched. Both launchers verified the finished target and preserved
the ready receipt.

**Learning checkpoint:** Why would you compare binary hashes as well as
debugging section names? Which paths should disappear after cleanup?
How can the runner restore the old account and files if it stops after
deletion but before the ready receipt is written?

**Learning checkpoint:** Why are libraries and toolchain packages built
again in Chapter 8? Why is Glibc's test suite run before installing the
new library, and why does Wisteria start a fresh chroot for its
post-installation checks? How can a locale or timezone affect a test
result? How would you distinguish an expected documented test failure
from a problem in the build? What evidence would make you confident that
the final compiler, linker, libraries and other packages work together?

## Section 5 — Configuring and verifying the system (Chapters 9–11)

**Status:** Locale and shell configuration verified on `build-001`.
The final Chapter 9 checks passed on `build-001`. The target and receipts
matched their pre-run fingerprints.
Chapter 10 is deferred until boot testing. Chapter 11.1 passed on
`build-001` with codename `wisteria`. The recovery drill and healthy
rerun verified all three release files.

These chapters turn the installed packages into a configured Linux system.
Read them with the first milestone's WSL2 chroot goal in mind.

### First pass through Chapter 9

Start with the [configuration walkthrough](configure-system.md), then
follow the three recipes in book order.

1. Read [§9.7][locale] alongside [locale.sh](../profiles/lfs-13.1-systemd/chapter09/locale.sh).
   Chapter 8 installed the locale data. Here we choose which data to use.
   Trace how `/etc/profile` clears inherited overrides, reads `LANG` from
   `/etc/locale.conf` and exports it to programs started by the shell.
   Follow the `TERM=linux` branch to see why the console gets `C.UTF-8`.
2. Read [§9.8][inputrc] alongside [inputrc.sh](../profiles/lfs-13.1-systemd/chapter09/inputrc.sh).
   Pick an escape sequence such as `\e[3~` and follow it to the
   `delete-char` action. Readline interprets the bytes sent by the terminal.
3. Read [§9.9][shells] alongside [etcshells.sh](../profiles/lfs-13.1-systemd/chapter09/etcshells.sh).
   Compare the two allowed login paths with the merged `/usr` links from
   Chapter 7. Both paths resolve to the installed Bash executable.

Read [verify-shell.sh](../profiles/lfs-13.1-systemd/chapter09/verify-shell.sh)
to see how a fresh login tests the locale and an interactive Bash tests
Readline. Then trace [section5-shell.sh](../bootstrap/section5-shell.sh)
from the active checkpoint through the final receipt.

**Learning checkpoint**

Why would an inherited `LC_ALL=C` override `LANG=en_US.UTF-8`?
Why does the verifier use an empty home directory and start a separate
interactive shell to inspect the key bindings?

### Closing Chapter 9

Read the [Chapter 9 introduction][chapter9], then follow the pinned
sections in the [boot decisions](configure-system.md#decisions-deferred-until-boot).
Compare the offline chroot with the booted system described in the book.
Chapter 7 put the build host's name in `/etc/hosts`. Chapter 8 installed
UTC timezone data and systemd service presets. The final checks verify
those choices alongside the Chapter 9 shell settings.

Trace [verify-chapter9.ps1](../bootstrap/verify-chapter9.ps1) through
the [system runner](../bootstrap/build-system.sh) and
[chroot launcher](../bootstrap/run-in-chroot.sh). Follow the temporary
overlay into [verify-chapter9.sh](../profiles/lfs-13.1-systemd/chapter09/verify-chapter9.sh).
Its memory-backed writable layer lets the shell verifier use a temporary
home while the underlying target stays intact.

**Learning checkpoint**

Why can `localhost` resolve without a DNS server? What can an offline
service preset tell you about a future boot? Where do the verifier's
temporary files go when the private mount namespace ends?

### Continuing through Chapters 10–11

1. [Chapter 10 — Making the LFS System Bootable][chapter10]. Read
   [fstab][fstab], [building the kernel][kernel], and [GRUB setup][grub]
   to understand what a separately bootable system requires. The initial
   milestone defers the separate boot filesystem
   table, kernel image, bootloader deployment and reboot until boot
   testing becomes part of the project.
2. Read [§11.1 The End][end] and the [release metadata walkthrough](release-metadata.md).
   Compare the single `NAME` line written by [systemd.sh](../profiles/lfs-13.1-systemd/chapter08/systemd.sh)
   with the complete identity in [release.sh](../profiles/lfs-13.1-systemd/chapter11/release.sh).
   Find the two codename fields and see how all three files record `13.1-systemd`.
3. Follow [set-release.ps1](../bootstrap/set-release.ps1) into
   [build-system.sh](../bootstrap/build-system.sh) and
   [section5-release.sh](../bootstrap/section5-release.sh). Trace the
   Chapter 9 checks, the checkpoint and the separate release receipt.
   Then follow the verification path for an already completed build.

**Learning checkpoint:** Which fields identify the upstream release?
Which two carry the codename you chose? What would a retry restore if
the process stopped after replacing `/etc/os-release`?

The remaining Chapter 11 sections cover rebooting and further work with
a completed LFS system.

## First milestone acceptance

The first milestone passed on `build-004` and `build-005`. Read the
[observed results](acceptance.md#observed-results) alongside the report.
The [acceptance guide](acceptance.md) gives the PowerShell commands
and report location.

1. Revisit [LFS build stages][stages] and [entering chroot][chroot].
   Follow [verify-milestone.ps1](../bootstrap/verify-milestone.ps1)
   through the existing launchers. Find where the driver pins the
   inputs and where each fresh target gets its own build records. Use
   the [host setup guide](build-host.md) to interpret the host inventory.
2. Trace [verify-milestone.sh](../bootstrap/verify-milestone.sh)
   through the [chroot launcher](../bootstrap/run-in-chroot.sh) to the
   [acceptance probe](../profiles/lfs-13.1-systemd/acceptance/probe.sh).
   Follow the program from C source to its ELF interpreter, shared
   library dependencies and runtime output. The overlay holds temporary
   files in memory.
3. Read [acceptance-evidence.py](../bootstrap/acceptance-evidence.py)
   alongside the report. Compare the ordered recipe records and test
   outcomes, then trace the 6,540 Python bytecode differences to
   timestamps in the file headers.

**Learning checkpoint:** What does running the linked executable prove
that compiling it alone would leave open? Why can two working builds
have different machine IDs? Which checks would you add to establish
byte-for-byte reproducibility?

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
[man-pages-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/man-pages.html
[iana-etc-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/iana-etc.html
[glibc-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/glibc.html
[zlib-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/zlib.html
[bzip2-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/bzip2.html
[xz-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/xz.html
[lz4-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/lz4.html
[zstd-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/zstd.html
[file-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/file.html
[readline-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/readline.html
[pcre2-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/pcre2.html
[m4-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/m4.html
[bc-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/bc.html
[flex-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/flex.html
[tcl-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/tcl.html
[expect-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/expect.html
[dejagnu-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/dejagnu.html
[ninja-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/ninja.html
[pkgconf-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/pkgconf.html
[binutils-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/binutils.html
[gmp-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gmp.html
[mpfr-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/mpfr.html
[mpc-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/mpc.html
[attr-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/attr.html
[acl-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/acl.html
[libcap-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libcap.html
[libxcrypt-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libxcrypt.html
[shadow-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/shadow.html
[gawk-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gawk.html
[gcc-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gcc.html
[ncurses-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/ncurses.html
[sed-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/sed.html
[psmisc-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/psmisc.html
[gettext-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gettext.html
[bison-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/bison.html
[grep-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/grep.html
[bash-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/bash.html
[libtool-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libtool.html
[gdbm-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gdbm.html
[gperf-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gperf.html
[expat-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/expat.html
[inetutils-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/inetutils.html
[less-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/less.html
[perl-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/perl.html
[autoconf-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/autoconf.html
[automake-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/automake.html
[openssl-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/openssl.html
[libelf-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libelf.html
[libffi-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libffi.html
[sqlite-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/sqlite.html
[mpdecimal-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/mpdecimal.html
[python-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/Python.html
[flit-core-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/flit-core.html
[packaging-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/packaging.html
[wheel-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/wheel.html
[setuptools-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/setuptools.html
[meson-final]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/meson.html
[systemd]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/systemd.html
[dependencies]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/appendices/dependencies.html
[lfs-test-results]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/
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
