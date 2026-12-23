# Prepare the chroot (Chapter 7, Phase 1)

Section 3 begins with LFS 13.1-systemd §§7.2–7.6. It takes the completed
Chapter 6 target, transfers its system files to root, creates the full
directory hierarchy and essential configuration, and verifies that the
new system can compile and run programs with its own compiler and libraries.
The eight remaining temporary packages and final backup belong to later
phases of Section 3. [LFS Chapter 7][chapter7]

## Run from Windows PowerShell

Use the same build name that completed Section 2. For example, from the
repository root:

```powershell
.\bootstrap\prepare-chroot.ps1 -BuildName build-001 -Jobs 4
```

The launcher uses the existing WisteriaBuild WSL2 registration and accepts
the same optional `-StateDirectory` as earlier launchers. Omit `-Jobs` to
use the guest's available logical CPUs. The launcher starts the Linux
runner as root, and the command returns after the target checks finish.

## Follow the implementation

- [`prepare-chroot.sh`](../bootstrap/prepare-chroot.sh) manages the Section 3
  receipt, the checkpoint, the release and source checks, and the transition
  into Chapter 7.
- [`changing-ownership.sh`](../profiles/lfs-13.1-systemd/chapter07/changing-ownership.sh)
  implements §7.2 from outside the chroot. It transfers the files owned by
  the host's `lfs` account in the system and tools directories to root.
- [`run-in-chroot.sh`](../bootstrap/run-in-chroot.sh) implements §§7.3–7.4.
  It makes the virtual kernel filesystems accessible in a private mount
  namespace and starts the target's Bash with the book's clean environment.
- [`creating-directories.sh`](../profiles/lfs-13.1-systemd/chapter07/creating-directories.sh)
  implements §7.5 inside the target, including the directory modes.
- [`creating-essential-files.sh`](../profiles/lfs-13.1-systemd/chapter07/creating-essential-files.sh)
  implements §7.6 inside the target, including local accounts, groups and
  initial login records.
- [`verify-chroot.sh`](../profiles/lfs-13.1-systemd/chapter07/verify-chroot.sh)
  verifies these changes and compiles and executes small C and C++ programs
  using the target's toolchain.

### Why enter a private namespace?

The chroot gives the target its own `/`. The mount namespace gives the
build session an independent view of its mounts. Our helper uses `unshare`
to create private mount and PID namespaces for each chroot invocation.
The mount namespace keeps the temporary mounts local to the invocation.
The PID namespace bounds the worker's process lifetime, including its
descendants, so an interrupted build can be cleaned up before recovery.
The target and Debian still share the WSL2 kernel and the target's on-disk
files are visible to the host. The Debian host supplies the mount commands.

For each invocation the helper follows §7.3, including the separate
`devpts` filesystem and `/dev/shm` handling. It unmounts its mounts after
the target command finishes. The kernel releases the namespaces when
their last processes exit. The workspace lock covers the whole operation,
including supervising processes and trusted build processes that inherit
its descriptor, so another invocation cannot restore the target while a
worker can still write to it. [Kernel mounts][kernfs] ·
[Linux mount namespaces][mount-namespaces]

The fresh target environment includes `/usr/bin:/usr/sbin`, `HOME=/root`,
and the selected `MAKEFLAGS` and `TESTSUITEFLAGS`. The former host-side
`$LFS`, `LFS_TGT`, and `/tools/bin` are no longer part of that environment.
`/.wisteria-step` temporarily holds verified recipe copies and probe files
and is removed before the successful completion receipt. [Entering chroot][chroot]

## Transaction and recovery

The whole ownership and filesystem initialization is one transaction, so
an interrupted setup can be retried from a complete Chapter 6 filesystem.
The runner verifies the Section 2 receipt, including every completed
recipe hash, and all 94 pinned source inputs. It uses the existing rolling
checkpoint implementation with a Section 3-specific archive name.

```text
/var/lib/wisteria/builds/build-001/
├── section1.state
├── section2.state
├── section3.state
├── section3-checkpoint.tar          present during an active setup
├── logs/
│   └── section3/
│       ├── section3.<attempt>.log
│       └── 07-02-06-prepare-chroot.<attempt>.log
└── rootfs/
```

The checkpoint is created while the target contains only ordinary on-disk
files and has no active mounts. The runner publishes the archive hash and
active step before changing ownership. A successful transaction records
`stage=chroot-ready`, its completed Phase 1 recipe fingerprint, and
`active-step=none`. The rolling archive is then discarded.

If the command fails or is interrupted, inspect the attempt log and run
the same PowerShell command again. The next invocation verifies the
checkpoint hash, restores into a fresh sibling directory, replaces rootfs
at its original path, checks the Section 2 target and retries the setup.
Attempt logs and earlier completion receipts survive the rollback.

Once Section 3 has begun, the earlier preparation, toolchain and `lfs`
launchers reject the build. Ownership and layout now follow Chapter 7,
while the Section 1 and Section 2 receipts record its earlier history.

## Acceptance checks

The following checks validate the Phase 1 implementation on WisteriaBuild.

1. Start the command on the completed `build-001` target. Expect the
   Chapter 7 setup and native verification to complete. The attempt log
   should contain the successfully executed C and C++ probes, the native
   compiler and loader checks, and the target account and mount checks.
