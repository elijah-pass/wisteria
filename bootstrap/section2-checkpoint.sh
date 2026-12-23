#!/bin/bash
# Sourced by the Section 2 or Section 3 runner after it acquires the
# workspace lock. The runner supplies build_dir and LFS and keeps the
# active step in its own receipt. A checkpoint is a full, uncompressed
# archive of rootfs, including its independent copy of the verified sources.

# Use the same recovery procedure at both stages, with distinct archive
# and restore directory names. Validate the section before constructing
# paths and make it read-only so no later operation can redirect cleanup.
checkpoint_section=${checkpoint_section:-section2}
case $checkpoint_section in
    section2|section3) ;;
    *) printf 'Invalid checkpoint section: %s\n' "$checkpoint_section" >&2; exit 1 ;;
esac
readonly checkpoint_section

checkpoint_fail() {
    printf 'Section %s checkpoint: %s\n' "${checkpoint_section#section}" "$*" >&2
    exit 1
}

checkpoint_exists() {
    # Include dangling symbolic links so validation catches them too.
    [[ -e $1 || -L $1 ]]
}

checkpoint_require_directory() {
    local path=$1 expected_mode=$2
    # realpath -e resolves existing path components. Requiring the exact
    # requested path rejects any symbolic link in its ancestry. GNU stat
    # then checks the mode and numeric owner and group without following links.
    [[ -d $path && ! -L $path && $(realpath -e -- "$path") == "$path" &&
        $(stat -c '%a:%u:%g' -- "$path") == "$expected_mode:0:0" ]] ||
        checkpoint_fail "Unexpected checkpoint directory: $path."
}

checkpoint_require_file() {
    # A temporary archive and its published copy must be private root-owned
    # files. The hard-link count of one prevents removing or truncating a
    # file that shares its inode with another path.
    [[ -f $1 && ! -L $1 && $(stat -c '%a:%u:%g:%h' -- "$1") == 600:0:0:1 ]] ||
        checkpoint_fail "Unexpected checkpoint file: $1."
}

checkpoint_validate_context() {
    local directory mount_targets target
    [[ $EUID == 0 && ${WSL_DISTRO_NAME:-} == WisteriaBuild ]] ||
        checkpoint_fail 'Checkpoint operations require root inside WisteriaBuild.'
    [[ ${build_dir:-} =~ ^/var/lib/wisteria/builds/[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}$ &&
        ${LFS:-} == "$build_dir/rootfs" ]] ||
        checkpoint_fail 'Invalid named-build checkpoint paths.'
    for directory in /var /var/lib /var/lib/wisteria /var/lib/wisteria/builds "$build_dir"; do
        checkpoint_require_directory "$directory" 755
    done
    [[ $(findmnt -n -o FSTYPE -T "$build_dir") == ext4 ]] ||
        checkpoint_fail 'The checkpoint must be on the guest ext4 filesystem.'

    # A mount can redirect a copy or recursive removal to a different tree.
    # Reject all mounts in the selected build, including the reserved restore
    # paths and bind mounts that happen to use the same device.
    mount_targets=$(findmnt -rn -o TARGET) || checkpoint_fail 'Could not inspect mounts.'
    while IFS= read -r target; do
        case $target in
            /var/lib/wisteria|/var/lib/wisteria/builds|"$build_dir"|"$build_dir/"*)
                checkpoint_fail "Unexpected mount in checkpoint workspace: $target" ;;
        esac
    done <<< "$mount_targets"
}

checkpoint_require_staging() {
    local path=$1
    # Staging begins with mode 0700 and tar restores the archived root
    # directory's mode 0755 at the end. An interrupted extraction can leave
    # either mode, but must still be a real, root-owned directory.
    case $(stat -c '%a' -- "$path") in
        700) checkpoint_require_directory "$path" 700 ;;
        755) checkpoint_require_directory "$path" 755 ;;
        *) checkpoint_fail "Unexpected restore staging directory: $path." ;;
    esac
}

