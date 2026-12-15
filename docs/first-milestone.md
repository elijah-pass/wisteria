# First milestone — a repeatable LFS build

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

## Proposed build approach

### 1. Prepare the host and inputs (chapters 1–4)

Provision the pinned Debian build host and run its unprivileged host
check. Use an empty directory on the WSL Linux filesystem as `$LFS`,
the target root for this run. This takes the place of the book's
partitioning and formatting steps. [LFS host requirements][host]

Fetch the sources and patches using Chapter 3's versioned download list
and check the files against its checksum list. Make them available under
`$LFS/sources` so builds can find them after entering the chroot. Review
the release's errata and advisories before fixing the input list. Record
each adopted change, its reason, and its exact inputs. Keep verified
downloads available for clean rebuilds. [LFS source downloads][sources] ·
[LFS errata][errata] · [LFS security advisories][advisories]

### 2. Build the cross-toolchain and temporary tools (chapters 5–6)

As the unprivileged `lfs` user, use the WSL host's toolchain to build a
cross-toolchain that looks in the target filesystem for LFS headers and
libraries. Install the Linux API headers, then build Glibc and temporary
tools such as Bash and Coreutils in the book's order. The second Binutils
and GCC passes give the target its own toolchain to use in the chroot.
Keep the book's sanity checks at the points where it calls for them.
[LFS toolchain notes][toolchain]

### 3. Enter the target and finish bootstrapping (chapter 7)

Validate the target path, set ownership, and prepare the kernel-backed
mounts under the target (`/dev`, `/proc`, `/sys`, and `/run`, including the
required nested mounts). Enter the target's Bash with a clean environment
and finish building the temporary tools there. Exit and unmount the
filesystems after use, including on failure. The book's optional backup
at the end of this chapter is a recovery point before the final builds
start overwriting temporary files. [LFS chroot setup][chroot] ·
[Saving the temporary system][backup]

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
[errata]: https://linuxfromscratch.org/lfs/errata/stable-systemd/
[advisories]: https://linuxfromscratch.org/advisories/
[toolchain]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/partintro/toolchaintechnotes.html
[chroot]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/kernfs.html
[backup]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/cleanup.html
[overview]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter01/how.html
[systemd]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/systemd.html
[release]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter11/theend.html
