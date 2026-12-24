#!/bin/bash
# LFS 13.1-systemd, section 8.52 — Sqlite-3530400 (3.53.4).
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/sqlite.html

# The temporary Python interpreter can extract the separate documentation
# archive. Verify its pinned checksum just as the wrapper did for the
# primary source archive. -e extracts into this package's source tree.
verify_source_input sqlite-doc-3530400.zip
python3 -m zipfile -e ../sqlite-doc-3530400.zip .

# Bash expands the braces to the two full-text search options. Pass the
# feature definitions to the preprocessor without replacing the compiler's
# optimization flags. These enable column metadata, unlock notifications,
# database page statistics and secure deletion by default.
./configure --prefix=/usr    \
            --disable-static \
            --enable-fts{4,5} \
            CPPFLAGS="-D SQLITE_ENABLE_COLUMN_METADATA=1 \
                      -D SQLITE_ENABLE_UNLOCK_NOTIFY=1   \
                      -D SQLITE_ENABLE_DBSTAT_VTAB=1     \
                      -D SQLITE_SECURE_DELETE=1"

# The shared library lives in the standard loader path. Override the
# make variable to avoid embedding a redundant runtime search directory.
make LDFLAGS.rpath=""

# The autoconf archive has no test suite. The fresh verifier exercises
# the installed CLI, shared library and both full-text search versions.
printf '%s\n' 'test-suite=unavailable-in-autoconf-archive' \
    'native-check=sqlite3-and-shared-library' > "$section4_test_results/status.txt"
make install

# Include the book's optional documentation. -T treats the destination
# as the exact directory name, preventing an extra nested source directory.
cp -v -R sqlite-doc-3530400 -T /usr/share/doc/sqlite-3.53.4
