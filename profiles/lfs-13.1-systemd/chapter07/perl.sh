#!/bin/bash
# LFS 13.1-systemd, section 7.9 — Perl-5.44.0.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter07/perl.html

# Perl has its own Configure script. The combined -des switches accept
# default answers, complete configuration and suppress nonessential output.
# Each -D argument defines a configuration setting. Use /usr for the system
# and vendor installation prefixes, and build the shared libperl library.
# Separate core, local-site and vendor modules under the 5.44 directory so
# patch-level Perl updates can continue to use their installed modules.
sh Configure -des                                         \
             -D prefix=/usr                               \
             -D vendorprefix=/usr                         \
             -D useshrplib                                \
             -D privlib=/usr/lib/perl5/5.44/core_perl     \
             -D archlib=/usr/lib/perl5/5.44/core_perl     \
             -D sitelib=/usr/lib/perl5/5.44/site_perl     \
             -D sitearch=/usr/lib/perl5/5.44/site_perl    \
             -D vendorlib=/usr/lib/perl5/5.44/vendor_perl \
             -D vendorarch=/usr/lib/perl5/5.44/vendor_perl

# Compile the Perl interpreter and install it and its modules inside LFS.
make
make install
