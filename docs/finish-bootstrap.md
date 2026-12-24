# Clean up and save the temporary system (Chapter 7, Phase 3)

Section 3 concludes with LFS 13.1-systemd §7.15. All eight
[Chapter 7 temporary packages](build-chroot-tools.md) must be installed
and verified first. The final phase cleans up the files the next stage
will replace and preserves the resulting filesystem as a permanent
backup. [LFS §7.15][cleanup]

## Run from Windows PowerShell

From the repository root, use the same named build that reached
`stage=packages-ready`:

```powershell
.\bootstrap\finish-bootstrap.ps1 -BuildName build-001 -Jobs 4
```

`-Jobs` selects the native probe environment's job count and the maximum
number of XZ compression threads. Omit it to use the guest's available
logical CPUs. The optional `-StateDirectory` works as it does for other
build commands. Compression and full archive verification can take time
because the temporary system and all pinned source archives are included.

## What the cleanup removes

The book removes three groups of temporary files:

- The contents of `/usr/share/info`, `/usr/share/man` and `/usr/share/doc`.
  Their directories remain available for documentation installed later.
- Libtool archive (`.la`) files under `/usr/lib` and `/usr/libexec`,
  which may contain build-time library paths.
- The host-side cross-toolchain in `/tools`. The native assembler, linker,
  compilers and libraries under `/usr` now support builds inside the chroot.

The cleaned target still contains the native temporary tools and every
pinned source and patch in `/sources`. We verify that C and C++ programs
can be compiled and executed after `/tools` is gone and repeat all eight
Chapter 7 package smoke checks before committing cleanup.

## Follow the implementation

- [`finish-bootstrap.ps1`](../bootstrap/finish-bootstrap.ps1) selects
  finalization through the existing Windows-to-WSL launcher.
- [`prepare-chroot.sh`](../bootstrap/prepare-chroot.sh) validates the named
  build and previous receipts and holds the workspace lock.
  [`section3-package-state.sh`](../bootstrap/section3-package-state.sh)
  shares the Phase 2 plan and recipe fingerprint validation.
- [`section3-finalize.sh`](../bootstrap/section3-finalize.sh) manages the
  rolling cleanup checkpoint, its completion receipt, and the separate
  permanent backup publication.
- [`cleanup.sh`](../profiles/lfs-13.1-systemd/chapter07/cleanup.sh)
  implements §7.15.1 within the target, with validated deletion paths and
  physical filesystem traversal. [`verify-cleanup.sh`](../profiles/lfs-13.1-systemd/chapter07/verify-cleanup.sh)
  checks cleanup and compiles and executes new native C and C++ probes.
  The existing [`verify-packages.sh`](../profiles/lfs-13.1-systemd/chapter07/verify-packages.sh)
  checks the eight temporary packages again.
- [`section3-backup.sh`](../bootstrap/section3-backup.sh) creates and
  verifies the compressed archive outside the chroot, after every private
  mount and staged verification file has been removed.

## Permanent archive and progress

The rootfs archive follows the book's XZ-compressed tar format. Wisteria
stores it beside the named target, with its receipt and logs. The archive
is distinct from the disposable rolling checkpoint and remains available
when Chapter 8 starts replacing temporary packages.

```text
/var/lib/wisteria/builds/build-001/
├── section1.state
├── section2.state
├── section3.state
├── section3-ready.tar.xz            retained after successful finalization
├── logs/
│   └── section3/
│       ├── section3.<attempt>.log
│       ├── 07-15-cleanup.<attempt>.log
│       └── 07-15-backup.<attempt>.log
└── rootfs/
```

The temporary-system archive contains relative paths from rootfs. Like
the rolling checkpoint, it uses POSIX pax headers, numeric owners,
permissions, hardlinks, symbolic links, sparse files, ACLs and extended
attributes. It is compressed using XZ with CRC64 integrity checking. The
archive is first written as `.section3-ready.tar.xz.tmp` and its mode is
0600 with root ownership. The runner checks the compressed stream, uses
GNU tar's comparison to verify archived file contents and ordinary
metadata against the target, and compares the full member-name set with
the target filesystem. When verification succeeds it flushes and renames
the archive atomically. The receipt records its SHA-256 fingerprint.
ACLs and extended attributes are included by the archive creation options.

Phase 3 extends the existing `section3.state` receipt without changing
the earlier completed records.

