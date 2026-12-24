#!/bin/bash
# LFS 13.1-systemd, section 8.12 — Readline-8.3.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/readline.html

# Prevent installation from renaming an existing library to a .old file,
# which can confuse ldconfig. sed -i modifies the files in place; d deletes
# a matching line and c: replaces a matching line with the no-op shell
# command ':'.
sed -i '/MV.*old/d' Makefile.in
sed -i '/{OLDSUFF}/c:' support/shlib-install

# Remove the embedded library search path. Our shared libraries are in the
# dynamic loader's standard search location and need no hardcoded rpath.
sed -i 's/-Wl,-rpath,[^ ]*//' support/shobj-conf

# Apply the book's fix for Readline 8.3 input handling. The a and i commands
# append after line 270 and insert before line 288 of the original file.
# -i.orig retains the unmodified source beside the edited input.c.
sed -e '270a\
         else\
           chars_avail = 1;'      \
    -e '288i\   result = -1;' \
    -i.orig input.c

# Use shared libraries and the installed wide-character Ncurses library
# for terminal capabilities. --with-curses also describes that dependency
# in readline.pc, which later tools can query through Pkgconf.
./configure --prefix=/usr    \
            --disable-static \
            --with-curses    \
            --docdir=/usr/share/doc/readline-8.3
make SHLIB_LIBS="-lncursesw"

# Readline has no upstream test suite at this release. Record this fact so
# the attempt's reports distinguish it from packages with completed suites.
printf '%s\n' 'test-suite=not-provided' > "$section4_test_results/status.txt"
make install

# Install the book's optional formatted documentation for this learning
# milestone. Brace expansion selects all four formats in the pinned archive.
install -v -m644 doc/*.{ps,pdf,html,dvi} /usr/share/doc/readline-8.3
