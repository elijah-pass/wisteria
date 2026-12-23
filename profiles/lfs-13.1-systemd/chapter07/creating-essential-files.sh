#!/bin/bash
# LFS 13.1-systemd, section 7.6 — Creating Essential Files and Symlinks.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/createfiles.html
set -euo pipefail

# The account databases and login logs belong to the target system. Confirm
# the staging path and clean environment before writing those absolute paths.
if [[ $EUID != 0 || $0 != /.wisteria-step/creating-essential-files.sh ||
    $HOME != /root || $PATH != /usr/bin:/usr/sbin ||
    -v LFS || -v WSL_DISTRO_NAME || ! -f /sources/md5sums ]]; then
    printf '%s\n' 'Creating essential files requires the clean Section 3 chroot.' >&2
    exit 1
fi
umask 022

# The pinned recipes have not created these account files or login logs yet.
# If a file already exists, only accept an ordinary private root-owned file.
# This prevents the write below or a permission change from following a
# symbolic link or changing a different file linked to the same inode.
for path in /etc/{hosts,passwd,group} /var/log/{btmp,lastlog,faillog,wtmp}; do
    if [[ -e $path || -L $path ]]; then
        [[ -f $path && ! -L $path && $(stat -c '%u:%g:%h' -- "$path") == 0:0:1 ]] || {
            printf 'Unexpected existing file: %s\n' "$path" >&2
            exit 1
        }
    fi
done

# The kernel keeps track of mounts in procfs. The symlink makes that current
# process-specific information available at the traditional mtab path.
ln -sv /proc/self/mounts /etc/mtab

# Create the local-host entry used by package configuration and tests.
# This unquoted here-document allows Bash to substitute the current hostname.
cat > /etc/hosts << EOF
127.0.0.1  localhost $(hostname)
::1        localhost
EOF

# Create the exact account and group databases specified by the systemd
# edition of the pinned book. The colon-separated records assign stable
# numeric IDs, home directories, and shells to the accounts needed later.
# Quoting the here-document delimiter keeps its contents literal.
cat > /etc/passwd << 'EOF'
root:x:0:0:root:/root:/bin/bash
bin:x:1:1:bin:/dev/null:/usr/bin/false
daemon:x:6:6:Daemon User:/dev/null:/usr/bin/false
messagebus:x:18:18:D-Bus Message Daemon User:/run/dbus:/usr/bin/false
systemd-journal-gateway:x:73:73:systemd Journal Gateway:/:/usr/bin/false
systemd-journal-remote:x:74:74:systemd Journal Remote:/:/usr/bin/false
systemd-journal-upload:x:75:75:systemd Journal Upload:/:/usr/bin/false
systemd-network:x:76:76:systemd Network Management:/:/usr/bin/false
systemd-resolve:x:77:77:systemd Resolver:/:/usr/bin/false
systemd-timesync:x:78:78:systemd Time Synchronization:/:/usr/bin/false
systemd-coredump:x:79:79:systemd Core Dumper:/:/usr/bin/false
uuidd:x:80:80:UUID Generation Daemon User:/dev/null:/usr/bin/false
systemd-oom:x:81:81:systemd Out Of Memory Daemon:/:/usr/bin/false
nobody:x:65534:65534:Unprivileged User:/dev/null:/usr/bin/false
EOF

cat > /etc/group << 'EOF'
root:x:0:
bin:x:1:daemon
sys:x:2:
kmem:x:3:
tape:x:4:
tty:x:5:
daemon:x:6:
floppy:x:7:
disk:x:8:
lp:x:9:
dialout:x:10:
audio:x:11:
video:x:12:
utmp:x:13:
clock:x:14:
cdrom:x:15:
adm:x:16:
messagebus:x:18:
systemd-journal:x:23:
input:x:24:
mail:x:34:
kvm:x:61:
systemd-journal-gateway:x:73:
systemd-journal-remote:x:74:
systemd-journal-upload:x:75:
systemd-network:x:76:
systemd-resolve:x:77:
systemd-timesync:x:78:
systemd-coredump:x:79:
uuidd:x:80:
systemd-oom:x:81:
wheel:x:97:
users:x:999:
nogroup:x:65534:
EOF

# Some Chapter 8 package tests require an unprivileged account. Create the
# temporary tester account with UID/GID 101 and give it a home directory.
# Chapter 8 removes this account after it finishes using it.
echo 'tester:x:101:101::/home/tester:/bin/bash' >> /etc/passwd
echo 'tester:x:101:' >> /etc/group
install -o tester -d /home/tester

# The book starts a new login shell after creating the account databases,
# so Bash can resolve the user's name instead of displaying "I have no name!".
# Run the remaining commands in a fresh noninteractive login shell and return
# its status to the orchestrator. An interactive exec would replace this script
# before it could report completion.
/usr/bin/bash --login -c '
    set -euo pipefail
    [[ $(id -un) == root ]]

    # Initialize the files used to record successful and failed logins.
    # Group utmp may update lastlog; btmp is readable only by root.
    touch /var/log/{btmp,lastlog,faillog,wtmp}
    chgrp -v utmp /var/log/lastlog
    chmod -v 664 /var/log/lastlog
    chmod -v 600 /var/log/btmp
'