| Stage | Meaning |
| --- | --- |
| `packages-ready` | All eight native packages verified; cleanup can start |
| `cleaning` | Rolling checkpoint protects the pre-cleanup filesystem |
| `backing-up` | Cleanup is committed; create or verify the permanent archive |
| `ready` | Cleanup and permanent backup complete; ready for Chapter 8 |

The cleanup completion record uses `07-15-cleanup` and a combined
fingerprint of the cleanup and native verification scripts. The final
receipt also records `backup-sha256`. The earlier package plan and all
eight package fingerprints remain part of the receipt.

## Interrupted-run recovery

- If cleanup fails after its checkpoint is published, rerun the same
  launcher. It verifies and restores the pre-cleanup filesystem, confirms
  the native toolchain and all eight previously committed packages, then
  retries cleanup from that boundary.
- Once cleanup succeeds, the receipt advances to `backing-up` and the
  rolling checkpoint is discarded. An interrupted compression leaves an
  unpublished, private temporary archive. A rerun can safely recreate
  that file from the cleaned target without performing cleanup again.
- If the permanent archive rename succeeded but the ready receipt was
  interrupted, the next invocation verifies the existing archive against
  the still-cleaned, unmounted target and adopts its SHA-256. A published
  archive that fails validation stops finalization for investigation.
- A `ready` invocation verifies the existing archive hash and contents
  against the clean filesystem and preserves the completed receipt and
  backup. It does not enter a chroot or change the target through script
  staging during this verification.

### Using the backup during Chapter 8

LFS describes restoring this temporary system if later builds need to
restart. Wisteria's retained archive and receipt supply the recovery point.
The [Chapter 8 build runner](build-system.md) now includes an explicit
reset operation coordinated with the `section4.state` receipt.

```powershell
.\bootstrap\restore-bootstrap.ps1 -BuildName build-001 -WhatIf
.\bootstrap\restore-bootstrap.ps1 -BuildName build-001
```

The reset prompts for confirmation before discarding installed Chapter 8
progress. It preserves the earlier receipts, permanent backup and external
logs, and archives any existing Section 4 receipt before recording the
pending reset. The runner verifies the saved SHA-256 and XZ integrity,
extracts numeric ownership, permissions, ACLs and extended attributes into
a clean validated sibling directory, verifies the extracted file set and
source inputs, and replaces rootfs at its original location. Chapter 8 can
restart with zero committed packages after successful restoration. For
ordinary interrupted Chapter 8 builds, the package-level rolling checkpoint
remains the recovery path. [LFS restore instructions][cleanup]

The Chapter 8 reset command passed runtime validation on a disposable
copy of `build-001` with Man-pages and Iana-Etc committed. The restored
filesystem matched all 20,635 archive entries, all 94 release inputs
passed checksum verification, and the saved Section 4 receipt retained
both completed packages. The new receipt recorded zero completed packages,
and the original build, historical receipts and permanent archive were
preserved. The [Chapter 8 guide](build-system.md) records the evidence.

## Acceptance checks

The following checks validate the Phase 3 implementation on WisteriaBuild.

1. Run `finish-bootstrap.ps1` on `build-001`. Confirm that the cleanup
   log reports removal of the temporary files and `/tools`, all eight
   package checks pass, and native C and C++ programs compile and execute
   after cleanup. The final archive must be produced outside rootfs.
2. Inspect the receipt and archive from Windows:

   ```powershell
   wsl -d WisteriaBuild -u root --exec cat /var/lib/wisteria/builds/build-001/section3.state
   wsl -d WisteriaBuild -u root --exec ls -lh /var/lib/wisteria/builds/build-001/section3-ready.tar.xz
   wsl -d WisteriaBuild -u root --exec sha256sum /var/lib/wisteria/builds/build-001/section3-ready.tar.xz
   wsl -d WisteriaBuild -u root --exec xz --test /var/lib/wisteria/builds/build-001/section3-ready.tar.xz
   ```

   Expect `stage=ready`, no active step or rolling checkpoint, the
   cleanup completion record, and an archive SHA-256 that matches the
   receipt. Review the backup attempt log for the filesystem comparison.
3. Repeat the finalization command. Expect the existing backup and
   receipt to be verified without replacing them.
4. Exercise recovery from a failed cleanup and interrupted backup
   creation on a Chapter 7-ready build. Check that cleanup failure
   restores its checkpoint and that backup failure preserves the already
   committed cleanup and permits archive creation to resume.

### Observed Phase 3 validation

`build-001` completed Chapter 7 finalization with four jobs. The following
recovery and verification checks passed.

