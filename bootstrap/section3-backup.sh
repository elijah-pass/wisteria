#!/bin/bash
# Sourced by the Section 3 finalization runner once the cleanup receipt has
# been committed and its rolling checkpoint discarded. The permanent backup
# captures the cleaned, unmounted temporary system for later Chapter 8 work.
# The caller holds the workspace flock for the entire operation.

backup_validate_context() {
    local path
    checkpoint_validate_context
    checkpoint_require_directory "$LFS" 755
    [[ ${checkpoint_section:-} == section3 ]] || fail 'Expected a Section 3 backup context.'

    # The cleanup operation and all chroot children must have finished. The
    # checkpoint context rejects mounts, while these checks reject any active
    # rolling checkpoint or temporary script/restore trees. The archive is
    # a sibling of rootfs, so it cannot accidentally archive itself.
    for path in "$LFS/.wisteria-step" "$build_dir/section3-checkpoint.tar" \
        "$build_dir/.section3-checkpoint.tar.tmp" "$build_dir/.section3-restore" "$build_dir/.section3-dirty"; do
        if exists "$path"; then
            fail "Unexpected temporary path before verifying the Section 3 backup: $path"
        fi
    done
}

backup_compare() {
    local path=$1 archive_members filesystem_members newline_path
    backup_validate_context
    checkpoint_require_file "$path"

    # xz --test checks the entire compressed stream, including its integrity
    # check. tar's comparison then checks the archived entries against the
    # unmounted target. Clear inherited options so they cannot change either
    # operation. Numeric ownership avoids names being resolved against Debian.
    printf 'Verifying compressed archive integrity: %s\n' "$path" >&2
    env -u XZ_DEFAULTS -u XZ_OPT /usr/bin/xz --test -- "$path" ||
        fail 'Section 3 backup failed the XZ integrity check.'

    # GNU tar --compare detects missing or changed *archived* files, but
    # ignores new filesystem files. Combine it with a complete name-set
    # comparison. Its verbose output lists one member per line; literal
    # quoting prevents spaces, backslashes, etc. being escaped. Check that
    # names contain no newlines so this line-oriented comparison is exact.
    newline_path=$(cd -- "$LFS" && find . -xdev -name $'*\n*' -print -quit) ||
        fail 'Could not inspect target filenames.'
    [[ -z $newline_path ]] || fail 'A target filename contains a newline; cannot compare backup member names.'

    printf 'Comparing archive contents and metadata with %s\n' "$LFS" >&2
    if ! archive_members=$(env -u TAR_OPTIONS -u XZ_DEFAULTS -u XZ_OPT /usr/bin/tar \
        --compare --xz --verbose --quoting-style=literal --numeric-owner --atime-preserve=system \
        --file "$path" --directory "$LFS"); then
        # GNU tar reports some differences in stdout. Show those diagnostic
        # lines without sending the entire verbose file listing to the log.
        printf '%s\n' "$archive_members" | grep -E ': .*differs|: .*does not exist' >&2 || :
        fail 'Section 3 backup differs from the target filesystem.'
    fi
    archive_members=$(printf '%s\n' "$archive_members" | LC_ALL=C sort) ||
        fail 'Could not sort backup member names.'
    # Tar includes a trailing slash on directory entries, including ./.
    # Match that format with find, traversing directory entries physically
    # without following links or crossing to another filesystem.
    filesystem_members=$(cd -- "$LFS" && find . -xdev \
        \( -type d -printf '%p/\n' -o -printf '%p\n' \) | LC_ALL=C sort) ||
        fail 'Could not list target files for backup verification.'
    if [[ $archive_members != "$filesystem_members" ]]; then
        diff -u <(printf '%s\n' "$archive_members") <(printf '%s\n' "$filesystem_members") >&2 || :
        fail 'Section 3 backup member names differ from the target file set.'
    fi
    checkpoint_validate_context
    printf '%s\n' 'Verified XZ integrity, tar comparison, and complete backup member set.' >&2
}

