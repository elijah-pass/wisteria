#!/bin/bash
# LFS 13.1-systemd, section 8.33 — Ncurses-6.6.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/ncurses.html

# Build the final, native wide-character terminal library and C++ bindings.
# The normal and separate debug library variants are omitted by the book.
# Generate pkg-config descriptors so later packages can discover the ABI.
./configure --prefix=/usr           \
            --mandir=/usr/share/man \
            --with-shared           \
            --without-debug         \
            --without-normal        \
            --with-cxx-shared       \
            --enable-pc-files       \
            --with-pkg-config-libdir=/usr/lib/pkgconfig
make

# The temporary shell may have mapped the old libncursesw.so.6.6 file.
# Installing directly could overwrite its mapped bytes and crash the shell.
# DESTDIR installs first into an isolated directory without altering paths
# compiled into the library. cp --remove-destination removes the old file
# before creating its replacement, leaving existing mappings intact.
[[ $PWD == "$source_path" && $(pwd -P) == "$source_path" &&
    ! -e dest && ! -L dest ]] || step_fail 'Unexpected Ncurses staging directory.'
make DESTDIR="$PWD/dest" install
[[ -d dest/usr && ! -L dest && ! -L dest/usr &&
    $(readlink -e -- dest/usr) == "$source_path/dest/usr" &&
    $(find -P dest -mindepth 1 -maxdepth 1 -printf '%f\n') == usr &&
    -f dest/usr/include/curses.h && ! -L dest/usr/include/curses.h &&
    $(readlink -e -- dest/usr/include/curses.h) == "$source_path/dest/usr/include/curses.h" ]] ||
    step_fail 'Unexpected staged Ncurses installation.'
# Make the installed curses.h expose the wide-character ABI even for
# applications that omit the relevant feature-test macro.
sed -e 's/^#if.*XOPEN.*$/#if 1/' -i dest/usr/include/curses.h
cp --remove-destination -av -- dest/usr /

# Map traditional linker names and pkg-config names to the wide ABI.
# The conditional legacy ABI 5 installation is unnecessary for this
# source-built milestone. The optional documentation is useful for study.
for lib in ncurses form panel menu; do
    ln -sfv "lib${lib}w.so" "/usr/lib/lib${lib}.so"
    ln -sfv "${lib}w.pc" "/usr/lib/pkgconfig/${lib}.pc"
done
ln -sfv libncursesw.so /usr/lib/libcurses.so
cp -v -R doc -T /usr/share/doc/ncurses-6.6

# Upstream test/ contains terminal demonstrations to run after install,
# including interactive programs. Preserve its README and record that
# this unattended chroot uses fresh native ABI and terminfo checks instead.
cp -- test/README "$section4_test_results/test-README.txt"
printf '%s\n' 'test-suite=post-install-terminal-demonstrations' \
    'decision=deferred-to-interactive-session' \
    'native-check=wide-character-ABI-and-terminfo' > "$section4_test_results/status.txt"
