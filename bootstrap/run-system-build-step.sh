#!/bin/bash
# Run one native Chapter 8 recipe inside the prepared LFS target. The host
# runner owns the checkpoint, log collection and later verification session.
set -euo pipefail

step_fail() {
    printf 'System build step: %s\n' "$*" >&2
    exit 1
}

[[ $# == 4 ]] || step_fail 'Usage: run-system-build-step.sh STEP_ID ARCHIVE SOURCE_DIR RECIPE_BASENAME'
step_id=$1
archive=$2
source_dir=$3
recipe_basename=$4

# All package commands now run against the target's own root. Require the
# exact staged wrapper and clean native environment before writing any files.
# env -i in run-in-chroot.sh prevents Windows and Debian build settings from
# leaking into this shell, including the old cross-toolchain variables.
[[ $EUID == 0 && $0 == /.wisteria-step/run-system-build-step.sh &&
    $(/usr/bin/id -un) == root && $(/usr/bin/id -g) == 0 &&
    $PWD == / && $(pwd -P) == / && $HOME == /root && $PATH == /usr/bin:/usr/sbin &&
    ! -v LFS && ! -v LFS_TGT && ! -v CONFIG_SITE && ! -v WSL_DISTRO_NAME && ! -v WSLENV &&
    ! -v BASH_ENV && ! -v ENV && ! -v LD_LIBRARY_PATH && ! -v LD_PRELOAD &&
    ! -v CC && ! -v CXX && ! -v CFLAGS && ! -v CXXFLAGS && ! -v CPPFLAGS && ! -v LDFLAGS &&
    ${TERM:-} == dumb && ${MAKEFLAGS:-} =~ ^-j[1-9][0-9]*$ &&
    ${TESTSUITEFLAGS:-} == "$MAKEFLAGS" && $(umask) == 0022 ]] ||
    step_fail 'Expected the clean native Chapter 8 build environment.'

# The pinned build plan provides one archive, its expected extraction
# directory and the recipe basename. Each is a single filename component.
[[ $step_id =~ ^08-[0-9]{2}-[a-z0-9][a-z0-9+-]*$ &&
    $archive =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ && $source_dir =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ &&
    $recipe_basename =~ ^[a-z0-9][a-z0-9+-]*\.sh$ ]] ||
    step_fail 'Invalid system build step or package filename.'

sources=/sources
source_path=$sources/$source_dir
recipe=/.wisteria-step/$recipe_basename
section4_test_results=/.wisteria-step/test-results
readonly step_id archive source_path sources recipe section4_test_results

[[ -d $sources && ! -L $sources && $(/usr/bin/readlink -e -- "$sources") == "$sources" &&
    $(/usr/bin/stat -c '%a:%u:%g' -- "$sources") == 1777:0:0 ]] ||
    step_fail 'Expected the managed sources directory.'
[[ -d /.wisteria-step && ! -L /.wisteria-step &&
    $(/usr/bin/stat -c '%a:%u:%g' -- /.wisteria-step) == 700:0:0 ]] ||
    step_fail 'Expected the private recipe staging directory.'
[[ -f $recipe && ! -L $recipe && $(/usr/bin/stat -c '%a:%u:%g:%h' -- "$recipe") == 600:0:0:1 ]] ||
    step_fail "Missing or unexpected staged recipe: $recipe"
[[ ! -e $section4_test_results && ! -L $section4_test_results ]] ||
    step_fail 'Unexpected existing test-results directory.'
mkdir -m 0700 -- "$section4_test_results"

# Each input is a root-owned copy from the pinned cache. Verify the primary
# archive before extraction and make the same check available to recipes
# that consume extra archives or patches. A subshell limits the directory
# change to the checksum operation so callers keep their working directory.
verify_source_input() {
    local filename=${1:-} input checksum_line
    local checksum_pattern='^[0-9a-f]{32}  [A-Za-z0-9][A-Za-z0-9._+-]*$'
    [[ $# == 1 && $filename =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]] ||
        step_fail 'Invalid source input filename.'
    for input in "$sources/$filename" "$sources/md5sums"; do
        [[ -f $input && ! -L $input && $(/usr/bin/stat -c '%a:%u:%g:%h' -- "$input") == 644:0:0:1 ]] ||
            step_fail "Missing or unexpected source input: $input"
    done
    checksum_line=$(/usr/bin/awk -v filename="$filename" '$2 == filename { print }' "$sources/md5sums") ||
        step_fail 'Could not read the pinned source checksums.'
    # Requiring exactly one correctly formatted line also rejects missing
    # or duplicate entries in the manifest.
    [[ $checksum_line =~ $checksum_pattern ]] ||
        step_fail "Expected one pinned checksum for $filename."
    (
        cd -- "$sources" || exit 1
        printf '%s\n' "$checksum_line" | /usr/bin/md5sum --check --strict
    ) || step_fail "Checksum verification failed: $filename"
}

verify_source_input "$archive"
cd -- "$sources"
[[ ! -e $source_path && ! -L $source_path ]] ||
    step_fail "Source tree already exists: $source_path"

# GNU tar recognizes the archive compression automatically. Root normally
# preserves numeric owners from an archive; --no-same-owner creates fresh
# source files owned by target root instead of upstream account IDs.
printf 'Step: %s\nSource archive: %s\nRecipe: %s\nMAKEFLAGS: %s\n' \
    "$step_id" "$archive" "$recipe" "$MAKEFLAGS"
/usr/bin/tar --no-same-owner -xf "$archive"
[[ -d $source_path && ! -L $source_path && $(/usr/bin/readlink -e -- "$source_path") == "$source_path" ]] ||
    step_fail 'Archive did not produce the expected source directory.'
cd -- "$source_path"

# Run the annotated package recipe with errexit enabled. Recipes can copy
# detailed test outputs into section4_test_results before this source tree
# is removed. The host collects them before discarding its private staging.
# If the recipe fails, both its extracted tree and saved test outputs remain.
# The host stages the fingerprinted test helper only for its consumers.
if [[ -f /.wisteria-step/phase6-tests.sh ]]; then
    source /.wisteria-step/phase6-tests.sh
fi
source "$recipe"
[[ -d $section4_test_results && ! -L $section4_test_results &&
    $(/usr/bin/readlink -e -- "$section4_test_results") == "$section4_test_results" &&
    $(/usr/bin/stat -c '%a:%u:%g' -- "$section4_test_results") == 700:0:0 ]] ||
    step_fail 'Unexpected test-results directory after the recipe.'

# Remove only the extracted directory. The host then starts an entirely
# fresh chroot process for verification, so checks of replaced libraries
# or executables cannot use the old code mapped by this shell.
cd -- "$sources"
[[ -d $source_path && ! -L $source_path && $(/usr/bin/readlink -e -- "$source_path") == "$source_path" ]] ||
    step_fail "Unexpected source tree during cleanup: $source_path"
/usr/bin/rm -rf --one-file-system --preserve-root=all -- "$source_path"
[[ ! -e $source_path && ! -L $source_path ]] ||
    step_fail "Could not remove completed source tree: $source_path"
printf 'Completed recipe %s and removed extracted sources.\n' "$step_id"
