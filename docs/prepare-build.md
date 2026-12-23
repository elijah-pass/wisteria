# Prepare a named LFS build (Chapters 1–4)

This section prepares the Linux filesystem, release-exact source inputs,
and unprivileged build environment for LFS 13.1-systemd. It finishes at
the point where Chapter 5 can begin. See the [milestone plan](first-milestone.md)
for the selected release and WSL2 adaptations.

## Run from Windows PowerShell

Complete the [build host setup](build-host.md) first. Then from the
repository root run the preparation launcher with a build name.

```powershell
.\bootstrap\prepare-build.ps1 -BuildName build-001
```

Names are 1–64 characters, starting with an ASCII letter or digit and
containing letters, digits, hyphens, and underscores. The launcher uses
the registered `WisteriaBuild` WSL2 guest and the same setup receipt as
the host launcher. If that receipt is in a custom Windows state
directory, pass the same `-StateDirectory` argument used during setup.

The Chapter 4 environment check defaults to the guest's available
logical CPUs for parallel `make` jobs. To select a smaller positive
number for the check, use `-Jobs`.

```powershell
.\bootstrap\prepare-build.ps1 -BuildName build-001 -Jobs 4
```

On success the output includes `Section 1 ready for Chapter 5`, the
absolute Linux target path, the selected environment values, and the
path to the preparation log.

## Build data

Inside `WisteriaBuild`, the workspace contains the following paths for
this build.

```text
/var/lib/wisteria/
├── cache/lfs-13.1-systemd/
└── builds/build-001/
    ├── section1.state
    ├── logs/
    └── rootfs/
        ├── bin -> usr/bin
        ├── etc/
        ├── lib -> usr/lib
        ├── lib64/
        ├── sbin -> usr/sbin
        ├── sources/
        ├── tools/
        ├── usr/
        │   ├── bin/
        │   ├── lib/
        │   └── sbin/
        └── var/
```

The root filesystem and its parent directories are owned by root. The
directories specified by LFS Section 4.3 are owned by `lfs`, and
`rootfs/sources` has sticky mode `1777` with root-owned archives and
checksum list. Each build has independent source copies so its contents
will be available when it enters the chroot.

The preparation log records the host check, download or cache reuse,
checksum verification, and clean shell configuration. Each invocation
creates a separate log. The private `section1.state` file records
`stage=preparing` until the preparation succeeds, along with SHA-256
fingerprints of the committed release manifests. It changes atomically
to `stage=ready` after verification.

## How preparation works

1. **Verify the host (Chapter 2).** Confirm the recorded WSL2 instance
   matches the pinned host profile. Inside the guest, reuse the host
   provisioner's ready-state check, including the package inventory and
   unprivileged compiler check. Validate the managed ext4 paths, the
   target, its filesystem permissions, and mount options.
2. **Obtain the inputs (Chapter 3).** Use the 94 entries in the committed
   `profiles/lfs-13.1-systemd/wget-list-systemd` and `md5sums` files.
   Verify each existing cached file against its published checksum and
   download missing files as `lfs`. Verify completed downloads before
   publishing them to the shared cache. Copy the verified archives and
   checksum list into the target's `sources` directory.
3. **Prepare the layout (Chapter 4).** Create the book's minimal
   directories and relative symbolic links. Apply its ownership rules,
   reusing the host's `lfs` account. Verify the environment with a
   clean Bash process running as that user. The process exports the
   selected `LFS`, `LFS_TGT`, `LC_ALL`, `PATH`, `CONFIG_SITE`, and finite
   `MAKEFLAGS`, sets umask `022`, and disables command hashing.

The Chapter 4 environment is built for each invocation by
`bootstrap/run-as-lfs.sh`. Future Chapter 5–6 commands can use this same
launcher with a build name and selected job count. The scoped shell
environment bypasses the host and account startup files, so it works
with independently named targets.

## Reruns and acceptance checks

Run the preparation twice for the same build, then prepare a second
build from an empty target using the shared cache.

```powershell
.\bootstrap\prepare-build.ps1 -BuildName build-001
.\bootstrap\prepare-build.ps1 -BuildName build-001
.\bootstrap\prepare-build.ps1 -BuildName build-002
```

- The first invocation should finish with 94 verified inputs and the LFS
  environment verification as `lfs`.
- The second should verify the existing cache and target, and create
  only a new preparation log.
- The third should reuse the verified cache without needing to download
  its sources again, and create a distinct target.
- For recovery, interrupt preparation of a fresh build during a download.
  After it has stopped, invoke the same build name again. The completed
  cache files should be reused and incomplete staging files discarded.

Inspect preparation state from Windows, for example:

```powershell
wsl --distribution WisteriaBuild --user root --exec cat /var/lib/wisteria/builds/build-001/section1.state
wsl --distribution WisteriaBuild --user root --exec ls -l /var/lib/wisteria/builds/build-001/logs
```

The preparation validates existing files and directories before using
them. A mismatched checksum, unfamiliar workspace contents, changed
manifest, or target already populated by compilation is reported as an
error. A new build name starts another independent target.

If a download URL has become unavailable, obtain the same release
archive from an alternate mirror. The cache expects the exact filename,
root ownership and mode `0644`, and verifies the original published
checksum when preparation is rerun. Investigate any corrupt cache file
before replacing it with a verified copy.

[LFS host requirements](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter02/hostreqs.html) ·
[LFS source preparation](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter03/introduction.html) ·
[LFS directory layout](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter04/creatingminlayout.html) ·
[LFS build environment](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter04/settingenvironment.html)
