# Configuring the target shell

Wisteria's first Section 5 step covers LFS 13.1-systemd §§9.7–9.9.
The [runtime and recovery checks](#observed-validation) passed on `build-001`.

## Verify Chapter 9

After configuring the shell, run the read-only checks in PowerShell at
the repository root. The [final verification](#final-chapter-9-verification)
passed on `build-001`.

```powershell
.\bootstrap\verify-chapter9.ps1 -BuildName build-001
```

The [launcher](../bootstrap/verify-chapter9.ps1) uses the locked
[system runner](../bootstrap/build-system.sh) to validate the completed
receipts and the installed shell files. The [chroot launcher](../bootstrap/run-in-chroot.sh)
binds the target read-only beneath a private overlay. Temporary files
live on tmpfs and disappear when the session ends. The checks use an
isolated network namespace for local name resolution.
The target and receipts stay intact. The runner records the result under
`logs/section5/` in the named build directory.

The [Chapter 9 verifier](../profiles/lfs-13.1-systemd/chapter09/verify-chapter9.sh)
checks IPv4 and IPv6 localhost resolution, the Chapter 7 hostname alias,
UTC, systemd defaults and service presets, and `/tmp` permissions.
The [shell verifier](../profiles/lfs-13.1-systemd/chapter09/verify-shell.sh)
repeats the login and Readline probes. These checks cover an offline
chroot where WSL2 supplies the kernel and hostname.

## Decisions deferred until boot

| Pinned LFS section | Chroot decision and later work |
| --- | --- |
| [§9.2 Networking](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter09/network.html) | Keep the Chapter 7 build-host alias in `/etc/hosts` (`dhd` on `build-001`). The offline milestone needs no `/etc/resolv.conf`. At boot, choose a hostname, interface, addressing and DNS policy. |
| [§9.3 Modules](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter09/udev.html) and [§9.4 Devices](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter09/symlinks.html) | Inspect the boot target before selecting module overrides, udev rules or stable names for duplicate devices. |
| [§9.5 Clock](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter09/clock.html) | Keep the Chapter 8 UTC timezone. Confirm the hardware clock convention and time synchronization when booting. |
| [§9.6 Console](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter09/console.html) | Choose a virtual console keymap and font at boot. The `TERM=linux` login check covers character encoding. |
| [§9.10 Systemd](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter09/systemd-custom.html) | Keep the installed defaults and presets. Review service overrides, journal retention, core dumps, temporary files and session behavior with systemd running as PID 1. |
| [Chapter 10 Boot setup](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter10/introduction.html) | Defer the boot filesystem table, kernel image and GRUB deployment until a boot target is selected. |

## Configure the shell from Windows

Use PowerShell at the repository root after Chapter 8 finalization.
The launcher selects the registered WisteriaBuild distribution and the
named target. Replace `build-001` with your build name if needed.

```powershell
.\bootstrap\configure-system.ps1 -BuildName build-001
```

The [launcher](../bootstrap/configure-system.ps1) selects
`--configure-shell` in the [system runner](../bootstrap/build-system.sh).
The runner locks the workspace and checks the pinned inputs, the Chapter 7
backup, all 80 package records and the completed Chapter 8 cleanup.
It checks the installed native binary inventory against the cleanup receipt.

## Read the recipes

| LFS section | Script | Target files |
| --- | --- | --- |
| [9.7 System locale](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter09/locale.html) | [locale.sh](../profiles/lfs-13.1-systemd/chapter09/locale.sh) | `/etc/locale.conf`, `/etc/profile` |
| [9.8 Readline](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter09/inputrc.html) | [inputrc.sh](../profiles/lfs-13.1-systemd/chapter09/inputrc.sh) | `/etc/inputrc` |
| [9.9 Login shells](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter09/etcshells.html) | [etcshells.sh](../profiles/lfs-13.1-systemd/chapter09/etcshells.sh) | `/etc/shells` |

The locale recipe first checks the Glibc data installed in Chapter 8.
The system default is `en_US.UTF-8`. A login shell with `TERM=linux`
selects `C.UTF-8` for the Linux console. Both use UTF-8.

Wisteria spells out the locale variables in `/etc/profile` so an inherited
value containing spaces stays intact during cleanup. An unset `TERM`
selects the default. The [chroot launcher](../bootstrap/run-in-chroot.sh)
uses private devices and disables Bash startup files for these four scripts.
The [verifier](../profiles/lfs-13.1-systemd/chapter09/verify-shell.sh)
then starts real Bash login shells with an empty home and simulated
terminal types. It checks exported locale settings with and without stale
overrides, reads the live Readline bindings from interactive Bash and
resolves both login paths to the installed Bash.

## Follow the checkpoint

The [Section 5 runner](../bootstrap/section5-shell.sh) treats all four
files as one change. Paths below are relative to the named build directory
in WisteriaBuild, such as `/var/lib/wisteria/builds/build-001`.

1. The first run requires all four paths to be absent. It saves
   `section5-checkpoint.tar` and records its SHA-256 in `section5.state`
   with `stage=applying` before writing any settings.
2. If a recipe or verification stops, rerun the same PowerShell command.
   The runner checks the archive against the receipt, restores the
   pre-configuration tree and retries the three recipes.
3. After verification, the runner publishes `stage=ready` with hashes
   of the Chapter 8 receipt, the scripts and the installed files. It
   then removes the rolling archive. A healthy rerun checks those
   hashes and repeats the shell probes without rewriting the settings.

The launcher prints the path of each attempt's log under
`logs/section5/`. Use the last script name and the error there to
identify where an interrupted attempt stopped.

## Observed validation

The first run (`section5.SV8STqRH.log`) stopped at the language check.
The installed Glibc `en_US` data specifies `American English`. The
original check expected `English`. After correcting the check, the
retry restored the checkpoint and verified the language, character map,
currency and dialing prefix.

The recovery drill (`section5.03gxn06y.log`) stopped deliberately after
the locale recipe. Only `/etc/locale.conf` and `/etc/profile` existed
among the four destinations. The archive matched the active receipt's
SHA-256. With the temporary stop removed, `section5.hiqAvDk1.log`
records restoration, all three recipes and successful verification.
The pre-existing regular files in `/etc` matched their original digest.

Independent login checks started both `/bin/sh` and `/bin/bash` with
stale locale overrides. Both exported `C.UTF-8` for `TERM=linux` and
`en_US.UTF-8` for `TERM=xterm` or unset `TERM`. Interactive Bash
reported all five Readline settings and twelve bindings for both
terminal types.

The healthy rerun (`section5.kBhZyaAg.log`) ran only the verifier.
All four files retained their contents, inodes and modification
times. The Section 5 receipt remained `ready` with the same digest.
The earlier receipts, locale archive and native binary fingerprint
matched the pre-run values. No rolling archive, staging directory or
target mount remained.

### Final Chapter 9 verification

The first attempt (`section5.6uvSDdmZ.log`) stopped at the root
permission check. OverlayFS takes the merged root's mode from its upper
directory. The launcher now sets that directory to `0755` inside the
private `0700` tmpfs.

The second attempt (`section5.Y73VSQGF.log`) exposed a limitation of
`getent ahostsv4`. Its `AI_ADDRCONFIG` filter excludes loopback when
checking for configured interfaces. The verifier now requests IPv4 and
IPv6 separately through Glibc's configured name service using Python's
`socket.getaddrinfo` in the isolated network namespace.

The successful run (`section5.kKEXinIt.log`) verified both loopback
addresses, the retained hostname alias, UTC, systemd presets and
defaults, and the `/tmp` policy. The login and Readline probes passed.
All 94 source files and the native binary inventory matched.

An independent inventory before the first attempt and after the final
run covered 58,721 target entries and 4,398,815,835 bytes of regular
file contents. The SHA-256 fingerprint matched across file contents,
symlink destinations, ownership, permissions, inode numbers, link counts,
extended attributes and modification and change times. All five receipts
and the Chapter 7 backup also matched. No target mounts, staging files or
rolling checkpoint remained.
