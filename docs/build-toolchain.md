# Build the cross-toolchain and temporary tools (Chapters 5–6)

Section 2 builds the five cross-toolchain operations in Chapter 5 and
the 17 temporary tools operations in Chapter 6, in the pinned LFS
13.1-systemd order. It starts from a named build whose Section 1 receipt
is ready and prepares a target userspace capable of entering the Chapter 7
chroot. [LFS toolchain technical notes][toolchain]

## Run from Windows PowerShell

Use an existing prepared target, or create a new one using the
[build preparation guide](prepare-build.md). From the repository root,
start Section 2 with the same build name.

```powershell
.\bootstrap\build-toolchain.ps1 -BuildName build-001
```

The launcher uses the same managed `WisteriaBuild` registration and
optional `-StateDirectory` as the previous Windows commands. Package
compilation and installation run as `lfs` with the clean Section 4.4
environment. The guest's available logical CPUs determine the default
number of parallel make jobs. For example, use `-Jobs 4` to select four.

To work incrementally, use `-Through` with an exact step ID from the
[ordered build plan](../profiles/lfs-13.1-systemd/section2-steps.txt).
The runner completes that step and pauses at a clean package boundary.

```powershell
.\bootstrap\build-toolchain.ps1 -BuildName build-001 -Through 05-02-binutils-pass1
.\bootstrap\build-toolchain.ps1 -BuildName build-001 -Through 05-03-gcc-pass1
.\bootstrap\build-toolchain.ps1 -BuildName build-001
```

The runner reports the current build step and its package log. It picks
up the next incomplete step on subsequent invocations. Each invocation
uses its selected job count for the recipes run during that invocation.

## Recipe layout and execution

- [`section2-steps.txt`](../profiles/lfs-13.1-systemd/section2-steps.txt)
  lists each chapter/section ID, archive filename, extracted directory
  name, and recipe path in book order.
- [`chapter05/`](../profiles/lfs-13.1-systemd/chapter05) contains the five
  annotated cross-toolchain recipes. GCC and Libstdc++ each get fresh
  extractions of their shared source archive.
- [`chapter06/`](../profiles/lfs-13.1-systemd/chapter06) contains the 17
  annotated temporary tools recipes. The final two are Binutils pass 2
  and GCC pass 2.
- [`build-toolchain.sh`](../bootstrap/build-toolchain.sh) validates the
  host, target, source profile, and completed recipe fingerprints. It
  holds the workspace lock across each checkpoint, recipe and receipt
  transaction.
- [`run-as-lfs.sh`](../bootstrap/run-as-lfs.sh) establishes the clean
  unprivileged environment. [`run-build-step.sh`](../bootstrap/run-build-step.sh)
  verifies the current archive, extracts a fresh source tree, sources
  the recipe, and removes the extracted tree after success.

The recipes follow the pinned book's commands, including package-specific
configuration and post-installation operations. In particular, the Glibc
recipe checks the cross-compiler and linker before progress can advance
beyond that step. Chapter 5–6 package test suites are deferred to the
appropriate native build stages. Cross-compiled executables are inspected
statically and first used in the Chapter 7 chroot.
[LFS compilation instructions][compilation] · [LFS testing guidance][tests] ·
[Glibc sanity checks][glibc]

## Progress and rolling checkpoints

During Section 2, the selected build can contain these additional files.

```text
/var/lib/wisteria/builds/build-001/
├── section1.state
├── section2.state
├── section2-checkpoint.tar         present while a recipe is active
├── logs/
│   └── section2/
│       ├── section2.<attempt>.log
│       └── 05-02-binutils-pass1.<attempt>.log
└── rootfs/                         current $LFS
```

The `section2.state` receipt records the pinned release, source manifests
and step plan fingerprints, the active step and checkpoint fingerprint
when applicable, and completed step IDs with recipe SHA-256 hashes. A
changed completed recipe requires a new build target. A pending recipe
can be corrected and tried again from the same checkpoint.

Before each recipe begins, [`section2-checkpoint.sh`](../bootstrap/section2-checkpoint.sh)
creates a private, uncompressed tar archive of the complete rootfs. The
archive includes its verified source copies and preserves ownership,
permissions, hardlinks, symlinks, modification times, ACLs and extended
attributes. The checkpoint is published and synced before the active
step receipt. After the recipe, its source cleanup and required checks
succeed, the runner publishes and syncs the completed receipt before
discarding the checkpoint.

The archive needs space for an extra copy of the target filesystem. A
restore temporarily needs additional space for the clean extraction and
displaced target. WSL's virtual disk grows as these copies are written.
Only one checkpoint archive is retained between package operations.

### Resume after an interruption or failure

When a recipe fails, its checkpoint and active receipt remain available
alongside its log and any extracted source tree. Inspect the package log
before attempting the build again. For example, when it is appropriate to
retry with a single make job:

```powershell
.\bootstrap\build-toolchain.ps1 -BuildName build-001 -Jobs 1
```

On a rerun with an active step, the runner verifies the saved archive
against the active receipt. It extracts into a fresh sibling directory,
replaces the failed rootfs at its original absolute path, and validates
the restored source files and build environment. Keeping `$LFS` at the
same path preserves the cross-toolchain's configured prefixes and
sysroot. The active receipt stays in place until restoration succeeds,
so another interruption during restoration can be recovered from the
same archive. The recipe is then extracted again and retried from its
beginning. Previous completed steps and all external logs are preserved.

Check the receipt and logs from Windows:

