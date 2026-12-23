#!/bin/bash
# LFS 13.1-systemd, section 6.2 — M4-1.4.21.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter06/m4.html

# Tell gnulib-based configure scripts that Glibc 2.44 provides these
# functions. CONFIG_SITE points to this file, so later packages see the
# same cached answers when they cannot run a target executable to test them.
cat > "$LFS/usr/share/config.site" <<'EOF'
ac_cv_func_posix_spawn_file_actions_addchdir=yes
ac_cv_func_posix_spawn_file_actions_addfchdir=yes
EOF

# Configure for /usr inside the future system. --host selects the target
# tuple and config.guess identifies the current build machine.
./configure --prefix=/usr \
    --host="$LFS_TGT" \
    --build="$(build-aux/config.guess)"

make
# DESTDIR prepends the target root to the configured installation paths.
make DESTDIR="$LFS" install
