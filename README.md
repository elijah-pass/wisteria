
# Wisteria Linux

Wisteria Linux is an engineering project whose initial purpose is to
model and automate Linux From Scratch (LFS), with the eventual goal
of becoming a highly opinionated, personal Linux distribution.

## Goals

- Programmatically construct a Linux system from source.
- Understand and model the Linux bootstrap and build process.
- Favor reproducibility, simplicity, and maintainability.
- Establish a foundation for future package management and
  distribution-specific tooling.

## Development Environment

Initial development and testing will take place using WSL2 on a
Windows development machine.

C# and .NET are the preferred implementation technologies.
Native Linux utilities and shell scripts may be used where appropriate.

Physical hardware and conventional virtual machines may be introduced
when boot testing or other requirements exceed the capabilities of WSL2.

## Repository Structure

Wisteria is organized as a modular monorepo.

    wisteria/
    ├── src/
    │   ├── Wisteria.Core/
    │   ├── Wisteria.Builder/
    │   └── Wisteria.Cli/
    ├── packages/
    ├── bootstrap/
    ├── profiles/
    ├── tests/
    ├── docs/
    ├── AGENTS.md
    ├── Wisteria.slnx
    └── README.md

This structure is preliminary and may evolve as the project develops.

## Project Status

Wisteria completed its [first milestone](docs/first-milestone.md) with
two clean builds of LFS 13.1-systemd in a WSL2 chroot.

For a relaxed hour of reading, start with
[How Wisteria learned to build itself](docs/milestone-1-reader.md).
The [Milestone 1 study guide](docs/study-guide-milestone-1.md) preserves
the full walkthrough from host setup to acceptance. The
[current study guide](docs/study-guide.md) picks up from that baseline.

The [build host guide](docs/build-host.md) documents how to provision the
pinned Debian WSL2 instance and verify setup on a rerun.

The [build preparation guide](docs/prepare-build.md) covers Chapters 1–4
of LFS, including creating a named build from Windows PowerShell,
downloading the pinned sources, and preparing the build environment.

The [toolchain build guide](docs/build-toolchain.md) covers Chapters 5–6,
including the 22 ordered package recipes, per-attempt logs, incremental
builds, and rolling checkpoint recovery.

The [chroot preparation guide](docs/prepare-chroot.md) covers the initial
Chapter 7 ownership transition, private namespaces, target filesystem
setup, and native toolchain verification.

The [chroot tools build guide](docs/build-chroot-tools.md) covers the
eight additional Chapter 7 package recipes, native smoke checks, and
package-level recovery inside the prepared chroot.

The [Chapter 7 finalization guide](docs/finish-bootstrap.md) covers cleanup,
verification of the native toolchain without `/tools`, and the permanent
compressed backup of the temporary system.

The [system build guide](docs/build-system.md) covers all eight
phases of Chapter 8, including the verified handoff from the Chapter 7
backup, annotated package recipes, native checks and preserved test
results. Section 4 Phases 1–3 are complete and verified in
`build-001`, including the Glibc test suite, checkpoint recovery and the
permanent backup reset on a disposable copy of the build. All 16 Phase 2
packages from Zlib through Pkgconf passed their native checks and
applicable tests, including the tools needed for testing the final
compiler and linker. All 11 Phase 3 packages have been installed and
verified, including final Binutils and GCC, their mathematical
dependencies, and system security and account tools. The completed
toolchain test suites and their reviewed failure dispositions are
recorded alongside the MPC checkpoint recovery and the one-time guarded
GCC continuation using its validated test evidence. Native verification
confirmed the final compiler's default PIE and SSP hardening and working
LTO. A healthy rerun verified all 30 committed Chapter 8 packages and
preserved their completion records. Phase 4 installed and verified the
next 16 packages from final Ncurses through Automake, including the shell,
text tools, Perl and the GNU build-system tools. Recovery from a deliberate
interruption after Gperf installation restored all 39 prior package records
and preserved the test reports. A healthy rerun verified all 46 committed
packages in `build-001` without rebuilding. Phase 5 installed 11 packages from
OpenSSL through Meson, including final Python and local wheel builds.
The mpdecimal rollback restored all 50 preceding packages. A healthy
rerun verified 57 of 80 packages without rebuilding. The
[Phase 5 results](docs/build-system.md#observed-phase-5-validation)
document two Python network test failures in the isolated chroot.
Phase 6 installed Kmod through Vim. The Gzip interruption restored
the first 63 packages, and Vim's retry passed with a private terminal.
The [Phase 6 results](docs/build-system.md#observed-phase-6-validation)
include a healthy rerun of all 72 installed packages. The
[Phase 7 results](docs/build-system.md#observed-phase-7-validation)
cover the final eight packages through E2fsprogs. D-Bus recovery
restored all 75 preceding packages and preserved the Systemd machine
ID. The healthy rerun verified all 80 packages. [Phase 8 results](docs/build-system.md#observed-phase-8-validation)
confirm that rollback restored the pre-cleanup tree and final cleanup
preserved the installed debugging symbols. Section 4 is ready for
Chapter 9.

Section 5 starts with [locale and shell configuration](docs/configure-system.md).
The §§9.7–9.9 checks and checkpoint recovery passed on `build-001`.
The [final Chapter 9 checks](docs/configure-system.md#verify-chapter-9)
passed on `build-001`. To repeat them from PowerShell at the repository root,
run `.\bootstrap\verify-chapter9.ps1 -BuildName build-001`.

The [§11.1 release metadata step](docs/release-metadata.md) passed on
`build-001` with codename `wisteria`, including checkpoint recovery and
a healthy rerun. To repeat the checks, run this from the repository root.

```powershell
.\bootstrap\set-release.ps1 -BuildName build-001 -Codename wisteria
```

The [first milestone acceptance checks](docs/acceptance.md#observed-results)
passed on two clean builds, `build-004` and `build-005`, at commit
`bf279e6`. Both targets ran the same dynamically linked C program.
The [acceptance guide](docs/acceptance.md) covers the report and the
filesystem differences between the builds.
