# Wisteria Linux study guide

## Where to start

For a self-contained hour of reading, start with
[How Wisteria learned to build itself](milestone-1-reader.md).
It follows the first build from the empty target through the two
acceptance runs, then picks up the question of package ownership.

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

## Package management

**Decision** — Build each package from source once per compatible target
and install the resulting archive on each machine. The archive gives us
the same tested files on every compatible system. The build recipe records
how we produced them.

**Proposed experiment** — Use GNU M4 1.4.21 to study ownership, installation
and removal in disposable targets. The experiment is awaiting implementation.

1. Read [LFS §8.2 on package management](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/pkgmgt.html)
   and [§8.14 on M4](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/m4.html).
   Follow [the native recipe](../profiles/lfs-13.1-systemd/chapter08/m4.sh)
   through its test suite and final install. Consider how an empty staging
   directory would let us see the files before they reach a target.
2. Compare the staged paths with the existing M4 installation in
   `build-004`. The executable, man page, three Info files and 27
   translation catalogs are useful examples. The shared Info index
   `/usr/share/info/dir` contains an M4 entry alongside other packages.
   Record the entry separately from the files M4 owns.
3. Follow [the existing M4 checks](../profiles/lfs-13.1-systemd/chapter08/verify-phase2.sh#L300)
   and the [private chroot launcher](../bootstrap/run-in-chroot.sh).
   Plan to install the same archive in two fresh disposable views, verify
   the installed files and run the macro check. Compare the state before
   installation with the state after removal.

**Learning checkpoint** — If another package adds a manual after M4 is
installed, how can we remove M4's entry while preserving the new manual?
What should happen if someone edits a file that M4 owns?

## Questions for the next phase

- **Build process** — Which rules come from the LFS book, and which
  would still apply if Wisteria added a package of its own?
- **Booting** — What would a successful independent boot demonstrate
  beyond the chroot's C program check?

**Learning checkpoint** — Find one example of a check that protects
the build host and one that enforces LFS package order. Which would
you keep if Wisteria changed its package list?
