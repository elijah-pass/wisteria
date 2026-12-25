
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
- Maintain [the study guide](docs/study-guide.md) as a companion to the
  annotated scripts for asynchronous, self-paced learning. As each
  stage is implemented or changes, update the guide with its role in the
  end-to-end process, a reading order for the pinned LFS book and the
  relevant Wisteria documentation and code, important concepts and
  project adaptations, and learning checkpoints. Record observed
  validation results and clearly mark future stages as planned. Keep the
  guide current as part of the implementation so the user can study it
  independently at any time.
- Keep the [Milestone 1 study guide](docs/study-guide-milestone-1.md)
  frozen at the `milestone-1` tag. Add new material to the current guide
  at `docs/study-guide.md`.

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