checkpoint_remove_tree() {
    local path=$1
    # Recursion is only permitted for these two exact sibling directories,
    # after validating the parent, the directory itself, and its mounts.
    checkpoint_validate_context
    case $path in
        "$build_dir/.${checkpoint_section}-restore") checkpoint_require_staging "$path" ;;
        "$build_dir/.${checkpoint_section}-dirty") checkpoint_require_directory "$path" 755 ;;
        *) checkpoint_fail "Refusing recursive checkpoint cleanup of $path." ;;
    esac
    # rm removes symbolic links as links. --one-file-system and
    # --preserve-root=all provide additional protection against crossing mounts.
    rm -rf --one-file-system --preserve-root=all -- "$path" ||
        checkpoint_fail "Could not remove checkpoint work directory $path."
}

checkpoint_digest() {
    local digest
    digest=$(sha256sum < "$1") || checkpoint_fail "Could not hash $1."
    # sha256sum prints the hash followed by the input name (- for stdin).
    # Strip that suffix and verify the 64 hexadecimal characters.
    digest=${digest%% *}
    [[ $digest =~ ^[0-9a-f]{64}$ ]] || checkpoint_fail 'Invalid checkpoint digest.'
    printf '%s\n' "$digest"
}

checkpoint_create() {
    local archive=$build_dir/${checkpoint_section}-checkpoint.tar
    local temporary=$build_dir/.${checkpoint_section}-checkpoint.tar.tmp
    local digest path
    checkpoint_validate_context
    checkpoint_require_directory "$LFS" 755
    for path in "$archive" "$temporary" "$build_dir/.${checkpoint_section}-restore" "$build_dir/.${checkpoint_section}-dirty"; do
        if checkpoint_exists "$path"; then
            checkpoint_fail "Clear the inactive checkpoint before creating another: $path."
        fi
    done

    printf 'Saving a pre-step checkpoint of %s\n' "$LFS" >&2
    # Archive relative paths from the rootfs directory, including sources.
    # POSIX (pax) headers preserve high-resolution modification times;
    # --numeric-owner records numeric identities and --acls/--xattrs include
    # access-control lists and extended attributes. GNU tar preserves
    # symbolic and hard links by default; --sparse avoids filling file holes.
    # Ignore TAR_OPTIONS so an inherited setting cannot change these rules.
    if ! (umask 077; env -u TAR_OPTIONS tar --create --format=posix --numeric-owner \
        --acls --xattrs --xattrs-include='*' --sparse --one-file-system \
        --file "$temporary" --directory "$LFS" . >&2); then
        checkpoint_fail 'Archive creation failed. The target has not been replaced.'
    fi
    checkpoint_require_file "$temporary"
    checkpoint_validate_context
    digest=$(checkpoint_digest "$temporary") || checkpoint_fail 'Could not fingerprint checkpoint.'

    # Flush the completed archive before moving it to its final name. Both
    # paths are siblings on ext4, so mv -T performs a rename of the exact
    # file, and sync -f also flushes the containing filesystem's metadata.
    sync -- "$temporary" || checkpoint_fail 'Could not flush checkpoint archive.'
    mv -T -- "$temporary" "$archive" || checkpoint_fail 'Could not publish checkpoint archive.'
    sync -f -- "$build_dir" || checkpoint_fail 'Could not flush published checkpoint.'
    checkpoint_require_file "$archive"
    # Keep stdout reserved for the caller's active-step receipt fingerprint.
    printf '%s\n' "$digest"
}

