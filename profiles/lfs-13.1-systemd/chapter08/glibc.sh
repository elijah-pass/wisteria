#!/bin/bash
# LFS 13.1-systemd, section 8.5 — Glibc-2.44.
# https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/glibc.html

# Correct runtime data paths to follow the FHS, and apply the release's
# pinned upstream fixes. The runner verifies each extra input against the
# target's source manifest. -N applies patches in the forward direction;
# -p1 strips the first component from paths stored in the patch.
verify_source_input glibc-fhs-1.patch
patch -Np1 -i ../glibc-fhs-1.patch
verify_source_input glibc-2.44-upstream_fixes-1.patch
patch -Np1 -i ../glibc-2.44-upstream_fixes-1.patch

# Glibc supports an out-of-source build, so keep the generated Makefiles and
# compiler outputs in a dedicated build directory. This is the final native
# C library installed in /usr, with strong stack protection, a minimum
# supported kernel version of 5.10, and libraries located in /usr/lib.
# Disable the obsolete name service cache daemon and treating compiler
# warnings as errors, the latter being required by Glibc's test suite.
mkdir -v build
cd build
../configure --prefix=/usr                   \
             --disable-werror                \
             --disable-nscd                  \
             libc_cv_slibdir=/usr/lib        \
             --enable-stack-protector=strong \
             --enable-kernel=5.10

make

# The book considers this test suite critical. Run the complete make check
# target before installing anything. The helper records the real exit status,
# checks the generated results, and retries only documented timeout cases.
# An unresolved or unexplained failure aborts this package transaction.
source /.wisteria-step/glibc-tests.sh
run_glibc_tests

# The dynamic loader's configuration file should exist before installation.
# The book also disables an outdated install-time sanity check in the source
# Makefile. sed -i makes the substitution directly in that file.
touch /etc/ld.so.conf
sed '/test-installation/s@$(PERL)@echo not running@' -i ../Makefile

# Install the final native Glibc, then correct the hardcoded interpreter
# paths in the installed ldd script to use the conventional /lib paths.
make install
sed '/RTLDLIST=/s@/usr@@g' -i /usr/bin/ldd

# Build the minimum set of locales recommended by the book for subsequent
# test suites. localedef pairs each locale definition (-i) with its character
# map (-f) and stores the compiled entry in the system locale archive.
localedef -i C -f UTF-8 C.UTF-8
localedef -i cs_CZ -f UTF-8 cs_CZ.UTF-8
localedef -i de_DE -f ISO-8859-1 de_DE
localedef -i de_DE@euro -f ISO-8859-15 de_DE@euro
localedef -i de_DE -f UTF-8 de_DE.UTF-8
localedef -i el_GR -f ISO-8859-7 el_GR
localedef -i en_GB -f ISO-8859-1 en_GB
localedef -i en_GB -f UTF-8 en_GB.UTF-8
localedef -i en_HK -f ISO-8859-1 en_HK
localedef -i en_PH -f ISO-8859-1 en_PH
localedef -i en_US -f ISO-8859-1 en_US
localedef -i en_US -f UTF-8 en_US.UTF-8
localedef -i es_ES -f ISO-8859-15 es_ES@euro
localedef -i es_MX -f ISO-8859-1 es_MX
localedef -i fa_IR -f UTF-8 fa_IR
localedef -i fr_FR -f ISO-8859-1 fr_FR
localedef -i fr_FR@euro -f ISO-8859-15 fr_FR@euro
localedef -i fr_FR -f UTF-8 fr_FR.UTF-8
localedef -i is_IS -f ISO-8859-1 is_IS
localedef -i is_IS -f UTF-8 is_IS.UTF-8
localedef -i it_IT -f ISO-8859-1 it_IT
localedef -i it_IT -f ISO-8859-15 it_IT@euro
localedef -i it_IT -f UTF-8 it_IT.UTF-8
localedef -i ja_JP -f EUC-JP ja_JP
localedef -i ja_JP -f UTF-8 ja_JP.UTF-8
localedef -i nl_NL@euro -f ISO-8859-15 nl_NL@euro
localedef -i ru_RU -f KOI8-R ru_RU.KOI8-R
localedef -i ru_RU -f UTF-8 ru_RU.UTF-8
localedef -i se_NO -f UTF-8 se_NO.UTF-8
localedef -i ta_IN -f UTF-8 ta_IN.UTF-8
localedef -i tr_TR -f UTF-8 tr_TR.UTF-8
localedef -i zh_CN -f GB18030 zh_CN.GB18030
localedef -i zh_HK -f BIG5-HKSCS zh_HK.BIG5-HKSCS
localedef -i zh_TW -f UTF-8 zh_TW.UTF-8

# Configure the Name Service Switch, which controls the sources Glibc uses
# to resolve accounts, hostnames, and network service names. The systemd
# modules listed here become available when systemd is installed later.
cat > /etc/nsswitch.conf << 'EOF'
# Begin /etc/nsswitch.conf

passwd: files systemd
group: files systemd
shadow: files systemd

hosts: mymachines resolve [!UNAVAIL=return] files myhostname dns
networks: files

protocols: files
services: files
ethers: files
rpc: files

# End /etc/nsswitch.conf
EOF

# Compile the pinned time zone rules using the newly installed zic. Generate
# POSIX tables without leap seconds and the separate right tables that account
# for leap seconds. Preserve the book's POSIX default daylight-saving rules.
# The extra archive remains a verified independent source in /sources; its
# extracted contents go into this Glibc build directory for normal cleanup.
verify_source_input tzdata2026c.tar.gz
tar -xf ../../tzdata2026c.tar.gz

ZONEINFO=/usr/share/zoneinfo
mkdir -pv "$ZONEINFO"/{posix,right}

for tz in etcetera southamerica northamerica europe africa antarctica \
          asia australasia backward; do
    zic -L /dev/null   -d "$ZONEINFO"       "$tz"
    zic -L /dev/null   -d "$ZONEINFO/posix" "$tz"
    zic -L leapseconds -d "$ZONEINFO/right" "$tz"
done
cp -v zone.tab zone1970.tab iso3166.tab "$ZONEINFO"
zic -d "$ZONEINFO" -p America/New_York
unset ZONEINFO tz

# Select UTC deterministically for Wisteria's repeatable baseline. This is
# the local timezone choice allowed by the book; deployments can choose a
# different installed zone later without rebuilding Glibc.
ln -sfv /usr/share/zoneinfo/Etc/UTC /etc/localtime

# Configure the dynamic loader to search the extra FHS library directories
# and enable the book's optional include directory so future packages can
# register additional search paths in separate configuration files.
cat > /etc/ld.so.conf << 'EOF'
# Begin /etc/ld.so.conf
/usr/local/lib
/opt/lib

EOF

cat >> /etc/ld.so.conf << 'EOF'
# Add an include directory
include /etc/ld.so.conf.d/*.conf

EOF
mkdir -pv /etc/ld.so.conf.d