backup_create_or_resume() {
    local archive=$build_dir/section3-ready.tar.xz
    local temporary=$build_dir/.section3-ready.tar.xz.tmp
    local digest
    [[ $# == 0 && ${jobs:-} =~ ^[1-9][0-9]{0,9}$ && $jobs -le 2147483647 ]] ||
        fail 'Expected a resolved job count for the Section 3 backup.'
    backup_validate_context

    if exists "$archive"; then
        # A previous run may have completed the rename and then stopped
        # before publishing its receipt. Validate the existing archive
        # against the still-clean target before adopting it. An invalid final
        # archive must be investigated; this code never overwrites it.
        printf 'Found a published Section 3 backup; validating it for reuse: %s\n' "$archive" >&2
        backup_compare "$archive"
        if exists "$temporary"; then
            checkpoint_require_file "$temporary"
            rm -f -- "$temporary" || fail 'Could not discard obsolete unpublished backup.'
        fi
    else
        if exists "$temporary"; then
            # An interrupted compression can leave an incomplete temporary
            # file. Validate its exact reserved path, ownership, mode, and
            # link count before removing it, then restart from the target.
            checkpoint_require_file "$temporary"
            printf 'Discarding an unpublished Section 3 backup: %s\n' "$temporary" >&2
            rm -f -- "$temporary" || fail 'Could not discard unpublished backup.'
        fi

        printf 'Creating permanent Section 3 backup: %s\n' "$archive" >&2
        # Use the same POSIX pax metadata policy as rolling checkpoints. Tar
        # records numeric owners, modes, symlinks, hardlinks, ACLs, xattrs,
        # sparse holes and high-resolution timestamps. Paths are relative to
        # rootfs, so restoration can occur in a clean sibling directory.
        # -J compresses via xz; fix its preset and integrity check, and pass
        # the selected parallelism as the thread limit. umask 077 ensures a
        # partial archive is private from the moment its file is created.
        if ! (umask 077; env -u TAR_OPTIONS -u XZ_DEFAULTS -u XZ_OPT \
            XZ_OPT="-6 --threads=$jobs --check=crc64" /usr/bin/tar --create --xz \
            --format=posix --numeric-owner --acls --xattrs --xattrs-include='*' \
            --sparse --one-file-system --atime-preserve=system \
            --file "$temporary" --directory "$LFS" . >&2); then
            fail 'Section 3 backup creation failed; the cleaned target is still available.'
        fi
        checkpoint_require_file "$temporary"
        backup_compare "$temporary"

        # Flush the verified archive, then publish it by an atomic rename
        # on ext4. -n refuses to overwrite an existing destination, and -T
        # treats the exact destination as a file even if its type changed.
        # Check that the temporary name disappeared, since mv -n may return
        # success when it skipped an occupied destination.
        sync -- "$temporary" || fail 'Could not flush the verified Section 3 backup.'
        checkpoint_validate_context
        mv -nT -- "$temporary" "$archive" || fail 'Could not publish the Section 3 backup.'
        if exists "$temporary"; then
            fail 'Section 3 backup publication did not move the temporary archive.'
        fi
    fi

    checkpoint_require_file "$archive"
    # Repeat the durability barrier when adopting a previous rename; a
    # crash might have happened before that rename reached stable storage.
    sync -- "$archive" || fail 'Could not flush the published Section 3 backup.'
    sync -f -- "$build_dir" || fail 'Could not flush the backup directory.'
    digest=$(checkpoint_digest "$archive") || fail 'Could not fingerprint the Section 3 backup.'
    # The caller captures stdout as the final backup receipt fingerprint.
    printf 'Permanent Section 3 backup published: %s\n' "$archive" >&2
    printf '%s\n' "$digest"
}

backup_verify() {
    local archive=$build_dir/section3-ready.tar.xz
    local temporary=$build_dir/.section3-ready.tar.xz.tmp
    local expected=${1:-} actual
    [[ $# == 1 && $expected =~ ^[0-9a-f]{64}$ ]] || fail 'Expected a valid Section 3 backup SHA-256.'
    backup_validate_context
    checkpoint_require_file "$archive"
    if exists "$temporary"; then
        fail 'Unexpected unpublished backup beside the ready Section 3 backup.'
    fi
    actual=$(checkpoint_digest "$archive") || fail 'Could not fingerprint the Section 3 backup.'
    [[ $actual == "$expected" ]] || fail 'Section 3 backup SHA-256 differs from its receipt.'
    backup_compare "$archive"
    printf 'Verified permanent Section 3 backup SHA-256: %s\n' "$actual" >&2
}
