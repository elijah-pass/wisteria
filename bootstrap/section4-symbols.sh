#!/bin/bash
# LFS 13.1-systemd §§8.83–8.85. Wisteria skips the optional stripping
# pass. Compare the installed binary inventory before and after cleanup.
# This helper runs on the Debian host with the named build locked.
[[ ${BASH_SOURCE[0]} != "$0" && ${checkpoint_section:-} == section4 ]] || {
    printf '%s\n' 'Source the symbol checks from the Section 4 runner.' >&2
    exit 1
}

section4_symbol_digest() {
    local directory path sections
    [[ $# == 0 ]] || fail 'The Section 4 symbol inventory takes no arguments.'
    checkpoint_validate_context
    for directory in "$LFS" "$LFS/usr" "$LFS"/usr/{bin,sbin,lib,libexec}; do
        checkpoint_require_directory "$directory" 755
    done

    # Check actual sections in representative binaries. The symbol table
    # holds names, while the two DWARF sections describe declarations and
    # source lines. Use the host readelf, never the target's executables.
    # Some upstream installers strip their own tools, so retain every
    # binary as installed instead of requiring debug data in all of them.
    for path in "$LFS/usr/bin/gcc" "$LFS/usr/lib/libc.so.6" \
                "$LFS/usr/lib/libstdc++.so.6.0.36" "$LFS/usr/lib/libpython3.14.so.1.0" \
                "$LFS/usr/lib/libsystemd.so.0.44.0"; do
        [[ -f $path && ! -L $path && $(stat -c '%u:%g' -- "$path") == 0:0 ]] ||
            fail "Unexpected installed binary: $path"
        sections=$(/usr/bin/readelf -W -S -- "$path") || fail "Could not inspect ELF sections: $path"
        [[ $sections =~ [[:space:]]\.debug_info[[:space:]] &&
            $sections =~ [[:space:]]\.debug_line[[:space:]] &&
            $sections =~ [[:space:]]\.symtab[[:space:]] ]] ||
            fail "Missing debugging sections or symbol table: $path"
    done

    # Python is already a host prerequisite. -I ignores the caller's
    # Python environment and -B prevents bytecode writes. Inspect file
    # signatures rather than relying on extensions or executable bits.
    # stdout is reserved for the digest that the runner records.
    /usr/bin/python3 -I -B - "$LFS/usr" <<'PY' || fail 'Could not fingerprint the installed binary inventory.'
import hashlib
import os
import stat
import sys

usr = os.fsencode(sys.argv[1])
cross_prefix = b"x86_64-lfs-linux-gnu"
records = []

def on_error(error):
    raise error

for name in (b"bin", b"sbin", b"lib", b"libexec"):
    # Walk physical directories and open files relative to their parent
    # descriptors. Prune only the obsolete names that §8.85 removes.
    for directory, dirs, files, fd in os.fwalk(
        os.path.join(usr, name), follow_symlinks=False, onerror=on_error
    ):
        dirs[:] = [part for part in dirs if not part.startswith(cross_prefix)]
        for filename in files:
            if filename.startswith(cross_prefix):
                continue
            info = os.stat(filename, dir_fd=fd, follow_symlinks=False)
            if not stat.S_ISREG(info.st_mode):
                continue
            file_fd = os.open(filename, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK, dir_fd=fd)
            with os.fdopen(file_fd, "rb") as stream:
                header = stream.read(8)
                if not header.startswith(b"\x7fELF") and header not in (b"!<arch>\n", b"!<thin>\n"):
                    continue
                stream.seek(0)
                relative = os.path.relpath(os.path.join(directory, filename), usr)
                records.append((relative, hashlib.file_digest(stream, "sha256").digest()))

# Use target-relative byte paths and fixed-width hashes. A NUL separates
# the path from its hash even if a filename contains a newline. Sorting
# makes the result independent of directory enumeration and locale.
inventory = hashlib.sha256()
for relative, content in sorted(records):
    inventory.update(relative + b"\0" + content)
if not records:
    sys.exit("No installed ELF objects or archives found.")
print(inventory.hexdigest())
PY
}
