#!/bin/bash
# LFS 13.1-systemd §7.2: Changing Ownership
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/changingowner.html
# The outside-chroot runner sources this operation after validating the
# pristine Section 2 target and publishing a restorable checkpoint.
[[ ${BASH_SOURCE[0]} != "$0" && $EUID == 0 && ${WSL_DISTRO_NAME:-} == WisteriaBuild ]] || {
    printf '%s\n' 'Source this recipe from the Chapter 7 preparation runner.' >&2
    exit 1
}
checkpoint_validate_context
checkpoint_require_directory "$LFS" 755

# Files installed by lfs currently carry the host account's numeric UID.
# The new system will have its own accounts, so transfer them to root now.
# The --from restriction changes only entries currently owned by lfs.
# -h changes a symlink itself, -R visits descendants, and -P prevents
# following links to other trees. Sources is already root-owned and sticky.
chown -hRP --from=lfs root:root -- "$LFS"/{usr,var,etc,tools} || fail 'Could not transfer ownership of target system directories.'
chown -hRP --from=lfs root:root -- "$LFS/lib64" || fail 'Could not transfer ownership of target lib64.'
