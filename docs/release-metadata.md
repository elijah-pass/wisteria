# Release metadata for the LFS baseline

[LFS 13.1-systemd §11.1](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter11/theend.html)
leaves two codename fields for the builder to choose. We recommend
`wisteria` so the build carries the project name while tools still
identify the pinned distribution as Linux From Scratch. A separate
Wisteria distribution ID and version would change how software identifies
the system and would require a separate release policy.

## Run from Windows

The [installation and recovery checks](#observed-validation) passed on
`build-001`. After Chapter 9, use PowerShell at the repository root.

```powershell
.\bootstrap\set-release.ps1 -BuildName build-001 -Codename wisteria
```

The [launcher](../bootstrap/set-release.ps1) requires an explicit codename.
Use 1–32 characters, starting with a lowercase ASCII letter. The remaining
characters may be lowercase ASCII letters, digits or hyphens. This project
convention keeps the value safe to insert into both quoted fields. Use the
same codename for both builds in the milestone acceptance check.

## What the target reports

The [release recipe](../profiles/lfs-13.1-systemd/chapter11/release.sh)
creates `/etc/lfs-release` with the single line `13.1-systemd` and
`/etc/lsb-release` with these fields for the example above.

```text
DISTRIB_ID="Linux From Scratch"
DISTRIB_RELEASE="13.1-systemd"
DISTRIB_CODENAME="wisteria"
DISTRIB_DESCRIPTION="Linux From Scratch"
```

Chapter 8's [systemd recipe](../profiles/lfs-13.1-systemd/chapter08/systemd.sh)
created `/etc/os-release` with only the `NAME` line. The release step
checks that placeholder before replacing it with the complete file.

```text
NAME="Linux From Scratch"
VERSION="13.1-systemd"
ID=lfs
PRETTY_NAME="Linux From Scratch 13.1-systemd"
VERSION_CODENAME="wisteria"
HOME_URL="https://www.linuxfromscratch.org/lfs/"
RELEASE_TYPE="stable"
```

`RELEASE_TYPE` describes the upstream LFS release. The codename is
the only choice that varies between invocations.

## Follow the checkpoint

The [system runner](../bootstrap/build-system.sh) locks the workspace,
requires a ready `section5.state` and repeats the Chapter 9 checks.
The [release runner](../bootstrap/section5-release.sh) uses the named
build directory in WisteriaBuild, such as `/var/lib/wisteria/builds/build-001`.

1. The runner saves `section5-checkpoint.tar` and records
   `stage=applying` in `section5-release.state` before invoking
   `release.sh --install` with the codename.
2. If interrupted, repeat the same PowerShell command. The runner
   verifies and restores the checkpoint before retrying the installation.
3. The `--verify` pass checks the three files. The runner publishes
   `stage=ready` and removes the rolling checkpoint. Repeating the
   command on a ready build verifies the metadata without rewriting it.

Each attempt prints its log path under `logs/section5/`. The Chapter 9
receipt and the release receipt record separate steps.

## Observed validation

The recovery drill on `build-001` deliberately stopped after writing
`/etc/lfs-release` (`section5.iUUsgQGm.log`). The active receipt's
SHA-256 matched the archive. Among the three release paths, the archive
contained only the Chapter 8 `/etc/os-release` placeholder.

After removing the temporary stop, the retry (`section5.DrBnNdp2.log`)
restored the checkpoint, repeated the Chapter 9 checks and installed
all three files. Each matched the expected bytes and had mode `0644`,
root ownership and one hard link. Python's `platform.freedesktop_os_release()`
inside the chroot reported `lfs`, `13.1-systemd` and `wisteria`.

The healthy rerun (`section5.2BQCSSfD.log`) verified the metadata in
a read-only view. All three files and the ready receipt retained their
contents, inodes and modification times. The earlier receipts and the
other regular files under `/etc` matched their pre-run hashes. No
rolling checkpoint, staging directory or target mount remained.
