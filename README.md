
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

Wisteria is in early bootstrap development.
The [first milestone](docs/first-milestone.md) pins LFS 13.1-systemd and
outlines the proposed build for a WSL2 chroot.

The [study guide](docs/study-guide.md) follows that milestone from start
to finish, with self-paced reading paths through the LFS book and the
annotated Wisteria scripts. It is updated as the project progresses.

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
