# First milestone acceptance

The [first milestone passed](#observed-results) on `build-004` and
`build-005`. Each started with an empty target and followed
the pinned [LFS 13.1-systemd book](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/)
through §11.1 with the [boot work deferred](configure-system.md#decisions-deferred-until-boot).

## Run the pair

Use a clean, committed Git checkout and the registered
[WisteriaBuild host](build-host.md). Both build names must be unused.
Start both builds from PowerShell at the repository root.

```powershell
.\bootstrap\verify-milestone.ps1 -Jobs 4
```

The [driver](../bootstrap/verify-milestone.ps1) pins the commit,
host and job count for the pair. It runs `build-004` first, then
`build-005`. Both can reuse the verified cache of 94 source files.
Each has its own target, logs, receipts and Chapter 7 backup.

| Stage | Existing PowerShell launchers in order |
| --- | --- |
| Prepare the target and sources | `prepare-build.ps1` |
| Build the temporary toolchain and tools | `build-toolchain.ps1` |
| Enter the chroot and save the temporary system | `prepare-chroot.ps1`, `build-chroot-tools.ps1`, `finish-bootstrap.ps1` |
| Build and finalize the native system | `build-system.ps1`, `finish-system.ps1` |
| Configure and verify Chapter 9 | `configure-system.ps1`, `verify-chapter9.ps1` |
| Write §11.1 metadata with codename `wisteria` | `set-release.ps1` |

## Read the evidence

The [host helper](../bootstrap/verify-milestone.sh) checks the build
names and records the inputs in each build's `logs/acceptance-inputs`.
The driver uses the [system runner](../bootstrap/build-system.sh) to
recheck all six receipts and enter each finished chroot. The
[probe](../profiles/lfs-13.1-systemd/acceptance/probe.sh) starts the
target's Bash, compiles a small C program with its GCC, checks the ELF
interpreter and shared libraries, then runs the executable. The target
is mounted read-only beneath an in-memory overlay.

The [comparison](../bootstrap/acceptance-evidence.py) reports the
receipts, ordered recipes, package tests, installed files and probe
results side by side. Review any differences in the context of the
documented [Chapter 8 test results](build-system.md). A generated
machine ID can differ between builds. The milestone measures repeatable
builds and working userspace. Byte-for-byte reproducibility would also
require identical output bytes across the two trees.

Inside WisteriaBuild, look for these files.

- Per-build probe logs under each build's `logs/section5/acceptance.*.log`
- Report at `/var/lib/wisteria/builds/build-005/logs/section5/acceptance-report.md`

After both builds complete, rerun the probes and regenerate the report
without rebuilding the targets. Use the original commit and job count.
The default is four jobs.

```powershell
.\bootstrap\verify-milestone.ps1 -ReportOnly
```

## Observed results

The pair passed at commit `bf279e64a4c7f4f41a2daf645e474c3ffd1ea6f2`
with four jobs per build. Both used the same registered host and
verified the same 94 cached sources. Each produced six ready receipts
and a verified Chapter 7 backup. All 113 ordered recipe records and
all three release files matched.

Both builds verified 80 native packages. The recorded test decisions
and exit codes matched across the pair. Of the 74 packages with status
files, 11 recorded that the upstream suite was skipped. The other six
packages have native verification logs and no test status file.
The GCC suites each recorded 511,240 passes. The 72 documented failures
and two unexpected successes matched by test name and diagnostic.
Glibc and Python also recorded the same accepted chroot exceptions.

The probe logs `acceptance.XiO3Drdm.log` and `acceptance.vT8rHhCu.log`
show Bash 5.3.0 and GCC 16.2.0. Both executables used
`/lib64/ld-linux-x86-64.so.2` and `libc.so.6`, printed
`wisteria-c-ok` and exited with status zero. Neither build had a
remaining checkpoint, staging directory or mount.

### Filesystem comparison

Each target contained 58,722 entries. All common paths matched in type,
permissions, ownership and symbolic link destinations. Each target had
one unique sparse file under `/var/tmp` with a generated `.#sfdisk`
name. The two files had different contents.

Among the common paths, 6,664 files differed in content. Comparing the
Python bytecode headers showed that 6,540 of those files differed only
in the four timestamp bytes. The remaining 124 included the machine ID,
account dates, the linker cache, binaries, archives and generated
documentation. The first milestone establishes repeatability of the
build sequence and userspace checks. The resulting trees differ in bytes.
