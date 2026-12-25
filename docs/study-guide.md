# Wisteria Linux study guide

## Where to start

The [Milestone 1 study guide](study-guide-milestone-1.md) is the frozen
walkthrough of the LFS 13.1-systemd build, from host setup through the
two clean acceptance runs. For the exact scripts and documentation that
went with it, read the [guide at the milestone-1 tag](https://github.com/elijah-pass/wisteria/blob/milestone-1/docs/study-guide.md).

This guide picks up with a working Linux userspace in a WSL2 chroot.
Read one section at a time. Follow the linked scripts and their comments,
then use the questions to check your understanding.

## Starting point after Milestone 1

**Status** — The baseline passed on `build-004` and `build-005`.
The next milestone is open for discussion.

1. Read the [acceptance results](acceptance.md#observed-results).
   Both builds compiled and ran the same dynamically linked C program.
   Look at the filesystem comparison to see which files differed.
2. Open the [native package plan](../profiles/lfs-13.1-systemd/section4-steps.txt).
   Pick a package and follow its row from the source archive to the recipe.
   Then find the checks for chapter numbering and recipe paths in the
   [system runner](../bootstrap/build-system.sh).
3. Read the [decisions deferred until boot](configure-system.md#decisions-deferred-until-boot).
   Identify which responsibilities WSL2 handles when we enter the chroot.

## Questions for the next phase

- **Build process** — Which rules come from the LFS book, and which
  would still apply if Wisteria added a package of its own?
- **Package management** — How could we tell which files belong to a
  package after installation? What would we need to know before removing it?
- **Booting** — What would a successful independent boot demonstrate
  beyond the chroot's C program check?

**Learning checkpoint** — Find one example of a check that protects
the build host and one that enforces LFS package order. Which would
you keep if Wisteria changed its package list?
