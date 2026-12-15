#!/bin/bash
set -euo pipefail

export PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C
umask 022

fail() {
    printf 'Build host setup: %s\n' "$*" >&2
    exit 1
}

[[ $# == 2 ]] || fail 'Usage: setup-host.sh SNAPSHOT_TIMESTAMP CHECK_HOST_SCRIPT'
[[ $EUID == 0 && ${WSL_DISTRO_NAME:-} == WisteriaBuild ]] ||
    fail 'Run the provisioner as root in the WisteriaBuild WSL instance.'

snapshot=$1
check_script=$2
[[ $snapshot =~ ^[0-9]{8}T[0-9]{6}Z$ ]] || fail "Invalid APT snapshot timestamp: $snapshot"
[[ $check_script == /* && -f $check_script ]] || fail "Host check script not found: $check_script"

# Debian's os-release is shell-compatible and comes from the verified base image.
source /etc/os-release
[[ ${ID:-} == debian && ${VERSION_ID:-} == 13 && ${VERSION_CODENAME:-} == trixie &&
    $(dpkg --print-architecture) == amd64 ]] || fail 'Expected Debian 13 (trixie), amd64.'

state_dir=/var/lib/wisteria-bootstrap
snapshot_record=$state_dir/snapshot
ready_record=$state_dir/ready
sources_dir=/etc/apt/sources.list.d
source_file=$sources_dir/debian.sources
keyring=/usr/share/keyrings/debian-archive-keyring.pgp
shell_link=/usr/bin/sh
shell_diversion=/usr/bin/sh.distrib
build_home=/home/lfs

build_packages=(
    bash binutils bison ca-certificates coreutils diffutils findutils gawk
    gcc g++ grep gzip libc6-dev m4 make patch perl python3 sed tar texinfo
    util-linux wget xz-utils
)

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

exists() {
    [[ -e $1 || -L $1 ]]
}

regular_root_file() {
    [[ -f $1 && ! -L $1 && $(stat -c '%u:%g' -- "$1") == 0:0 ]]
}

check_source_files() {
    local path active_entries
    shopt -s nullglob
    for path in /etc/apt/sources.list "$sources_dir"/*.list "$sources_dir"/*.sources; do
        if [[ $path == "$source_file" ]] || ! exists "$path"; then
            continue
        fi
        regular_root_file "$path" || fail "Unexpected APT source file: $path"
        active_entries=$(sed '/^[[:space:]]*\(#\|$\)/d' "$path")
        [[ -z $active_entries ]] || fail "Unexpected active APT source: $path"
    done
    shopt -u nullglob
}

points_to() {
    [[ -e $1 && -e $2 && $(readlink -f -- "$1") == "$(readlink -f -- "$2")" ]]
}

check_shell_diversion() {
    local owner target
    owner=$(dpkg-divert --listpackage "$shell_link")
    target=$(dpkg-divert --truename "$shell_link")
    case "$owner:$target" in
        ":$shell_link")
            ! exists "$shell_diversion" || fail "Unexpected file at $shell_diversion"
            ;;
        "LOCAL:$shell_diversion") ;;
        *) fail "Unexpected dpkg diversion for $shell_link: $owner $target" ;;
    esac
    if ! [[ -L $shell_link ]] ||
        ! { points_to "$shell_link" /usr/bin/dash || points_to "$shell_link" /usr/bin/bash; }; then
        fail "Expected $shell_link to point to Debian's Dash or Bash."
    fi
}

check_build_account() {
    local uid gid primary_gid members home shell
    group_entry=$(getent group lfs) || group_entry=
    account_entry=$(getent passwd lfs) || account_entry=
    if [[ -n $group_entry ]]; then
        IFS=: read -r _ _ gid members <<< "$group_entry"
        [[ $gid =~ ^[0-9]+$ && $gid -ge 1000 && ( -z $members || $members == lfs ) ]] ||
            fail 'The lfs group has an unexpected GID or membership.'
    fi
    if [[ -n $account_entry ]]; then
        IFS=: read -r _ _ uid primary_gid _ home shell <<< "$account_entry"
        [[ $uid =~ ^[0-9]+$ && $uid -ge 1000 && -n $group_entry && $primary_gid == "$gid" &&
            $home == "$build_home" && $shell == /bin/bash && $(id -G lfs) == "$gid" ]] ||
            fail 'The lfs account has unexpected settings or group membership.'
        if exists "$build_home"; then
            [[ -d $build_home && ! -L $build_home && $(stat -c '%u:%g' -- "$build_home") == "$uid:$gid" ]] ||
                fail "Unexpected ownership or type of $build_home."
        fi
    elif exists "$build_home"; then
        fail "$build_home already exists without the lfs account."
    fi
}

ready_state() {
    printf 'snapshot\t%s\naccount\t%s\ngroup\t%s\n' "$snapshot" "$account_entry" "$group_entry"
    dpkg-query -W -f='${db:Status-Status}\t${binary:Package}\t${Version}\n' |
        awk -F '\t' '$1 == "installed" { print $2 "\t" $3 }' | sort
}

run_host_check() {
    runuser -u lfs -- /bin/bash "$check_script"
}

[[ -d $sources_dir && ! -L $sources_dir ]] || fail "Unexpected APT source directory: $sources_dir"
[[ -r $keyring ]] || fail "Debian archive keyring not found: $keyring"
regular_root_file "$source_file" || fail "Expected the Debian image's APT source file at $source_file."
check_source_files
check_shell_diversion
check_build_account

if exists "$state_dir"; then
    [[ -d $state_dir && ! -L $state_dir && $(stat -c '%a:%u:%g' -- "$state_dir") == 755:0:0 ]] ||
        fail "Unexpected ownership, permissions, or type of $state_dir."
fi
if exists "$snapshot_record"; then
    regular_root_file "$snapshot_record" || fail "Unexpected setup record: $snapshot_record"
    [[ $(cat "$snapshot_record") == "$snapshot" ]] || fail 'The recorded APT snapshot differs from the requested pin.'
fi

active_sources=$(cat "$source_file")
if exists "$ready_record"; then
    regular_root_file "$ready_record" || fail "Unexpected setup record: $ready_record"
    [[ -f $snapshot_record && $active_sources == "$snapshot_sources" &&
        $(stat -c '%a' -- "$source_file") == 644 ]] || fail 'The managed APT source or snapshot record has changed.'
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
        diff -u --label recorded --label current \
            <(printf '%s\n' "$recorded_state") <(printf '%s\n' "$current_state") >&2 || true
        fail 'The installed package versions or build account have changed.'
    fi
    run_host_check
    printf '%s\n' 'Wisteria build host already configured.'
    exit 0
fi

if [[ $active_sources != "$snapshot_sources" ]]; then
    [[ $(sed '/^[[:space:]]*#/d' "$source_file") == "$image_sources" ]] ||
        fail 'The Debian image has unexpected APT sources.'
fi

temporary_file=
cleanup() {
    if [[ -n $temporary_file ]]; then
        rm -f -- "$temporary_file"
    fi
}
trap cleanup EXIT

write_managed_file() {
    local path=$1 mode=$2 contents=$3
    temporary_file=$(mktemp --tmpdir="${path%/*}" .wisteria-XXXXXXXX)
    printf '%s\n' "$contents" > "$temporary_file"
    chmod "$mode" "$temporary_file"
    mv -fT -- "$temporary_file" "$path"
    temporary_file=
}

if [[ ! -d $state_dir ]]; then
    install -d -m 0755 -- "$state_dir"
fi
if [[ ! -f $snapshot_record ]]; then
    write_managed_file "$snapshot_record" 0600 "$snapshot"
fi
if [[ $active_sources != "$snapshot_sources" || $(stat -c '%a' -- "$source_file") != 644 ]]; then
    write_managed_file "$source_file" 0644 "$snapshot_sources"
fi

snapshot_apt=(apt-get
    -o "Dir::Etc::sourcelist=$source_file" -o 'Dir::Etc::sourceparts=-'
    -o 'Acquire::AllowInsecureRepositories=false'
    -o 'Acquire::AllowDowngradeToInsecureRepositories=false'
    -o 'APT::Get::AllowUnauthenticated=false'
)
export DEBIAN_FRONTEND=noninteractive
apt_refreshed=false
refresh_snapshot() {
    if [[ $apt_refreshed == false ]]; then
        "${snapshot_apt[@]}" -o 'APT::Update::Error-Mode=any' update
        apt_refreshed=true
    fi
}

audit=$(dpkg --audit)
if [[ -n $audit ]]; then
    printf '%s\n' 'Resuming interrupted package configuration.'
    if ! dpkg --configure -a; then
        refresh_snapshot
        "${snapshot_apt[@]}" --assume-yes --no-remove --no-install-recommends --fix-broken install
    fi
fi

for package in "${build_packages[@]}"; do
    if ! dpkg-query -W -f='${db:Status-Status}\n' "$package" 2>/dev/null | grep -qx installed; then
        refresh_snapshot
        "${snapshot_apt[@]}" --assume-yes --no-remove --no-install-recommends install "${build_packages[@]}"
        break
    fi
done

audit=$(dpkg --audit)
[[ -z $audit ]] || fail 'Package configuration is incomplete after provisioning.'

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
    dpkg-divert --local --add --no-rename --divert "$shell_diversion" "$shell_link"
fi
if ! points_to "$shell_link" /usr/bin/bash; then
    ln -sfnT -- bash "$shell_link"
fi
if ! points_to /usr/bin/awk /usr/bin/gawk; then
    update-alternatives --set awk /usr/bin/gawk
fi
if ! points_to /usr/bin/yacc /usr/bin/bison.yacc; then
    update-alternatives --set yacc /usr/bin/bison.yacc
fi

check_build_account
[[ -n $account_entry && -d $build_home ]] || fail 'The lfs account or home was not created.'
run_host_check
configured_state=$(ready_state)
write_managed_file "$ready_record" 0600 "$configured_state"
printf '%s\n' 'Wisteria build host configured.'
