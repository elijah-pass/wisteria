#!/bin/bash
# LFS 13.1-systemd, section 3.1: obtain the release's source archives and patches.
# The root preparation script validates the workspace and serializes preparation
# before calling this script. -e exits on unhandled errors, -u rejects unset
# variables, and pipefail preserves errors from any part of a pipeline.
set -euo pipefail

export PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C
umask 022

fail() {
    printf 'Prepare sources: %s\n' "$*" >&2
    exit 1
}

[[ $# == 3 || $# == 4 ]] || fail 'Usage: prepare-sources.sh PROFILE_DIR CACHE_DIR TARGET_SOURCES [--check-only]'
[[ $EUID == 0 && ${WSL_DISTRO_NAME:-} == WisteriaBuild ]] ||
    fail 'Run source preparation as root in WisteriaBuild.'

profile_dir=$1
cache_dir=$2
target_sources=$3
check_only=false
if [[ $# == 4 ]]; then
    [[ $4 == --check-only ]] || fail "Unexpected option: $4"
    check_only=true
fi

# Require the caller's absolute, canonical workspace paths. The stat format
# reports numeric owner, group, and octal permission mode. Sources is writable
# by lfs for unpacking packages, with the sticky bit protecting root's archives.
# The fixed layout checks also constrain direct calls to this helper.
target_pattern='^/var/lib/wisteria/builds/[A-Za-z0-9][A-Za-z0-9_-]{0,63}/rootfs/sources$'
[[ $profile_dir == /* && -d $profile_dir ]] || fail "Invalid profile directory: $profile_dir"
[[ $cache_dir == /var/lib/wisteria/cache/lfs-13.1-systemd && -d $cache_dir &&
    $(realpath -e -- "$cache_dir") == "$cache_dir" &&
    $(stat -c '%u:%g:%a' -- "$cache_dir") == 0:0:755 ]] || fail "Invalid cache directory: $cache_dir"
[[ $target_sources =~ $target_pattern && -d $target_sources &&
    $(realpath -e -- "$target_sources") == "$target_sources" &&
    $(stat -c '%u:%g:%a' -- "$target_sources") == 0:0:1777 ]] ||
    fail "Invalid sources directory: $target_sources"

# Target files will be placed using an atomic rename from the cache. Both
# locations must be on the same Linux filesystem for that rename to be atomic.
[[ $(stat -c '%d' -- "$cache_dir") == "$(stat -c '%d' -- "$target_sources")" ]] ||
    fail 'The cache and sources directories must share a filesystem.'

# Read both committed lists before making changes. mapfile -t reads each line
# as an array element and removes the trailing newline. The two maps below
# use the archive filename as a key, independently of each list's order.
mapfile -t urls < "$profile_dir/wget-list-systemd"
mapfile -t checksum_lines < "$profile_dir/md5sums"
[[ ${#urls[@]} == 94 && ${#checksum_lines[@]} == 94 ]] ||
    fail 'Expected 94 download URLs and 94 MD5 entries for LFS 13.1-systemd.'

declare -A expected_sums=() download_urls=()
checksum_pattern='^([0-9a-f]{32})  ([A-Za-z0-9][A-Za-z0-9._+-]*)$'
url_pattern='^https://[^[:space:]]+/([A-Za-z0-9][A-Za-z0-9._+-]*)$'
filename_pattern='^[A-Za-z0-9][A-Za-z0-9._+-]*$'

# Bash's =~ operator checks a regular expression. BASH_REMATCH holds the
# captured checksum and filename, and ${map[$key]+x} tests for an existing key.
for line in "${checksum_lines[@]}"; do
    [[ $line =~ $checksum_pattern ]] || fail "Invalid MD5 entry: $line"
    checksum=${BASH_REMATCH[1]}
    filename=${BASH_REMATCH[2]}
    [[ $filename != md5sums && -z ${expected_sums[$filename]+x} ]] ||
        fail "Duplicate or reserved checksum filename: $filename"
    expected_sums[$filename]=$checksum
done

for url in "${urls[@]}"; do
    [[ $url =~ $url_pattern ]] || fail "Invalid download URL: $url"
    filename=${BASH_REMATCH[1]}
    [[ -n ${expected_sums[$filename]+x} && -z ${download_urls[$filename]+x} ]] ||
        fail "Download URL has a missing or duplicate checksum: $filename"
    download_urls[$filename]=$url
done

# -L catches even dangling symlinks, which -e alone would treat as missing.
exists() {
    [[ -e $1 || -L $1 ]]
}

verify_checksum() {
    local path=$1 expected=$2 actual
    actual=$(md5sum -- "$path") || fail "Could not compute MD5: $path"
    # %% removes everything from the first space, leaving the digest.
    actual=${actual%% *}
    [[ $actual == "$expected" ]] || fail "MD5 mismatch: $path (expected $expected, got $actual)"
}

# Keep one independent regular file per location. In addition to root ownership
# and mode 0644, the link count must be one so a build has its own archive copy.
check_archive() {
    local path=$1 filename=$2
    [[ -f $path && ! -L $path && $(stat -c '%u:%g:%a:%h' -- "$path") == 0:0:644:1 ]] ||
        fail "Unexpected archive type, owner, mode, or link count: $path"
    verify_checksum "$path" "${expected_sums[$filename]}"
}

check_checksum_list() {
    local path=$1
    [[ -f $path && ! -L $path && $(stat -c '%u:%g:%a:%h' -- "$path") == 0:0:644:1 ]] ||
        fail "Unexpected checksum list type, owner, mode, or link count: $path"
    # Process substitution exposes the already parsed, pinned list as a file
    # for cmp. Compare the entire contents, including the final newline.
    cmp -s -- "$path" <(printf '%s\n' "${checksum_lines[@]}") || fail "Checksum list changed: $path"
}

# Reserve two staging filenames inside the root-owned cache. An interrupted
# request can leave either of these files behind, but never a partially copied
# archive under its final name. Reject unfamiliar files instead of deleting them.
download_stage=$cache_dir/.wisteria-download
copy_stage=$cache_dir/.wisteria-copy
build_uid=$(id -u lfs)
build_gid=$(id -g lfs)

check_staging_file() {
    local path=$1 ownership
    [[ -f $path && ! -L $path && $(stat -c '%h' -- "$path") == 1 ]] ||
        fail "Unexpected staging path: $path"
    ownership=$(stat -c '%u:%g' -- "$path")
    [[ $ownership == 0:0 || ( $path == "$download_stage" && $ownership == "$build_uid:$build_gid" ) ]] ||
        fail "Unexpected staging owner: $path"

    if [[ $check_only == true ]]; then
        fail "Unfinished staging file in a ready build: $path"
    fi
}

# Inspect every existing entry, including dotfiles. nullglob expands a glob
# with no matches to zero words; dotglob includes hidden entries in the glob.
# This pass detects drift before any download or copy changes the workspace.
shopt -s nullglob dotglob
for path in "$cache_dir"/*; do
    if [[ $path == "$download_stage" || $path == "$copy_stage" ]]; then
        check_staging_file "$path"
        continue
    fi
    filename=${path##*/}
    [[ $filename =~ $filename_pattern && -n ${expected_sums[$filename]+x} ]] ||
        fail "Unexpected cache entry: $path"
    check_archive "$path" "$filename"
done

for path in "$target_sources"/*; do
    filename=${path##*/}
    if [[ $filename == md5sums ]]; then
        check_checksum_list "$path"
        continue
    fi
    [[ $filename =~ $filename_pattern && -n ${expected_sums[$filename]+x} ]] ||
        fail "Unexpected sources entry: $path"
    check_archive "$path" "$filename"
done

# Check-only mode is used for a completed preparation. Every entry has already
# been verified above, so now require the complete sets without changing them.
if [[ $check_only == true ]]; then
    for url in "${urls[@]}"; do
        filename=${url##*/}
        [[ -f $cache_dir/$filename ]] || fail "Missing cached archive: $filename"
        [[ -f $target_sources/$filename ]] || fail "Missing source archive: $filename"
    done
    [[ -f $target_sources/md5sums ]] || fail 'Missing target checksum list.'
    printf '%s\n' 'Verified all 94 cached and target source files.'
    exit 0
fi

# Only the two validated temporary paths may be removed. An EXIT trap clears
# them on normal failures; if a stopped process leaves files behind, a rerun
# discards those incomplete transfers and reuses all completed cache entries.
cleanup() {
    rm -f -- "$download_stage" "$copy_stage"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
if exists "$download_stage" || exists "$copy_stage"; then
    printf '%s\n' 'Discarding incomplete staging files from a previous preparation.'
    cleanup
fi

# Publish a root-owned staging file with its final read-only-for-lfs mode.
# -T interprets the destination as the exact filename. --no-clobber avoids
# replacing an existing file, and the staging file must disappear on success.
publish_copy() {
    local destination=$1
    chmod 0644 -- "$copy_stage"
    mv --no-clobber -T -- "$copy_stage" "$destination"
    if exists "$copy_stage"; then
        fail "Destination appeared during preparation: $destination"
    fi
}

# Download only missing archives, as lfs. The precreated staging file gives
# lfs permission to write bytes, while the root-owned cache prevents renaming
# or replacing it. --no-config avoids per-user wget settings, --no-hsts avoids
# writing wget state in lfs's home, and -O writes exactly the requested path.
download_archive() {
    local filename=$1 url=$2
    printf 'Downloading %s\n' "$filename"
    install -o lfs -g lfs -m 0600 -- /dev/null "$download_stage"
    if ! runuser -u lfs -- wget --no-config --no-hsts --no-verbose --timeout=30 --tries=3 \
        --output-document="$download_stage" -- "$url"; then
        fail "Download failed for $filename from $url"
    fi

    # Copy into a root-only file before checking the bytes, so a file that lfs
    # wrote never becomes a trusted cache entry merely through a rename.
    install -o root -g root -m 0600 -- "$download_stage" "$copy_stage"
    verify_checksum "$copy_stage" "${expected_sums[$filename]}"
    publish_copy "$cache_dir/$filename"
    rm -f -- "$download_stage"
}

# Complete the cache in book order. Existing files were verified above, so
# they can be reused with no network access. Copy each archive independently
# into the target instead of sharing its inode with another build or the cache.
for url in "${urls[@]}"; do
    filename=${url##*/}
    if ! exists "$cache_dir/$filename"; then
        download_archive "$filename" "$url"
    else
        printf 'Reusing verified cache file %s\n' "$filename"
    fi

    if ! exists "$target_sources/$filename"; then
        install -o root -g root -m 0600 -- "$cache_dir/$filename" "$copy_stage"
        verify_checksum "$copy_stage" "${expected_sums[$filename]}"
        publish_copy "$target_sources/$filename"
    else
        check_archive "$target_sources/$filename" "$filename"
    fi
done

# LFS puts its checksum list beside the target sources. Write the validated
# contents from memory, then verify all 94 target inputs using the book's list.
if ! exists "$target_sources/md5sums"; then
    install -o root -g root -m 0600 -- /dev/null "$copy_stage"
    printf '%s\n' "${checksum_lines[@]}" > "$copy_stage"
    publish_copy "$target_sources/md5sums"
fi
check_checksum_list "$target_sources/md5sums"

(
    cd -- "$target_sources"
    md5sum --check --strict md5sums
)
printf '%s\n' 'Verified all 94 cached and target source files.'