```powershell
wsl -d WisteriaBuild -u root --exec cat /var/lib/wisteria/builds/build-001/section2.state
wsl -d WisteriaBuild -u root --exec ls -lt /var/lib/wisteria/builds/build-001/logs/section2
```

## Acceptance checks

1. Run through Binutils pass 1 using `-Through 05-02-binutils-pass1`.
   Confirm that its log is successful, the receipt records exactly that
   completed recipe with no active step, and the checkpoint is discarded.
2. Resume through GCC pass 1. The runner should start at that step and
   preserve the earlier completion record. Continue through Glibc and
   review all of its sanity check outputs in the package log.
3. Exercise recovery in a separate prepared build. Interrupt a recipe
   after its active receipt is published, preferably during installation.
   The receipt should name the interrupted recipe and the checkpoint
   should still exist. Rerunning the same command should restore and
   retry that recipe, preserving earlier completed records and logs.
   Also exercise an interruption during checkpoint creation or restoration
   to confirm that the next invocation finds a consistent recovery path.
4. Complete all 22 recipes. Expect a `stage=ready` receipt containing all
   22 completed records, no active step, and no remaining checkpoint.
   The final checks verify the target tools, library-loader and compiler
   links, ELF interpreter paths, and the clean source input set. The
   completion message is `Section 2 ready for Chapter 7`.
5. Run the same command again. A ready build should validate the sources,
   target and completed recipe fingerprints without rebuilding packages.

### Observed Chapter 5 validation

Binutils pass 1, GCC pass 1, Linux API headers, Glibc and the checkpoint
lifecycle were verified in WisteriaBuild. The remaining 18 recipes and
further interruption cases during checkpoint creation or restoration
still require runtime validation.

- `build-001` completed the Binutils pass 1 recipe in 43 seconds with
  `MAKEFLAGS=-j12`. The active receipt's SHA-256 matched its private
  checkpoint archive during the build. After success, the source tree and
  checkpoint were removed, all 94 inputs verified, and the receipt recorded
  step 1 of 22. A rerun through the same boundary skipped the completed recipe.
- The installed assembler reported `x86_64-lfs-linux-gnu` as its target.
  The installed linker reported the exact `build-001/rootfs` sysroot, and
  its two installed paths shared the same inode. The package log contained
  nonfatal optional libdebuginfod and libtool warnings and zero fatal
  diagnostics.
- In `build-003`, the Binutils installation was deliberately interrupted
  after nine files had been installed under `$LFS/tools`. The receipt
  retained the active step and the verified checkpoint. The resumed
  invocation restored the checkpoint, leaving an empty tools directory
  before retrying and a clean set of sources. The retry completed in
  42 seconds and verified all 94 inputs. Both attempt logs were retained.
  The recovered linker used the `build-003/rootfs` sysroot, the receipt
  recorded the completed step, and no checkpoint or restore staging
  paths remained.
- `build-001` then completed GCC pass 1 in 570 seconds with
  `MAKEFLAGS=-j4`, preserving its committed Binutils step. The checkpoint
  hash matched the active-step receipt and the saved Binutils linker paths
  preserved their hardlink relationship. The new GCC and G++ both reported
  version 16.2.0 and successfully compiled x86-64 relocatable ELF objects.
  GCC reported the intended target tuple and sysroot, used the installed
  cross assembler and linker, and found its bootstrap libgcc archive in
  `tools`. The installed `limits.h` matched the three concatenated headers
  from the pinned GCC archive. The package log had zero fatal diagnostics
  and 26 nonfatal warning lines. Both completed steps were retained, the
  source input set and checkpoint cleanup were verified, and a rerun through
  GCC pass 1 performed no further builds. Linking against the target C
  library is verified later by the Glibc recipe.
- `build-001` completed the Linux API headers recipe in 14 seconds with
  `MAKEFLAGS=-j4`. All 1,032 copied header paths in the package log matched
  the installed files under `$LFS/usr/include`. Every installed file had
  an `.h` extension, and `linux/version.h` reported version 7.1.8. A
  freestanding cross-compiler probe resolved `linux/version.h`,
  `linux/types.h`, and `asm/unistd.h` inside the target and produced a
  valid x86-64 relocatable ELF object. There were zero warnings or fatal
  diagnostics in the package log. The source tree and checkpoint were
  removed, all 94 inputs were verified, and a rerun through the same
  boundary skipped all three completed steps.
- `build-001` completed Glibc 2.44 in 208 seconds with `MAKEFLAGS=-j4`.
  Every LFS toolchain sanity check passed, including the target ELF
  interpreter, three startup objects, compiler header search paths,
  sysroot-relative linker search directories, target `libc.so.6`, and
  target dynamic loader. An independent probe included the installed
  Glibc 2.44 headers, linked against the target C library, and produced
  an x86-64 ELF executable requesting `/lib64/ld-linux-x86-64.so.2` and
  `libc.so.6`. Both loader symlinks and the installed `ldd` script were
  correct. The executable was inspected statically. The log had zero fatal
  diagnostics and 45 nonfatal warning lines, including the book's
  documented optional `msgfmt` notice. All 94 source inputs were verified,
  the checkpoint and extracted tree were removed, and a rerun through
  Glibc skipped all four completed steps.

The [study guide](study-guide.md) provides a reading path through the
package instructions and the orchestration and recovery scripts.

[toolchain]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/partintro/toolchaintechnotes.html
[compilation]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/partintro/generalinstructions.html
[tests]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter04/abouttestsuites.html
[glibc]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter05/glibc.html
