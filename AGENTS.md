
# Agent Instructions

## Project Context

Wisteria Linux is an experimental Linux distribution engineering
project. Its initial objective is to model and automate a pinned
release of Linux From Scratch.

The project is currently in its architectural design phase.

## Collaboration

- Discuss significant architectural and technological decisions
  before implementing them.
- Do not assume proposed designs are finalized.
- Do not begin implementation during design discussions unless
  explicitly requested.
- Present trade-offs and alternatives when making recommendations.
- Document accepted architectural decisions.
- The user prefers to run project scripts themselves, including setup,
  provisioning, builds, and tests. Provide the commands by default and
  run them only when the user explicitly asks you to execute them.
- The user prefers instructional inline comments, especially in project
  scripts. Explain what each logical block does, why it is needed, and
  how unfamiliar syntax or important command options work. Write the
  comments so the user can follow the code at their own pace.

## Engineering Principles

- Prefer simplicity over premature abstraction.
- Prefer explicit behavior over implicit conventions.
- Favor deterministic, repeatable build processes.
- Keep distribution policy separate from general-purpose build logic
  where practical.
- Avoid unnecessary dependencies.
- Do not introduce functionality without a demonstrated requirement.

## Technology

- Prefer C# and .NET for application logic and orchestration.
- Use native Linux tooling and shell scripting where appropriate.
- Target WSL2 as the initial development and testing environment.
- Do not introduce VM or physical hardware requirements without
  discussing them first.

## Linux From Scratch

- Select and pin a specific LFS release before implementing the
  bootstrap process.
- Treat the selected release as the authoritative reference for
  initial build requirements.
- Analyze the complete build sequence before implementing it.
- Document intentional deviations from LFS.
- Do not silently substitute package versions or build procedures.

## Testing and Safety

- Isolate build artifacts from the host operating system.
- Do not modify the host system outside designated build directories
  without explicit authorization.
- Validate filesystem paths before privileged or destructive operations.
- Make build failures observable through useful logs.
- Test incrementally throughout development.

## Repository Organization

Maintain a modular monorepo unless a different arrangement is agreed upon.

Repository structure, project boundaries, package formats, and build
interfaces are subject to architectural discussion.