- The first cleanup attempt deliberately returned status 97 after
  deleting the temporary documentation, libtool archives and `/tools`.
  Its active `07-15-cleanup` receipt retained every earlier completion
  record. The 5,082,193,920-byte rolling checkpoint matched its recorded
  SHA-256 independently. The archive contained 1,916 entries under
  `/tools`, 1,681 documentation entries and all 28 libtool archives that
  had been removed from the live target. No target mounts or held
  workspace lock remained. The original cleanup recipe was restored
  byte-for-byte after the controlled failure.
- The resumed invocation restored the checkpoint to the original rootfs
  location, reverified the original native toolchain and all eight
  completed packages, and repeated cleanup. Post-cleanup checks confirmed
  that the documentation directories were empty, all 28 libtool archives
  were removed, `/tools` was absent, both freshly compiled C and C++
  programs ran with the native compiler and loader, and all eight package
  smoke checks still passed. The source set was verified again. The rootfs
  decreased from approximately 4.8 GiB to 3.0 GiB.
- After the successful cleanup receipt was published, we deliberately
  sent SIGTERM to the XZ process compressing the temporary backup. The
  runner correctly propagated the failure and retained `stage=backing-up`
  with the completed cleanup record and no active or rolling checkpoint.
  The 7,135,232-byte unpublished archive failed the XZ integrity check as
  expected. The cleaned rootfs was preserved. The next invocation removed
  that private partial archive and restarted compression without
  repeating cleanup.
- The replacement archive passed the full XZ integrity check, GNU tar
  comparison and exact member-name comparison. To exercise the remaining
  recovery boundary, the runner deliberately stopped with status 98 after
  publishing the verified archive and before writing the final ready
  receipt. After restoring the original runner, the next invocation
  identified the published archive, verified it against the cleaned
  filesystem and adopted the same SHA-256. It wrote `stage=ready` with no
  active step or rolling checkpoint. The permanent archive's inode,
  size, mode, ownership and modification time were preserved.
- A healthy finalization rerun verified the existing backup against
  the target and left its receipt and archive identity unchanged. The
  earlier Phase 1 and Phase 2 launchers rejected the finalized build.
- The permanent archive was independently extracted into a fresh temporary
  sibling directory using numeric ownership, exact permissions, ACL and
  xattr restoration options. GNU tar's full comparison passed on the
  extracted filesystem. A separate metadata comparison covered 20,635
  paths, including numeric ownership, file modes, nanosecond modification
  times, sizes, symbolic link targets and 701 hardlink groups. Both trees
  had zero extended attribute records. All 94 restored release inputs
  matched their pinned MD5 checksums, and the cleaned locations and empty
  mountpoint directories matched the original. The test directory was
  removed without replacing the live rootfs or its backup.

The final permanent archive is `/var/lib/wisteria/builds/build-001/section3-ready.tar.xz`.
It contains a 3,052.8 MiB uncompressed tar stream and occupies 1,227,335,080
bytes (1,170.5 MiB) with CRC64 integrity checking. The stored SHA-256 is:

```text
7c9e9fc75ac9aa5784c64b184d3df271321aa50c4043bf504d4571664c69d085
```

Logs in the named build's `logs/section3` directory provide the recovery
and verification evidence.

| Log | Observed result |
| --- | --- |
| `07-15-cleanup.L7QgmpaV.log` | Deliberate cleanup failure, all virtual mounts released |
| `section3.GG0v60vD.log` | Cleanup checkpoint restored and committed; interrupted backup |
| `07-15-cleanup.9OITtadB.log` | Successful cleanup and post-cleanup native probes |
| `07-15-backup.3G5xgy3E.log` | Actual SIGTERM during compression |
| `07-15-backup.gX0DY31I.log` | Restart, archive comparison and atomic publication |
| `section3.omRzymp9.log` | Deliberate exit before ready-receipt publication |
| `section3.9qvr5oGc.log` | Published backup adopted and ready receipt committed |
| `section3.bIJJqZZW.log` | Healthy ready-state rerun |
| `07-15-restore-check.j3iah7vb.log` | Independent extraction and metadata verification |

The temporary system and its permanent recovery point supplied the
Chapter 8 handoff. The initial restore exercise used a disposable sibling
to validate the archive. The explicit Chapter 8 reset was later verified
on a disposable copy with two committed packages, recovering the same
temporary system and preserving both receipts. Phase 1 of Chapter 8 has
since passed its build and recovery checks in `build-001`.
Interruptions during rolling checkpoint creation or restoration itself
remain untested.

[cleanup]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/cleanup.html
