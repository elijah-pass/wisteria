#!/bin/bash
# LFS 13.1-systemd, section 8.46 — Perl-5.44.0.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/perl.html

# Use the installed Zlib and Bzip2 libraries for the native Perl extensions.
# The source tree otherwise builds its own copies of both libraries.
export BUILD_ZLIB=False BUILD_BZIP2=0

# Perl uses its own Configure script. -des accepts the detected defaults,
# completes configuration without prompts and suppresses routine messages.
# Keep core, site and vendor modules in distinct 5.44 directories, and
# enable a shared libperl and interpreter threads. Explicit manual paths
# request man pages before Groff is installed. Less becomes Perl's pager.
sh Configure -des                                             \
             -D prefix=/usr                                   \
             -D vendorprefix=/usr                             \
             -D privlib=/usr/lib/perl5/5.44/core_perl         \
             -D archlib=/usr/lib/perl5/5.44/core_perl         \
             -D sitelib=/usr/lib/perl5/5.44/site_perl         \
             -D sitearch=/usr/lib/perl5/5.44/site_perl        \
             -D vendorlib=/usr/lib/perl5/5.44/vendor_perl     \
             -D vendorarch=/usr/lib/perl5/5.44/vendor_perl    \
             -D man1dir=/usr/share/man/man1                   \
             -D man3dir=/usr/share/man/man3                   \
             -D pager="/usr/bin/less -isR"                    \
             -D useshrplib                                    \
             -D usethreads
make

# TEST_JOBS controls the TAP harness separately from Make's job server.
# Use the job count selected for this Wisteria invocation. Perl's own
# harness can place its per-file state in the private evidence directory.
# Starting with a fresh state keeps the usual full test selection.
results=$section4_test_results
jobs=${MAKEFLAGS#-j}
mkdir -m 0700 -- "$results/native-reports"
test_state=$results/native-reports/test_state
if TEST_JOBS=$jobs PERL_TEST_STATE_FILE=$test_state make test_harness 2>&1 |
    tee "$results/make-test-harness.log"; then
    test_status=("${PIPESTATUS[@]}")
else
    test_status=("${PIPESTATUS[@]}")
fi
printf 'test-harness-exit=%s\ntee-exit=%s\n' "${test_status[@]}" > "$results/status.txt"
printf 'test-jobs=%s\n' "$jobs" >> "$results/status.txt"

# The exact totals can depend on available features and optional tests.
# Require the TAP aggregate and compare the reported file count with the
# native per-file state. Successful TAP skips remain in the state; failed
# test files, test process errors and malformed TAP fail the check.
mapfile -t totals < <(grep -E '^Files=[1-9][0-9]*, Tests=[1-9][0-9]*,' "$results/make-test-harness.log")
totals_pattern='^Files=([1-9][0-9]*), Tests=([1-9][0-9]*),'
if (( test_status[0] != 0 || test_status[1] != 0 || ${#totals[@]} != 1 )) ||
    [[ ! -s $test_state || -L $test_state || ! ${totals[0]:-} =~ $totals_pattern ]] ||
    ! grep -Fxq 'All tests successful.' "$results/make-test-harness.log" ||
    ! grep -Fxq 'Result: PASS' "$results/make-test-harness.log" ||
    ! grep -Eq '^Finished test run at .+\.$' "$results/make-test-harness.log"; then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Perl TAP harness failed or its aggregate report is incomplete.'
fi
file_count=${BASH_REMATCH[1]}
test_count=${BASH_REMATCH[2]}
if ! /usr/bin/perl -MTAP::Parser::YAMLish::Reader - "$test_state" "$file_count" <<'PERL' | tee "$results/summary.txt"
use strict;
use warnings;

my ($path, $expected_files) = @ARGV;
open my $file, '<', $path or die "Cannot read Perl test state: $!\n";
my $state = TAP::Parser::YAMLish::Reader->new->read(sub {
    my $line = <$file>;
    chomp $line if defined $line;
    return $line;
});
close $file;
die "Incomplete Perl test state\n" unless ref $state eq 'HASH'
    && ref $state->{tests} eq 'HASH' && keys(%{$state->{tests}}) == $expected_files;
for my $name (sort keys %{$state->{tests}}) {
    my $record = $state->{tests}{$name};
    die "Perl test file requires review: $name\n" unless ref $record eq 'HASH'
        && ($record->{last_result} // '') eq '0'
        && ($record->{total_passes} // '') eq '1';
}
print "Verified Perl TAP state for $expected_files test files.\n";
PERL
then
    printf 'decision=review-required\n' >> "$results/status.txt"
    step_fail 'Perl TAP per-file state disagrees with the aggregate result.'
fi
printf 'test-files=%s\ntest-assertions=%s\ndecision=accepted\n' "$file_count" "$test_count" >> "$results/status.txt"

make install
unset BUILD_ZLIB BUILD_BZIP2
