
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

Wisteria is currently in the research and architectural design phase.
