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

### Observed Chapter 5–6 validation

All 22 Chapter 5–6 recipes and the normal checkpoint lifecycle were
verified in WisteriaBuild. Recovery from an interrupted package install
also passed in a separate build. Further interruption cases during
checkpoint creation or restoration still require runtime validation.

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
- `build-001` completed Libstdc++ in 62 seconds with `MAKEFLAGS=-j4`,
  finishing Chapter 5. G++ selected the target `libstdc++.so.6.0.36`, its
  GCC 16.2.0 C++ headers were installed in the expected `tools` directory,
  and all four specified libtool archive files were removed. A separate
  `iostream` probe compiled and linked into an x86-64 ELF executable
  needing `libstdc++.so.6` and `libc.so.6`, with the target dynamic
  interpreter. The package log had zero fatal diagnostics and seven
  nonfatal warning lines, including disabled symbol versioning because
  GCC pass 1 has no shared libgcc_s. The checkpoint and source tree were
  removed, all 94 source inputs verified, and a healthy rerun skipped
  all five completed recipes.
- `build-001` completed M4 in 22 seconds with `MAKEFLAGS=-j4`. The
  installed `/usr/bin/m4` was an executable x86-64 ELF file containing
  the GNU M4 1.4.21 version string, requesting the target loader and
  `libc.so.6`. Its configure log identified the Debian build triplet,
  the LFS host triplet, and the target `config.site`. The two expected
  POSIX spawn directory-change cache entries persisted, and an
  independent cross-compile/link probe verified both interfaces using
  the target Glibc headers and library. The M4 package log had no
  warnings or fatal diagnostics. Its checkpoint and extracted sources
  were removed, all 94 source inputs verified, and the boundary rerun
  skipped all six completed steps.
- `build-001` completed Ncurses in 58 seconds with `MAKEFLAGS=-j4`.
  The host-native `tic` reported Ncurses 6.6.20251230, and a separate
  target `tic` binary and 2,899 regular terminal description files were
  installed. The `libncurses.so` compatibility link resolved to
  `libncursesw.so.6`, and a C probe using `cchar_t` and wide-character
  functions compiled and linked through that alias against the intended
  target libraries. The package log had seven nonfatal warnings and no
  fatal diagnostics. Checkpoint and source cleanup, all 94 source
  checksums and the healthy rerun through step seven passed.
- `build-001` completed the remaining 15 Chapter 6 recipes, from Bash
  through GCC pass 2, with `MAKEFLAGS=-j4`. Their recorded recipe times
  totaled 1,246 seconds, including 67 seconds for Binutils pass 2 and
  916 seconds for GCC pass 2. Each of the 22 package logs contains a
  successful completion and source verification record. The log review
  found nonfatal compiler warnings, optional dependency notices and
  staged-install warnings, with no fatal build diagnostics.
- The completed target passed a separate static inspection of 37
  executables, covering all 17 Chapter 6 recipes, essential Coreutils
  commands and the native compiler's helper programs. Each was an
  executable x86-64 ELF file requesting `/lib64/ld-linux-x86-64.so.2`.
  All recursively declared shared-library dependencies were found in
  the target, including the C and C++ runtime libraries. The installed
  Libstdc++ exported the `GLIBCXX_3.4` and `CXXABI_1.3` symbol versions.
  The required filesystem and command symlinks, terminfo and File magic
  database, and package-specific install and cleanup operations were
  also verified.
- The final receipt recorded `stage=ready`, all 22 completed recipes,
  and no active step or checkpoint SHA-256. There was no checkpoint or
  restore staging directory left, and the source directory contained
  only the 94 pinned inputs and their checksum manifest. A full rerun
  verified the source inputs and completed recipe fingerprints, repeated
  the readiness checks, and reported `Section 2 already ready for Chapter 7`
  without recompiling any recipes. Native execution and compiler probes
  inside the target are the next boundary, when Chapter 7 enters chroot.

The [Milestone 1 study guide](study-guide-milestone-1.md) provides a reading path through the
package instructions and the orchestration and recovery scripts.

[toolchain]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/partintro/toolchaintechnotes.html
[compilation]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/partintro/generalinstructions.html
[tests]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter04/abouttestsuites.html
[glibc]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter05/glibc.html
