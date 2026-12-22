#!/bin/bash
# The Windows launcher runs this script inside the Debian WSL guest and passes
# the APT snapshot timestamp and the Linux path to the host checker.
# Treat unhandled failures and unset variables as errors. With pipefail,
# a failure anywhere in a pipeline makes the pipeline fail.
set -euo pipefail

# Use the guest's system tools and a fixed locale for command output and sort order.
# The umask removes group and other write permission from newly created files.
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C
umask 022

# Send setup errors to standard error and exit with a failure status.
fail() {
    printf 'Build host setup: %s\n' "$*" >&2
    exit 1
}

# $# counts the arguments. In these guards, || calls fail when the test fails.
[[ $# == 2 ]] || fail 'Usage: setup-host.sh SNAPSHOT_TIMESTAMP CHECK_HOST_SCRIPT'
# An effective UID of 0 means root. The :- expansion supplies an empty value
# when WSL_DISTRO_NAME is unset, so the guest-name check can report the error.
[[ $EUID == 0 && ${WSL_DISTRO_NAME:-} == WisteriaBuild ]] ||
    fail 'Run the provisioner as root in the WisteriaBuild WSL instance.'

# Check the timestamp's format, then require an absolute path to the checker.
snapshot=$1
check_script=$2
[[ $snapshot =~ ^[0-9]{8}T[0-9]{6}Z$ ]] || fail "Invalid APT snapshot timestamp: $snapshot"
[[ $check_script == /* && -f $check_script ]] || fail "Host check script not found: $check_script"

# Load the release fields from the verified image and ask dpkg for its architecture.
source /etc/os-release
[[ ${ID:-} == debian && ${VERSION_ID:-} == 13 && ${VERSION_CODENAME:-} == trixie &&
    $(dpkg --print-architecture) == amd64 ]] || fail 'Expected Debian 13 (trixie), amd64.'

# Keep setup records inside Debian. The snapshot records the requested pin.
# The ready file records the working package and account state after verification.
state_dir=/var/lib/wisteria-bootstrap
snapshot_record=$state_dir/snapshot
ready_record=$state_dir/ready

# Manage the image's Debian source file using the bundled archive keyring.
sources_dir=/etc/apt/sources.list.d
source_file=$sources_dir/debian.sources
keyring=/usr/share/keyrings/debian-archive-keyring.pgp

# LFS uses Bash for sh. The diversion gives dpkg a separate destination for
# its package-provided copy when it installs or updates that file.
shell_link=/usr/bin/sh
shell_diversion=/usr/bin/sh.distrib
build_home=/home/lfs

# A Bash array keeps each required build package as a separate argument to APT.
build_packages=(
    bash binutils bison ca-certificates coreutils diffutils findutils gawk
    gcc g++ grep gzip libc6-dev m4 make patch perl python3 sed tar texinfo
    util-linux wget xz-utils
)

# The here-document passes the template to cat while Bash expands $snapshot
# and $keyring. $(...) captures the result. A blank line separates the two
# entries, which select binary packages from the main component of the release,
# updates, and security suites.
# Signed-By selects Debian's public keys for checking the archive metadata.
# That signed metadata supplies checksums for the indexes and, through them,
# the packages. The expiry exception lets APT use these historical snapshots.
snapshot_sources=$(cat <<EOF
Types: deb
URIs: http://snapshot.debian.org/archive/debian/$snapshot/
Suites: trixie trixie-updates
Components: main
Signed-By: $keyring
Check-Valid-Until: no

Types: deb
URIs: http://snapshot.debian.org/archive/debian-security/$snapshot/
Suites: trixie-security
Components: main
Signed-By: $keyring
Check-Valid-Until: no
EOF
)

# Describe the live mirror configuration shipped in the Debian image for comparison.
# A match lets initial setup recognize the file it is expected to replace.
image_sources=$(cat <<EOF
Types: deb
URIs: http://deb.debian.org/debian
Suites: trixie trixie-updates
Components: main
Signed-By: $keyring

Types: deb
URIs: http://deb.debian.org/debian-security
Suites: trixie-security
Components: main
Signed-By: $keyring
EOF
)

# -e checks the target of a path and -L also catches a dangling symlink.
exists() {
    [[ -e $1 || -L $1 ]]
}

# Accept a regular file at this path with root as both owner and group (0:0).
regular_root_file() {
    [[ -f $1 && ! -L $1 && $(stat -c '%u:%g' -- "$1") == 0:0 ]]
}

check_source_files() {
    local path active_entries
    # With nullglob, unmatched wildcards contribute zero paths to the loop.
    shopt -s nullglob
    for path in /etc/apt/sources.list "$sources_dir"/*.list "$sources_dir"/*.sources; do
        # The main flow checks the managed source separately. Skip missing paths too.
        if [[ $path == "$source_file" ]] || ! exists "$path"; then
            continue
        fi
        regular_root_file "$path" || fail "Unexpected APT source file: $path"
        # Filter the file into a string. Extra source files may contain comments
        # and blank lines, so the filtered result must be empty.
        active_entries=$(sed '/^[[:space:]]*\(#\|$\)/d' "$path")
        [[ -z $active_entries ]] || fail "Unexpected active APT source: $path"
    done
    shopt -u nullglob
}

# Check that both paths exist and resolve to the same final path after following links.
points_to() {
    [[ -e $1 && -e $2 && $(readlink -f -- "$1") == "$(readlink -f -- "$2")" ]]
}

check_shell_diversion() {
    local owner target
    # Read who registered the diversion and the path where dpkg would install sh.
    owner=$(dpkg-divert --listpackage "$shell_link")
    target=$(dpkg-divert --truename "$shell_link")
    case "$owner:$target" in
        # An empty owner and the original path mean no diversion. Its intended
        # destination must be free before setup can register it.
        ":$shell_link")
            ! exists "$shell_diversion" || fail "Unexpected file at $shell_diversion"
            ;;
        # An existing local diversion is valid when it uses our destination.
        "LOCAL:$shell_diversion") ;;
        *) fail "Unexpected dpkg diversion for $shell_link: $owner $target" ;;
    esac
    # Dash is the base image's sh. Bash is the link target setup installs.
    if ! [[ -L $shell_link ]] ||
        ! { points_to "$shell_link" /usr/bin/dash || points_to "$shell_link" /usr/bin/bash; }; then
        fail "Expected $shell_link to point to Debian's Dash or Bash."
    fi
}

check_build_account() {
    local uid gid primary_gid members home shell
    # A missing lookup produces an empty value so provisioning can create it.
    # Keep the records in script scope for account setup and the ready inventory.
    group_entry=$(getent group lfs) || group_entry=
    account_entry=$(getent passwd lfs) || account_entry=
    if [[ -n $group_entry ]]; then
        # IFS=: splits the record into colon-separated fields. <<< passes the
        # record to read, and _ receives fields the script doesn't need.
        IFS=: read -r _ _ gid members <<< "$group_entry"
        # Require a numeric GID of at least 1000 and an empty or lfs-only member list.
        [[ $gid =~ ^[0-9]+$ && $gid -ge 1000 && ( -z $members || $members == lfs ) ]] ||
            fail 'The lfs group has an unexpected GID or membership.'
    fi
    if [[ -n $account_entry ]]; then
        IFS=: read -r _ _ uid primary_gid _ home shell <<< "$account_entry"
        # Require the intended UID range, primary group, home, and login shell.
        # id -G reports all group IDs, so a single matching ID excludes extra groups.
        [[ $uid =~ ^[0-9]+$ && $uid -ge 1000 && -n $group_entry && $primary_gid == "$gid" &&
            $home == "$build_home" && $shell == /bin/bash && $(id -G lfs) == "$gid" ]] ||
            fail 'The lfs account has unexpected settings or group membership.'
        if exists "$build_home"; then
            # Reuse an existing home only when it is a real directory owned by lfs.
            [[ -d $build_home && ! -L $build_home && $(stat -c '%u:%g' -- "$build_home") == "$uid:$gid" ]] ||
                fail "Unexpected ownership or type of $build_home."
        fi
    elif exists "$build_home"; then
        fail "$build_home already exists without the lfs account."
    fi
}

# Print the values a healthy rerun should reproduce. The caller saves the output
# after successful setup and compares it with a fresh copy on a rerun.
ready_state() {
    # Each label is followed by a tab, a value, and a newline.
    printf 'snapshot\t%s\naccount\t%s\ngroup\t%s\n' "$snapshot" "$account_entry" "$group_entry"
    # Single quotes pass the format to dpkg-query, which prints status, name,
    # and version. awk keeps only installed rows and prints fields 2 and 3.
    # Sorting gives the package lines a consistent order for comparison.
    dpkg-query -W -f='${db:Status-Status}\t${binary:Package}\t${Version}\n' |
        awk -F '\t' '$1 == "installed" { print $2 "\t" $3 }' | sort
}

# Run the checker with the build user's permissions. -- ends runuser's options.
run_host_check() {
    runuser -u lfs -- /bin/bash "$check_script"
}

# Inspect the current APT files, shell selection, and account before changing them.
[[ -d $sources_dir && ! -L $sources_dir ]] || fail "Unexpected APT source directory: $sources_dir"
[[ -r $keyring ]] || fail "Debian archive keyring not found: $keyring"
regular_root_file "$source_file" || fail "Expected the Debian image's APT source file at $source_file."
check_source_files
check_shell_diversion
check_build_account

# If a previous attempt wrote setup records, check the directory and reuse the
# recorded snapshot only when it matches the pin requested for this run.
if exists "$state_dir"; then
    # stat prints mode:owner-ID:group-ID. Expect mode 755 and root ownership.
    [[ -d $state_dir && ! -L $state_dir && $(stat -c '%a:%u:%g' -- "$state_dir") == 755:0:0 ]] ||
        fail "Unexpected ownership, permissions, or type of $state_dir."
fi
if exists "$snapshot_record"; then
    regular_root_file "$snapshot_record" || fail "Unexpected setup record: $snapshot_record"
    [[ $(cat "$snapshot_record") == "$snapshot" ]] || fail 'The recorded APT snapshot differs from the requested pin.'
fi

# A ready record means setup completed before. Verify the current settings and
# report drift before reaching the provisioning commands below.
active_sources=$(cat "$source_file")
if exists "$ready_record"; then
    regular_root_file "$ready_record" || fail "Unexpected setup record: $ready_record"
    [[ -f $snapshot_record && $active_sources == "$snapshot_sources" &&
        $(stat -c '%a' -- "$source_file") == 644 ]] || fail 'The managed APT source or snapshot record has changed.'
    # A clean dpkg audit is silent. The account and its home must also be present.
    audit=$(dpkg --audit)
    [[ -n $account_entry && -d $build_home && -z $audit ]] ||
        fail 'The build account, home, or package configuration is incomplete.'
    [[ $(dpkg-divert --listpackage "$shell_link") == LOCAL ]] &&
        points_to "$shell_link" /usr/bin/bash &&
        points_to /usr/bin/awk /usr/bin/gawk && points_to /usr/bin/yacc /usr/bin/bison.yacc ||
        fail 'The managed sh, awk, or yacc configuration has changed.'
    recorded_state=$(cat "$ready_record")
    current_state=$(ready_state)
    if [[ $current_state != "$recorded_state" ]]; then
        # <(...) gives diff two readable paths. Differences make diff return 1,
        # so || true lets the script reach its own error message.
        diff -u --label recorded --label current \
            <(printf '%s\n' "$recorded_state") <(printf '%s\n' "$current_state") >&2 || true
        fail 'The installed package versions or build account have changed.'
    fi
    # A healthy rerun checks the host again and finishes here.
    run_host_check
    printf '%s\n' 'Wisteria build host already configured.'
    exit 0
fi

# Initial or interrupted setup can start from the image's stock configuration
# or the pinned configuration. Ignore the stock file's comments when comparing.
if [[ $active_sources != "$snapshot_sources" ]]; then
    [[ $(sed '/^[[:space:]]*#/d' "$source_file") == "$image_sources" ]] ||
        fail 'The Debian image has unexpected APT sources.'
fi

# Keep the current temporary path visible to the EXIT trap for cleanup.
temporary_file=
cleanup() {
    if [[ -n $temporary_file ]]; then
        rm -f -- "$temporary_file"
    fi
}
trap cleanup EXIT

# Prepare the contents and permissions in a temporary file beside the destination.
# The final rename replaces the whole file so readers see a complete version.
write_managed_file() {
    local path=$1 mode=$2 contents=$3
    # ${path%/*} strips the final slash and filename to get the parent directory.
    temporary_file=$(mktemp --tmpdir="${path%/*}" .wisteria-XXXXXXXX)
    printf '%s\n' "$contents" > "$temporary_file"
    chmod "$mode" "$temporary_file"
    # -f allows replacement and -T treats path as the exact destination.
    mv -fT -- "$temporary_file" "$path"
    temporary_file=
}

# Write the snapshot record before changing APT so an interrupted run stays
# tied to the same pin. Keep the record root-only and the APT source readable.
if [[ ! -d $state_dir ]]; then
    install -d -m 0755 -- "$state_dir"
fi
if [[ ! -f $snapshot_record ]]; then
    write_managed_file "$snapshot_record" 0600 "$snapshot"
fi
if [[ $active_sources != "$snapshot_sources" || $(stat -c '%a' -- "$source_file") != 644 ]]; then
    write_managed_file "$source_file" 0644 "$snapshot_sources"
fi

# Store APT and its shared options as separate words. The managed source file
# is the only source for these transactions, with archive authentication enabled.
snapshot_apt=(apt-get
    -o "Dir::Etc::sourcelist=$source_file" -o 'Dir::Etc::sourceparts=-'
    -o 'Acquire::AllowInsecureRepositories=false'
    -o 'Acquire::AllowDowngradeToInsecureRepositories=false'
    -o 'APT::Get::AllowUnauthenticated=false'
)

# Let debconf use package defaults. APT's own confirmations are handled by
# --assume-yes on the install commands below.
export DEBIAN_FRONTEND=noninteractive

# Refresh the indexes when a transaction needs them, once per invocation.
# Treat any index download error as a failed refresh.
apt_refreshed=false
refresh_snapshot() {
    if [[ $apt_refreshed == false ]]; then
        "${snapshot_apt[@]}" -o 'APT::Update::Error-Mode=any' update
        apt_refreshed=true
    fi
}

# If dpkg finds unfinished work, first configure packages already unpacked.
# If that fails, ask APT to repair dependencies using the pinned sources.
audit=$(dpkg --audit)
if [[ -n $audit ]]; then
    printf '%s\n' 'Resuming interrupted package configuration.'
    if ! dpkg --configure -a; then
        refresh_snapshot
        "${snapshot_apt[@]}" --assume-yes --no-remove --no-install-recommends --fix-broken install
    fi
fi

# Check each requested package for the exact status installed. dpkg-query can
# report a missing package on stderr, and grep -qx quietly checks the whole line.
# The first unmet requirement triggers one APT transaction for the full list.
# "${build_packages[@]}" preserves one argument per package. The install flags
# require zero removals and skip installing recommended packages by default.
for package in "${build_packages[@]}"; do
    if ! dpkg-query -W -f='${db:Status-Status}\n' "$package" 2>/dev/null | grep -qx installed; then
        refresh_snapshot
        "${snapshot_apt[@]}" --assume-yes --no-remove --no-install-recommends install "${build_packages[@]}"
        break
    fi
done

# Require dpkg to report a clean state before configuring the build account.
audit=$(dpkg --audit)
[[ -z $audit ]] || fail 'Package configuration is incomplete after provisioning.'

# Create missing account components. If a previous attempt created the account
# and left the home missing, create the home with private permissions for lfs.
if [[ -z $group_entry ]]; then
    groupadd lfs
fi
if [[ -z $account_entry ]]; then
    useradd --create-home --home-dir "$build_home" --gid lfs --shell /bin/bash lfs
elif [[ ! -d $build_home ]]; then
    install -d -o lfs -g lfs -m 0700 -- "$build_home"
fi

# Trixie packages own /usr/bin/sh on merged /usr. Retain a working shell
# while registering the local diversion, then atomically replace the symlink.
check_shell_diversion
if [[ $(dpkg-divert --listpackage "$shell_link") != LOCAL ]]; then
    # --no-rename keeps sh available while dpkg records the diversion.
    dpkg-divert --local --add --no-rename --divert "$shell_diversion" "$shell_link"
fi
if ! points_to "$shell_link" /usr/bin/bash; then
    # The relative target bash resolves next to the link, under /usr/bin.
    ln -sfnT -- bash "$shell_link"
fi

# Set Debian's alternatives when the existing selections differ from LFS's.
if ! points_to /usr/bin/awk /usr/bin/gawk; then
    update-alternatives --set awk /usr/bin/gawk
fi
if ! points_to /usr/bin/yacc /usr/bin/bison.yacc; then
    update-alternatives --set yacc /usr/bin/bison.yacc
fi

# Read back the account records before saving them. Write the ready record
# only after the checker passes as the unprivileged build user.
check_build_account
[[ -n $account_entry && -d $build_home ]] || fail 'The lfs account or home was not created.'
run_host_check
configured_state=$(ready_state)
write_managed_file "$ready_record" 0600 "$configured_state"
printf '%s\n' 'Wisteria build host configured.'
