#!/bin/bash
# LFS 13.1-systemd, section 8.30 — Shadow-4.20.2.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/shadow.html

# Preserve the manual pages installed by Man-pages in Phase 1. Change the
# default password-hashing method to YESCRYPT, use the target's established
# /var/mail hierarchy, and remove redundant /bin and /sbin PATH entries.
find man -name Makefile.in -exec sed -i 's/getspnam\.3 / /' {} \;
find man -name Makefile.in -exec sed -i 's/passwd\.5 / /' {} \;
sed -e 's:#ENCRYPT_METHOD SHA512:ENCRYPT_METHOD YESCRYPT:' \
    -e 's:/var/spool/mail:/var/mail:'                      \
    -e '/PATH=/{s@/sbin:@@;s@/bin:@@}'                     \
    -i etc/login.defs

# Give passwd its final path before configuring Shadow. Brace expansion
# produces --with-bcrypt and --with-yescrypt, using the Libxcrypt algorithms.
# Systemd's logind will become available in a later phase; for the incomplete
# system, keep the book's interim login tracking and group-name limit.
touch /usr/bin/passwd
./configure --sysconfdir=/etc   \
            --disable-static    \
            --with-{b,yes}crypt  \
            --without-libbsd    \
            --disable-logind    \
            --with-group-name-max-length=32
make

# The pinned book supplies no test-suite step for Shadow. The post-install
# native verification checks the resulting tools and account databases.
printf 'test-policy=book-no-test-suite\n' > "$section4_test_results/status.txt"
make exec_prefix=/usr install
make -C man install-man

# Move password data out of the public user and group databases. Chapter 7
# established the named accounts and group 999 (users); preserve these
# identities for the rest of the build. In particular, GCC still needs tester.
# The managed target has a fresh root placeholder and no shadow databases at
# this boundary. Check these conditions without printing any password fields.
[[ ! -e /etc/shadow && ! -L /etc/shadow && ! -e /etc/gshadow && ! -L /etc/gshadow ]] ||
    step_fail 'Unexpected pre-existing shadow databases in this build.'
awk -F: '$1 == "root" { if ($2 == "x" && $3 == 0) found = 1 } END { exit !found }' /etc/passwd ||
    step_fail 'Expected the initial locked root account placeholder.'
pwconv
grpconv

# Establish the default useradd group and empty subordinate-ID databases.
mkdir -p /etc/default
useradd -D --gid 999
touch /etc/sub{u,g}id

# LFS section 8.30.3 sets an interactive root password. The current target
# runs only as a controlled chroot, so defer password selection to a future
# login-enabled configuration. Keep root explicitly locked with passwd -l;
# this adds the lock marker to the original placeholder without provisioning
# a password. Verify the lock and database modes without exposing the fields.
passwd -l root
awk -F: '$1 == "root" { if ($2 ~ /^!/) locked = 1 } END { exit !locked }' /etc/shadow ||
    step_fail 'Root account is not locked.'
for database in /etc/shadow /etc/gshadow; do
    [[ -f $database && ! -L $database && $(stat -c '%a:%u:%g' -- "$database") == 400:0:0 ]] ||
        step_fail "Unexpected protected account database metadata: $database"
done
printf 'root-password-policy=locked-deferred\ndecision=accepted\n' >> "$section4_test_results/status.txt"
