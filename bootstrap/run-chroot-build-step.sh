#!/bin/bash
# Run one native Chapter 7 package recipe. The host runner has already
# verified the source set, saved a checkpoint, and entered the clean chroot.
# Stop on any failed command, unset variable, or failed pipeline.
set -euo pipefail

step_fail() {
    printf 'Chroot build step: %s\n' "$*" >&2
    exit 1
}

[[ $# == 4 ]] || step_fail 'Usage: run-chroot-build-step.sh STEP_ID ARCHIVE SOURCE_DIR RECIPE_BASENAME'
step_id=$1
archive=$2
source_dir=$3
recipe_basename=$4

# In Chapter 7, all package paths are relative to the target's own root.
# Require the exact staging path and the sanitized environment supplied by
# run-in-chroot.sh before writing anything. The cross-toolchain variables
# from Chapters 5–6 must be absent, and packages now install as target root.
[[ $EUID == 0 && $0 == /.wisteria-step/run-chroot-build-step.sh &&
    $(/usr/bin/id -un) == root && $(/usr/bin/id -g) == 0 &&
    $PWD == / && $HOME == /root && $PATH == /usr/bin:/usr/sbin &&
    ! -v LFS && ! -v LFS_TGT && ! -v CONFIG_SITE && ! -v WSL_DISTRO_NAME && ! -v WSLENV &&
    ! -v BASH_ENV && ! -v ENV && ! -v LD_LIBRARY_PATH && ! -v LD_PRELOAD &&
    ! -v CC && ! -v CXX && ! -v CFLAGS && ! -v CXXFLAGS && ! -v CPPFLAGS && ! -v LDFLAGS &&
    ${TERM:-} == dumb && ${MAKEFLAGS:-} =~ ^-j[1-9][0-9]*$ &&
    ${TESTSUITEFLAGS:-} == "$MAKEFLAGS" && $(umask) == 0022 ]] ||
    step_fail 'Expected the clean native Chapter 7 build environment.'

# The plan provides a single archive, expected extracted directory, and
# recipe basename. Restrict all three to safe filename components rather
# than accepting paths that could point elsewhere in the filesystem.
[[ $step_id =~ ^07-[0-9]{2}-[a-z0-9][a-z0-9+-]*$ &&
    $archive =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ && $source_dir =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ &&
    $recipe_basename =~ ^[a-z0-9][a-z0-9+-]*\.sh$ ]] ||
    step_fail 'Invalid build step or package filename.'

sources=/sources
source_path=$sources/$source_dir
recipe=/.wisteria-step/$recipe_basename
verifier=/.wisteria-step/verify-packages.sh
readonly step_id archive source_path sources recipe verifier

[[ -d $sources && ! -L $sources && $(/usr/bin/readlink -e -- "$sources") == "$sources" &&
    $(/usr/bin/stat -c '%a:%u:%g' -- "$sources") == 1777:0:0 ]] ||
    step_fail 'Expected the managed sources directory.'
[[ -d /.wisteria-step && ! -L /.wisteria-step &&
    $(/usr/bin/stat -c '%a:%u:%g' -- /.wisteria-step) == 700:0:0 ]] ||
    step_fail 'Expected the private recipe staging directory.'
for script in "$recipe" "$verifier"; do
    [[ -f $script && ! -L $script && $(/usr/bin/stat -c '%a:%u:%g:%h' -- "$script") == 600:0:0:1 ]] ||
        step_fail "Missing or unexpected staged script: $script"
done

cd -- "$sources"
# Recheck this archive against the exact filename entry in the pinned MD5
# manifest. An empty or duplicated entry is invalid, as is an unexpected
# owner or link. The host verifies the complete source set independently.
for input in "$archive" md5sums; do
    [[ -f $input && ! -L $input && $(/usr/bin/stat -c '%a:%u:%g:%h' -- "$input") == 644:0:0:1 ]] ||
        step_fail "Missing or unexpected source input: $input"
done
checksum_line=$(/usr/bin/awk -v filename="$archive" '$2 == filename { print }' md5sums)
checksum_pattern='^[0-9a-f]{32}  [A-Za-z0-9][A-Za-z0-9._+-]*$'
[[ $checksum_line =~ $checksum_pattern ]] || step_fail "Expected one pinned checksum for $archive."
printf '%s\n' "$checksum_line" | /usr/bin/md5sum --check --strict

# Start each package in a fresh source tree. GNU tar recognizes the archive
# compression from its contents. Root would ordinarily preserve the owners
# recorded by the tarball, so --no-same-owner explicitly creates source
# files owned by target root. Installed files cannot accidentally inherit an
# unrelated archive UID. The archive's permissions and contents still apply.
[[ ! -e $source_path && ! -L $source_path ]] || step_fail "Source tree already exists: $source_path"
printf 'Step: %s\nSource archive: %s\nRecipe: %s\nMAKEFLAGS: %s\n' \
    "$step_id" "$archive" "$recipe" "$MAKEFLAGS"
/usr/bin/tar --no-same-owner -xf "$archive"
[[ -d $source_path && ! -L $source_path && $(/usr/bin/readlink -e -- "$source_path") == "$source_path" ]] ||
    step_fail "Archive did not produce the expected source directory: $source_path"
cd -- "$source_path"

# Run the annotated LFS commands in this shell. The target installs directly
# below /usr. Once the recipe succeeds, start a separate Bash process for
# the native smoke check so its functions, working directory, and traps
# stay independent from those used during installation.
source "$recipe"
/usr/bin/bash --noprofile --norc -- "$verifier" "$step_id"

# Only verified installations reach this cleanup. Revalidate the exact
# extracted directory, then remove it and its build outputs. Failed steps
# leave their source tree and logs available until checkpoint recovery.
cd -- "$sources"
[[ -d $source_path && ! -L $source_path && $(/usr/bin/readlink -e -- "$source_path") == "$source_path" ]] ||
    step_fail "Unexpected source tree during cleanup: $source_path"
/usr/bin/rm -rf --one-file-system --preserve-root=all -- "$source_path"
[[ ! -e $source_path && ! -L $source_path ]] || step_fail "Could not remove completed source tree: $source_path"
printf 'Completed recipe %s and removed extracted sources.\n' "$step_id"