checkpoint_restore() {
    local archive=$build_dir/${checkpoint_section}-checkpoint.tar
    local temporary=$build_dir/.${checkpoint_section}-checkpoint.tar.tmp
    local staging=$build_dir/.${checkpoint_section}-restore
    local dirty=$build_dir/.${checkpoint_section}-dirty
    local expected_digest=${1:-} actual_digest
    [[ $# == 1 && $expected_digest =~ ^[0-9a-f]{64}$ ]] ||
        checkpoint_fail 'A valid active-step checkpoint digest is required for restoration.'
    checkpoint_validate_context
    checkpoint_require_file "$archive"
    if checkpoint_exists "$temporary"; then
        checkpoint_fail 'Unexpected unpublished archive next to the active checkpoint.'
    fi
    actual_digest=$(checkpoint_digest "$archive") || checkpoint_fail 'Could not fingerprint checkpoint.'
    [[ $actual_digest == "$expected_digest" ]] || checkpoint_fail 'Checkpoint digest differs from the active-step receipt.'

    # A prior restore may have stopped between the two directory renames.
    # Validate both possible rootfs paths before doing any cleanup. At least
    # one of them should still exist while the active checkpoint is retained.
    if checkpoint_exists "$LFS"; then
        checkpoint_require_directory "$LFS" 755
    elif ! checkpoint_exists "$dirty"; then
        checkpoint_fail 'Both the target and its displaced restore tree are missing.'
    fi
    if checkpoint_exists "$dirty"; then
        checkpoint_require_directory "$dirty" 755
    fi
    if checkpoint_exists "$staging"; then
        checkpoint_remove_tree "$staging"
    fi

    printf 'Restoring the pre-step checkpoint into a clean sibling directory.\n' >&2
    mkdir -m 0700 -- "$staging" || checkpoint_fail 'Could not create restore staging directory.'
    checkpoint_require_directory "$staging" 700
    # Extract into the fresh sibling tree so an interrupted extraction cannot
    # mix obsolete target files with the archive. Restore recorded numeric
    # ownership, exact modes, ACLs, all recorded xattr namespaces, and mtimes.
    # Delay directory metadata until extraction completes to preserve their
    # archived timestamps and modes after creating the children.
    if ! env -u TAR_OPTIONS tar --extract --file "$archive" --directory "$staging" \
        --numeric-owner --same-owner --same-permissions --delay-directory-restore \
        --acls --xattrs --xattrs-include='*' >&2; then
        checkpoint_fail 'Checkpoint extraction failed. The archive remains available for another attempt.'
    fi
    checkpoint_validate_context
    checkpoint_require_directory "$staging" 755
    sync -f -- "$staging" || checkpoint_fail 'Could not flush restored files.'

    # Keep the failed rootfs as a sibling until its replacement is installed.
    # If a previous retry installed a restored rootfs but stopped before
    # cleanup, remove the older displaced tree only after a fresh restore has
    # completed. The checkpoint remains intact throughout both renames.
    if checkpoint_exists "$LFS"; then
        checkpoint_require_directory "$LFS" 755
        if checkpoint_exists "$dirty"; then
            checkpoint_remove_tree "$dirty"
        fi
        mv -T -- "$LFS" "$dirty" || checkpoint_fail 'Could not displace the interrupted target.'
    fi
    checkpoint_require_directory "$dirty" 755
    checkpoint_require_directory "$staging" 755
    mv -T -- "$staging" "$LFS" || checkpoint_fail 'Could not install the restored rootfs at its original path.'
    checkpoint_validate_context
    checkpoint_require_directory "$LFS" 755
    # Flush the replacement before deleting the displaced tree. If cleanup
    # itself is interrupted, the active receipt still points at the complete
    # archive and the same restore procedure can be safely repeated.
    sync -f -- "$build_dir" || checkpoint_fail 'Could not flush the restored rootfs rename.'
    checkpoint_remove_tree "$dirty"
    sync -f -- "$build_dir" || checkpoint_fail 'Could not flush restore cleanup.'
    printf 'Checkpoint restoration complete at %s.\n' "$LFS" >&2
}

checkpoint_discard() {
    local archive=$build_dir/${checkpoint_section}-checkpoint.tar
    local temporary=$build_dir/.${checkpoint_section}-checkpoint.tar.tmp
    local path
    checkpoint_validate_context
    checkpoint_require_directory "$LFS" 755
    # The runner only calls discard with an inactive step. A restore must
    # have finished cleaning its staging trees before the receipt is inactive.
    for path in "$build_dir/.${checkpoint_section}-restore" "$build_dir/.${checkpoint_section}-dirty"; do
        if checkpoint_exists "$path"; then
            checkpoint_fail "Unexpected restore remnant beside an inactive step: $path."
        fi
    done
    # Validate both files before removing either. The intermediate file can
    # be an incomplete tar when checkpoint creation itself was interrupted.
    for path in "$archive" "$temporary"; do
        if checkpoint_exists "$path"; then
            checkpoint_require_file "$path"
        fi
    done
    if checkpoint_exists "$archive" || checkpoint_exists "$temporary"; then
        rm -f -- "$archive" "$temporary" || checkpoint_fail 'Could not discard inactive checkpoint.'
        sync -f -- "$build_dir" || checkpoint_fail 'Could not flush checkpoint cleanup.'
    fi
}
