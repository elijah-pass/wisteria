#!/bin/bash
# This script is sourced by run-as-lfs.sh inside the clean Section 4.4
# environment. Sourcing preserves its disabled command hashing and umask.
# Stop at any failed package command, unset variable, or failed pipeline.
set -euo pipefail

step_fail() {
    printf 'Build step: %s\n' "$*" >&2
    exit 1
}

# The root runner selects an explicit recipe, archive, and expected top-level
# extracted directory from the pinned profile. None may specify arbitrary
# source destinations. A build step must run as the unprivileged lfs account.
[[ $# == 4 ]] || step_fail 'Usage: source run-build-step.sh STEP_ID ARCHIVE SOURCE_DIR RECIPE'
step_id=$1
archive=$2
source_dir=$3
recipe=$4
[[ $EUID != 0 && $(/usr/bin/id -un) == lfs ]] || step_fail 'Expected the unprivileged lfs user.'
[[ ${LFS:-} =~ ^/var/lib/wisteria/builds/[A-Za-z0-9][A-Za-z0-9_-]{0,63}/rootfs$ &&
    ${LFS_TGT:-} == x86_64-lfs-linux-gnu && $(umask) == 0022 && $- != *h* ]] ||
    step_fail 'The clean LFS build environment is missing.'
[[ $step_id =~ ^0[56]-[0-9]{2}-[a-z0-9][a-z0-9+-]*$ &&
    $archive =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ && $source_dir =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]] ||
    step_fail 'Invalid build step or package filename.'
[[ $recipe == /* && -f $recipe ]] || step_fail "Recipe does not exist: $recipe"

sources=$LFS/sources
source_path=$sources/$source_dir
# Retain the validated cleanup destinations when sourcing the recipe below.
# The recipe can enter other directories, but cannot change these variables.
readonly sources source_path
[[ -d $sources && ! -L $sources && $(/usr/bin/readlink -e -- "$sources") == "$sources" ]] ||
    step_fail 'Expected the managed sources directory.'
cd -- "$sources"

# Confirm this archive still matches the target's pinned checksum list.
# The full set of archives and patches was verified by the root runner at
# the start of Section 2. A single exact checksum entry is selected here
# using the filename field (awk's $2), then passed to md5sum on stdin.
[[ -f $archive && ! -L $archive && -f md5sums && ! -L md5sums ]] ||
    step_fail "Missing release input: $archive or md5sums"
checksum_line=$(/usr/bin/awk -v filename="$archive" '$2 == filename { print }' md5sums)
checksum_pattern='^[0-9a-f]{32}  [A-Za-z0-9][A-Za-z0-9._+-]*$'
[[ $checksum_line =~ $checksum_pattern ]] ||
    step_fail "Expected one pinned checksum for $archive."
printf '%s\n' "$checksum_line" | /usr/bin/md5sum --check --strict

# The General Compilation Instructions require extracting a fresh source tree
# for every build operation, even when the same package is used again. tar -xf
# extracts the archive and recognizes its compression format automatically.
# An unexpected existing directory indicates that the runner has not restored
# a clean package boundary; never compile over it or guess what to remove.
[[ ! -e $source_path && ! -L $source_path ]] || step_fail "Source tree already exists: $source_path"
printf 'Step: %s\nSource archive: %s\nRecipe: %s\nMAKEFLAGS: %s\n' \
    "$step_id" "$archive" "$recipe" "$MAKEFLAGS"
/usr/bin/tar -xf "$archive"
[[ -d $source_path && ! -L $source_path && $(/usr/bin/readlink -e -- "$source_path") == "$source_path" ]] ||
    step_fail "Archive did not produce the expected source directory: $source_path"
cd -- "$source_path"

# Each recipe contains the package-specific commands from its LFS subsection.
# source runs those commands in the current Bash environment. The recipe may
# enter an out-of-tree build directory and leave us there on completion.
source "$recipe"

# Only successful recipes reach cleanup. Return to the source directory by
# absolute path and remove exactly the extracted tree, including its build
# directories. A failed recipe leaves that tree and the log for inspection;
# the root runner restores the prior checkpoint before retrying it.
cd -- "$sources"
[[ -d $source_path && ! -L $source_path && $(/usr/bin/readlink -e -- "$source_path") == "$source_path" ]] ||
    step_fail "Unexpected source tree during cleanup: $source_path"
/usr/bin/rm -rf --one-file-system -- "$source_path"
printf 'Completed recipe %s and removed extracted sources.\n' "$step_id"