2. Inspect the receipt and logs from Windows:

   ```powershell
   wsl -d WisteriaBuild -u root --exec cat /var/lib/wisteria/builds/build-001/section3.state
   wsl -d WisteriaBuild -u root --exec ls -lt /var/lib/wisteria/builds/build-001/logs/section3
   $target = '/var/lib/wisteria/builds/build-001/rootfs'
   wsl -d WisteriaBuild -u root --exec findmnt -rn -o TARGET |
       Where-Object { $_ -eq $target -or $_.StartsWith("$target/") }
   ```

   Expect `stage=chroot-ready`, no active step or checkpoint hash, and
   no virtual filesystems mounted beneath rootfs in the Debian namespace.
   The target should contain no remaining `/.wisteria-step` directory.
3. Rerun the same preparation command to confirm the native sanity checks
   repeat and it reports the existing completed Phase 1 receipt without
   repeating ownership changes or setup recipes.
4. On a separate build with Chapters 5–6 completed, interrupt the setup
   after the checkpoint is published. Verify the active receipt, rerun
   and confirm that the original target is restored before setup repeats.
   Exercise a partially mounted session and check mount and process cleanup.

### Observed Phase 1 validation

`build-001` completed Phase 1 with four make jobs. The following runtime
checks passed.

- The first attempt deliberately returned status 97 from the essential
  files recipe after creating the directory hierarchy, accounts and login
  records. Ownership had changed to root, and the `tester` home directory
  had been installed. The receipt remained `stage=preparing` with the
  active step `07-02-06-prepare-chroot`. The 4,627,875,840-byte, mode 0600
  checkpoint matched its recorded SHA-256. Its archived `/usr` still
  belonged to the host's `lfs` UID. All six mounts were released, and the
  workspace lock was available again. The original recipe was restored
  byte-for-byte after the controlled failure.
- The next invocation restored the checkpoint, verified the original
  Chapter 6 target and all 94 source files, and recreated the filesystem
  and accounts. It then revealed a verification error because the expected
  group list omitted `uuidd`, which the recipe had installed as specified
  by the book. After correcting the verification list, the next rerun
  restored the checkpoint again and completed the entire transaction.
- Inside the clean chroot, the verifier confirmed the mount types, root
  identity, environment, directory permissions, symlinks, accounts,
  and login records. Native GCC and G++ both reported version 16.2.0.
  Each compiler selected its native helper, compiled and linked a small
  program with the expected x86-64 ELF interpreter and target runtime
  dependencies, and executed it successfully inside the target.
- A healthy rerun repeated the native verification without replaying the
  ownership or filesystem recipes. A simultaneous host-side inspection
  observed the worker's distinct mount and PID namespaces. All six
  mounts (`/dev`, `/dev/pts`, `/proc`, `/sys`, `/run`, and `/dev/shm`)
  were visible inside the worker namespace and absent from the host's
  namespace while the chroot was active.
- A separate, temporary chroot probe launched a sleeping child process.
  Sending SIGTERM to its namespace worker returned status 143. The
  worker's process tree terminated, all six mounts were released, and the
  temporary probe was removed. A second test using a temporary copy of
  the namespace helper deliberately failed the `/proc` mount after `/dev`
  and `/dev/pts` had been mounted. Mount failure propagated status 32;
  both established mounts were released before any target script ran.
  The earlier Section 1 and Section 2 launchers and the direct `lfs`
  environment all rejected the advanced target as intended.
- The final `section3.state` recorded `stage=chroot-ready`, its matching
  Phase 1 recipe fingerprint, and no active step or checkpoint. The
  Section 2 receipt and all 22 earlier recipe fingerprints remained
  valid. The source input set passed verification. The final target had
  no staging directory, rolling checkpoint, restore remnants, or mounts.

The recovery test used `build-001` itself and retained all attempt logs.
Tests that interrupt checkpoint archive creation or restoration remain to
be exercised in a separate build.
Inspect the following logs in the build's `logs/section3` directory.

| Log | Observed result |
| --- | --- |
| `07-02-06-prepare-chroot.0iO2tQ3R.log` | Intentional recipe failure, clean mount teardown |
| `section3.VPmLdWBG.log` | First checkpoint restoration, then verifier failure |
| `section3.D7JDMXXh.log` | Second checkpoint restoration and successful setup |
| `07-02-06-prepare-chroot.QFWnvSIV.log` | Successful chroot setup and native C/C++ probes |
| `section3.g0XSZ9MN.log` | Healthy rerun and repeat of native verification |

Continue with the [Phase 2 build guide](build-chroot-tools.md) to install
Gettext, Bison, Perl, Zlib, mpdecimal, Python, Texinfo and Util-linux from
the pinned release. Once Phase 2 starts, its launcher owns the Section 3
receipt and the package recovery workflow. When all eight packages are
complete, Chapter 7 cleanup and a retained backup will establish the
starting point for Chapter 8.

[chapter7]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/introduction.html
[kernfs]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/kernfs.html
[chroot]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/chroot.html
[mount-namespaces]: https://man7.org/linux/man-pages/man7/mount_namespaces.7.html
