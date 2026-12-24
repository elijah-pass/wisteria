# Build the final base system (Chapter 8)

Section 4 replaces the temporary Chapter 5–7 toolchain and utilities with
the final LFS 13.1-systemd package set, in the book's order. Start with a
named build that has completed [Chapter 7 finalization](finish-bootstrap.md)
and its permanent backup. [LFS Chapter 8 introduction][intro]

The [Chapter 8 plan](../profiles/lfs-13.1-systemd/section4-steps.txt)
pins all 80 package operations from sections 8.3 through 8.82. Phases 1
through 8 are verified on `build-001`. The final receipt covers all
80 packages through E2fsprogs and the separate cleanup transaction.

| Step | Package | Purpose |
| --- | --- | --- |
| `08-03-man-pages` | Man-pages 6.18 | Install the Linux reference manuals |
| `08-04-iana-etc` | Iana-Etc 20260805 | Install network service and protocol definitions |
| `08-05-glibc` | Glibc 2.44 | Install the final C library, locales and runtime configuration |

The implementation proceeds through the agreed phase boundaries.

| Phase | LFS sections | Package or operation range | Status |
| --- | --- | --- | --- |
| 1 | 8.3–8.5 | Man-pages through Glibc | Verified on WisteriaBuild |
| 2 | 8.6–8.21 | Zlib through Pkgconf | Verified on WisteriaBuild |
| 3 | 8.22–8.32 | Binutils through GCC | Verified on WisteriaBuild |
| 4 | 8.33–8.48 | Ncurses through Automake | Verified on WisteriaBuild |
| 5 | 8.49–8.59 | OpenSSL through Meson | Verified on WisteriaBuild |
| 6 | 8.60–8.74 | Kmod through Vim | Verified on WisteriaBuild |
| 7 | 8.75–8.82 | MarkupSafe through E2fsprogs | Verified on WisteriaBuild |
| 8 | 8.83–8.85 | Debugging symbols, optional stripping and final cleanup | Verified on WisteriaBuild |

The milestone retains the installed debugging symbols by skipping the
optional stripping operation in section 8.84. Section 8.85 removes the
temporary build material. [About debugging symbols][debug] · [Stripping][strip]

## Run from Windows PowerShell

From the repository root, run the implemented Chapter 8 prefix on the
same named build that completed Section 3. The runner reverifies the
committed prefix and resumes at the first incomplete package. The current
`build-001` has 80 verified packages and a completed cleanup. A repeat
run checks all 80 installations and the Phase 8 boundary.

```powershell
.\bootstrap\build-system.ps1 -BuildName build-001 -Jobs 4
```

Use `-Through` to stop at a particular package boundary on an incomplete
build. For example, build the Python dependencies first and then continue
through E2fsprogs.

```powershell
.\bootstrap\build-system.ps1 -BuildName build-001 -Jobs 4 -Through 08-76-jinja2
.\bootstrap\build-system.ps1 -BuildName build-001 -Jobs 4 -Through 08-82-e2fsprogs
```

The launcher uses the same WisteriaBuild WSL registration and optional
`-StateDirectory` as earlier commands. `-Jobs` sets `MAKEFLAGS` and
`TESTSUITEFLAGS` in each native chroot. Omit it to use the guest's
available logical CPUs. The first Glibc installation includes the full
test suite and can take substantially longer than the data-only packages.
The Phase 2 recipes also run the book's tests, including the serial Lz4
check and the separately controlled Ninja and Meson worker counts.
Phase 3 includes the full Binutils and GCC suites. The book estimates GCC
alone at 53 SBU with tests and 7.3 GB of source/build disk space. Its
managed test invocation uses the selected job count and DejaGNU's verbose
mode to retain execution and signal diagnostics. [LFS §8.32][gcc]
Phase 4 also runs the applicable upstream suites. The Perl harness and
Automake's parallel tests use the selected job count explicitly.

Later runs skip committed packages and continue at the next supported
step. The runner rejects `-Through` values beyond the implemented prefix.

## Follow the implementation

- [`build-system.ps1`](../bootstrap/build-system.ps1) selects the named
  build through the existing Windows-to-WSL launcher.
- [`build-system.sh`](../bootstrap/build-system.sh) validates the build,
  holds the workspace lock, reads the pinned plan, selects the next
  package, and records progress outside the target.
- [`section4-handoff.sh`](../bootstrap/section4-handoff.sh) validates the
  complete prior receipts, source manifests, recipe fingerprints and
  retained Chapter 7 backup. The first Chapter 8 run also compares the
  untouched target against that archive before staging any probes or
  beginning package installations.
- [`run-in-chroot.sh`](../bootstrap/run-in-chroot.sh) reuses the private
  mount and PID namespaces from Chapter 7. Each build and verification
  command runs inside the current target's clean native environment.
- [`run-system-build-step.sh`](../bootstrap/run-system-build-step.sh)
  validates and extracts the primary source archive, provides checksum
  verification for additional recipe inputs, runs the annotated recipe,
  and removes its extracted tree after success.
- [`chapter08/`](../profiles/lfs-13.1-systemd/chapter08) holds the pinned
  package recipes, dedicated critical test-suite helpers and the seven
  native phase verifiers.
  The runner stages [`verify-phase1.sh`](../profiles/lfs-13.1-systemd/chapter08/verify-phase1.sh)
  and [`verify-phase2.sh`](../profiles/lfs-13.1-systemd/chapter08/verify-phase2.sh)
  with [`verify-phase3.sh`](../profiles/lfs-13.1-systemd/chapter08/verify-phase3.sh)
  and [`verify-phase4.sh`](../profiles/lfs-13.1-systemd/chapter08/verify-phase4.sh).
  [`verify-phase5.sh`](../profiles/lfs-13.1-systemd/chapter08/verify-phase5.sh)
  handles the final Python environment. [`verify-phase6.sh`](../profiles/lfs-13.1-systemd/chapter08/verify-phase6.sh)
  handles system utilities. [`verify-phase7.sh`](../profiles/lfs-13.1-systemd/chapter08/verify-phase7.sh)
  is the entry point for the current prefix.
  Each verifier delegates the earlier package checks to the preceding
  phase and then runs its own requested probes in the fresh chroot.

## Phase 1 package instructions and verification

Read each pinned LFS page alongside its annotated recipe. The native
test and verification operations form part of the package transaction.

- [Man-pages](../profiles/lfs-13.1-systemd/chapter08/man-pages.sh) follows
  section 8.3. It removes the overlapping password-hashing manual pages
  from the extracted release and installs the other manuals. Verification
  compares representative pages with the pinned archive after applying the
  upstream build's substitution of the version number `6.18` in each
  `.TH` header, and confirms the installed manual page set.
  [LFS §8.3][man-pages]
- [Iana-Etc](../profiles/lfs-13.1-systemd/chapter08/iana-etc.sh) follows
  section 8.4. It installs `/etc/services` and `/etc/protocols` and verifies
  their contents against the release archive. [LFS §8.4][iana-etc]
- [Glibc](../profiles/lfs-13.1-systemd/chapter08/glibc.sh) follows
  section 8.5. Its recipe verifies the two pinned Glibc patches before
  application, configures and builds the final native C library in a
  separate build directory, and runs its full test suite before install.
  It verifies the pinned timezone archive before generating zoneinfo and
  installs the recommended minimum locales for subsequent test suites.
  [LFS §8.5][glibc]

The Glibc recipe also configures the Name Service Switch and the dynamic
loader. Wisteria selects `Etc/UTC` for `/etc/localtime`, which is a
deterministic local timezone choice allowed by the book. It enables the
optional `/etc/ld.so.conf.d/*.conf` include directive so later packages
can add library search paths without replacing the central configuration.
Both `/usr/local/lib` and `/opt/lib` remain in the loader configuration.

[`verify-phase1.sh`](../profiles/lfs-13.1-systemd/chapter08/verify-phase1.sh)
runs in a fresh chroot after installation. It compiles and executes native
C and C++ programs, inspects their ELF architecture, interpreter and
libraries, and checks the installed package data. Glibc verification also
exercises the dynamic loader, installed locale character maps, local NSS
account and service lookups, and UTC timezone configuration. A separate
host verification checks the unmounted filesystem layout and all 94
pinned release inputs against the source manifests.

### Glibc's critical test suite

The book requires this complete test suite. Some failures can be
environment-specific; the log should establish which failures occurred
and their actual cause before any installation. [LFS test guidance][tests] ·
[Glibc tests][glibc] · [LFS reference build logs][reference-logs]

[`glibc-tests.sh`](../profiles/lfs-13.1-systemd/chapter08/glibc-tests.sh)
records `make check` and its real exit status, confirms that Glibc produced
a full test summary, and matches summary entries against individual test
results. It preserves the result counts, environment details and failing
test output and applies the following failure policy.

- The book's documented `io/tst-lchmod` chroot failure can be accepted
  when the expected diagnostic and test exit status support that cause.
- The named hosts and thread-affinity timeout cases are retried with
  `TIMEOUTFACTOR=10` when the first failure reports a timeout. A successful
  retry must produce its own passing test record.
- Unexpected failures, incomplete tests, inconsistent result files and
  unexplained nonzero build statuses stop the recipe. The active checkpoint
  and all available diagnostics remain for review. CPU- and kernel-related
  failures need evidence supporting their disposition.

Build and test diagnostics are kept outside the target even when the
source tree subsequently needs to be restored.

## Phase 2 package instructions and verification

These 16 packages prepare the libraries, native tools and test harnesses
required by later Chapter 8 builds. Each row links the pinned book
instructions and Wisteria's annotated recipe. The recipes run each
prescribed test before installation and preserve its output.

| Step | Package and recipe | Book's checks |
| --- | --- | --- |
| `08-06-zlib` | [Zlib 1.3.2](../profiles/lfs-13.1-systemd/chapter08/zlib.sh) | `make check` exercises both library forms. [§8.6][zlib] |
| `08-07-bzip2` | [Bzip2 1.0.8](../profiles/lfs-13.1-systemd/chapter08/bzip2.sh) | Default `make` runs the known-sample byte comparisons. [§8.7][bzip2] |
| `08-08-xz` | [Xz 5.8.3](../profiles/lfs-13.1-systemd/chapter08/xz.sh) | `make check`, including Automake's individual results. [§8.8][xz] |
| `08-09-lz4` | [Lz4 1.10.0](../profiles/lfs-13.1-systemd/chapter08/lz4.sh) | Serial `make -j1 check`. [§8.9][lz4] |
| `08-10-zstd` | [Zstd 1.5.7](../profiles/lfs-13.1-systemd/chapter08/zstd.sh) | `make check`, with expected diagnostic text from negative tests and no actual `FAIL` result. [§8.10][zstd] |
| `08-11-file` | [File 5.48](../profiles/lfs-13.1-systemd/chapter08/file.sh) | `make check` compares classifications with references. [§8.11][file] |
| `08-12-readline` | [Readline 8.3](../profiles/lfs-13.1-systemd/chapter08/readline.sh) | This release provides no upstream test suite. [§8.12][readline] |
| `08-13-pcre2` | [Pcre2 10.47](../profiles/lfs-13.1-systemd/chapter08/pcre2.sh) | `make check` exercises matching, JIT compilation and compression support. [§8.13][pcre2] |
| `08-14-m4` | [M4 1.4.21](../profiles/lfs-13.1-systemd/chapter08/m4.sh) | `make check` exercises macro expansion and portability routines. [§8.14][m4] |
| `08-15-bc` | [Bc 7.0.3](../profiles/lfs-13.1-systemd/chapter08/bc.sh) | `make test` for Bc and Dc. [§8.15][bc] |
| `08-16-flex` | [Flex 2.6.4](../profiles/lfs-13.1-systemd/chapter08/flex.sh) | `make check` generates and runs scanners. [§8.16][flex] |
| `08-17-tcl` | [Tcl 8.6.18](../profiles/lfs-13.1-systemd/chapter08/tcl.sh) | `make test` using `C.UTF-8`, including the bundled extensions. Wisteria uses `-j1` for unambiguous suite accounting. [§8.17][tcl] |
| `08-18-expect` | [Expect 5.45.4](../profiles/lfs-13.1-systemd/chapter08/expect.sh) | Python pseudo-terminal preflight and `make test`. [§8.18][expect] |
| `08-19-dejagnu` | [DejaGNU 1.6.3](../profiles/lfs-13.1-systemd/chapter08/dejagnu.sh) | `make check` with the native harness reports. [§8.19][dejagnu] |
| `08-20-ninja` | [Ninja 1.13.2](../profiles/lfs-13.1-systemd/chapter08/ninja.sh) | Python bootstrap rebuilds Ninja using itself. The separate upstream suite requires CMake, which is outside this LFS sequence. [§8.20][ninja] |
| `08-21-pkgconf` | [Pkgconf 3.0.5](../profiles/lfs-13.1-systemd/chapter08/pkgconf.sh) | `ninja test` using the pinned Meson bootstrap. [§8.21][pkgconf] |

The optional formatted Readline documentation and Tcl HTML documentation
are included for this learning milestone. Tcl's configuration paths and
private headers support the newly built Expect package. Its locale and
Expect's working pseudo-terminal are important for the later toolchain
test harnesses. The recipes also apply the pinned GCC compatibility patch
for Expect and the book's optional `NINJAJOBS` modification, which lets
Ninja and indirect Ninja invocations respect the selected job count.
Tcl's bundled database extensions for MySQL, ODBC and PostgreSQL
dynamically load external database client libraries. Wisteria requires
their suite records and narrowly classifies the exact missing-client
diagnostics observed in the base LFS environment as unavailable backend
suites. The classifier still rejects failed assertions, other sourcing
errors and absent suite records. The full output and unavailable-suite
decision remain in the receipt's associated test reports.
Pkgconf's Meson 1.12.0 source archive is independently checked against
the release manifest, extracted within the managed Pkgconf source tree,
and used through its Python entry point. This breaks the dependency cycle
until the final Meson installation later in Chapter 8. The temporary Meson
source is removed when the Pkgconf transaction cleans up.

Package-specific native acceptance checks supplement the upstream suites.
They exercise compression with the installed libraries and utilities,
inspect shared library architecture and runtime dependencies, check File's
magic database and Readline's history API, and test PCRE2 matching in plain
and compressed files. Subsequent probes perform macro expansion, arithmetic,
scanner generation and execution, Tcl interpretation, an Expect
pseudo-terminal dialogue, and DejaGNU version discovery. Ninja runs a minimal
dependency graph, and Pkgconf queries installed `.pc` metadata and supplies
the flags for a compiled Zlib probe. These checks use the target's own
compiler, headers and shared libraries in the fresh verification chroot.

## Phase 3 package instructions and verification

These 11 packages install the final assembler and linker, the arithmetic
libraries required by GCC, filesystem and account-management libraries
and tools, native Gawk and the final C and C++ compiler. Read the pinned
book alongside each recipe.

| Step | Package and recipe | Book's checks and implementation policy |
| --- | --- | --- |
| `08-22-binutils` | [Binutils 2.47](../profiles/lfs-13.1-systemd/chapter08/binutils.sh) | Critical full `make -k check` with matched DejaGNU summary and detailed log pairs. [§8.22][binutils] |
| `08-23-gmp` | [GMP 6.3.0](../profiles/lfs-13.1-systemd/chapter08/gmp.sh) | Critical `make check`, at least 199 passes among the 200 registered tests. The native assembly test `t-addaddmul` may report the supported exit-77 skip. [§8.23][gmp] |
| `08-24-mpfr` | [MPFR 4.2.2](../profiles/lfs-13.1-systemd/chapter08/mpfr.sh) | Critical `make check`, require all 198 registered tests to pass. [§8.24][mpfr] |
| `08-25-mpc` | [MPC 1.4.1](../profiles/lfs-13.1-systemd/chapter08/mpc.sh) | `make check`, require all 75 tests registered in the pinned source to pass. [§8.25][mpc] |
| `08-26-attr` | [Attr 2.6.0](../profiles/lfs-13.1-systemd/chapter08/attr.sh) | `make check` on the target's ext4 filesystem, with all configured extended-attribute tests passing. [§8.26][attr] |
| `08-27-acl` | [Acl 2.4.0](../profiles/lfs-13.1-systemd/chapter08/acl.sh) | `make check`, with the scoped `cp.run` disposition and two upstream NFS expected failures. [§8.27][acl] |
| `08-28-libcap` | [Libcap 2.78](../profiles/lfs-13.1-systemd/chapter08/libcap.sh) | `make test`, including the Libcap and Libpsx checks with their expected test programs. [§8.28][libcap] |
| `08-29-libxcrypt` | [Libxcrypt 4.5.2](../profiles/lfs-13.1-systemd/chapter08/libxcrypt.sh) | `make check` with modern crypt APIs and all configured result records. Tests for excluded features may report harness skips. [§8.29][libxcrypt] |
| `08-30-shadow` | [Shadow 4.20.2](../profiles/lfs-13.1-systemd/chapter08/shadow.sh) | This release has no upstream test suite. Verify native utilities, account databases and the root lock. [§8.30][shadow] |
| `08-31-gawk` | [Gawk 5.4.1](../profiles/lfs-13.1-systemd/chapter08/gawk.sh) | Run the prescribed `make check` as `tester`, requiring the harness's successful completion marker. [§8.31][gawk] |
| `08-32-gcc` | [GCC 16.2.0](../profiles/lfs-13.1-systemd/chapter08/gcc.sh) | Full parallel `make -k check` as `tester`, upstream `test_summary`, detailed report accounting, and the final compiler/linker sanity checks. [§8.32][gcc] |

GMP supplies arbitrary-precision integer arithmetic, MPFR builds on it
for correctly rounded floating-point arithmetic, and MPC builds on both
for complex arithmetic. Their recipes include the book's HTML
documentation. GMP uses its normal optimized CPU configuration. If its
critical suite fails with an illegal-instruction diagnostic, the book
describes rebuilding with the generic `--host=none-linux-gnu` option after
confirming that CPU identification was the cause. Wisteria preserves the
failed attempt for review before making that change.

Attr and Acl depend on the target filesystem's extended-attribute support.
The ACL suite's documented `cp.run` failure results from the temporary
Coreutils `cp` lacking its later ACL support. The recipe checks the failed
commands, the expected missing ACL on the recursive preserved copy and
the full suite accounting before accepting this limited failure. The two
upstream NFS tests expect failure because their NFS prerequisites are
unavailable in the chroot. Other failures block installation. Libcap
exercises Linux capability interfaces and Libxcrypt builds the modern
shared-library ABI (`libcrypt.so.2`) with the book's selected strong and
traditional Glibc hashes. The optional obsolete ABI build is unnecessary
for the pinned source-built base system. The Man-pages verifier's expected
set of crypt manual pages changes after Libxcrypt installs its own pages.

Shadow establishes users and groups, shadow password databases and the
YESCRYPT password hashing default. The managed build stays an isolated
chroot, so Wisteria defers the interactive root password selection in
§8.30.3 until a future login-enabled configuration. The recipe locks the
root password explicitly and verifies protected account database metadata
without exposing password fields. It preserves the `tester` identity for
Gawk, GCC and later test suites. Gawk includes the book's optional formatted
documentation for the learning milestone. Its upstream harness may skip
groups for unavailable optional features or locales, with the reason in
the console output.

### Final toolchain test policy

[`binutils-tests.sh`](../profiles/lfs-13.1-systemd/chapter08/binutils-tests.sh)
and [`gcc-tests.sh`](../profiles/lfs-13.1-systemd/chapter08/gcc-tests.sh)
are separately staged by the host runner for their respective recipes.
Each records the real test and log-capture exit statuses and an
independent accounting of the native test harness summaries and detailed
logs. `make -k check` continues across failures to finish the independent
tests, so the completion decision requires the saved reports as well as
command status. Each helper's fingerprint is included in its own package
recipe fingerprint in the receipt.

For final Binutils, the book reports one possible gprofng failure. The
pinned release's reference log identifies `tmpdir/gp-gmon`, which the
initial Wisteria attempt reproduced. The classifier requires the exact
profiler result and corroborating PIE mapping and ELF evidence before
accepting that disposition. An unexplained failure requires review of
the testcase and its detailed log before installation. GCC uses the
previously created unprivileged `tester`
account for the full suite. Its helper retains the upstream
`test_summary -t` output as a report and checks the merged DejaGNU results.
The book lists particular GCC failures, many related to enabling PIE and
SSP by default, and a CPU-dependent case for systems without AVX512. The
classifier also accounts for exact additional failures and two nested
plugin diagnostic clusters recorded in the [LFS 13.1 GCC reference test
log][gcc-reference-log]. It requires supporting evidence such as the
successful compilation associated with a failed assembly assertion or
the exact diagnostic cluster from an intentional plugin crash.
`RUNTESTFLAGS=--verbose` retains the signal evidence for the hardware case
while keeping the full upstream test selection. The classifier matches the
deliberate AddressSanitizer mmap failure message to its exact passing test
context before treating it as ordinary test output. Unclassified failures,
missing or inconsistent summaries and unexplained make errors stop the
transaction in either compiler package.

The post-install verifier exercises native assembler, archive and linker
operations and shared libraries, then compiles programs using the final
GMP, MPFR and MPC interfaces. Its filesystem probes exercise extended
attributes, ACLs and capabilities on disposable probe files. Additional
checks verify the modern Libxcrypt interface, protected Shadow account
databases and Gawk's native arithmetic and links. After GCC installation
the recipe saves the book's detailed compilation and linker sanity logs.
A fresh native verifier additionally checks the installed GCC and G++
toolchain paths, startup objects, default PIE and SSP hardening, debugger
auto-load configuration and link-time optimization through a static probe
archive. All eleven Phase 3 packages, including the final GCC installation,
have passed their native verification.

## Phase 4 package instructions and verification

The next 16 packages install final terminal and text utilities, libraries
used by subsequent native applications, the complete Perl interpreter,
and GNU Autotools. Follow the book's order, with each package using the
final C/C++ compiler and the libraries already installed in earlier phases.

| Step | Package and recipe | Book's checks and implementation policy |
| --- | --- | --- |
| `08-33-ncurses` | [Ncurses 6.6](../profiles/lfs-13.1-systemd/chapter08/ncurses.sh) | Stage installation with `DESTDIR`, safely replace the mapped library, and exercise the native wide-character API and terminfo database after installation. [§8.33][ncurses] |
| `08-34-sed` | [Sed 4.10](../profiles/lfs-13.1-systemd/chapter08/sed.sh) | Build HTML documentation and run `make check` as `tester`. [§8.34][sed] |
| `08-35-psmisc` | [Psmisc 23.7](../profiles/lfs-13.1-systemd/chapter08/psmisc.sh) | `make check` with DejaGNU reports. Native probes operate on the managed PID namespace. [§8.35][psmisc] |
| `08-36-gettext` | [Gettext 1.0](../profiles/lfs-13.1-systemd/chapter08/gettext.sh) | `make check` with its component suites, then native catalog and translation-tool checks. [§8.36][gettext] |
| `08-37-bison` | [Bison 3.8.2](../profiles/lfs-13.1-systemd/chapter08/bison.sh) | `make check`, preserve the Automake and Autotest reports, then generate and compile a parser. [§8.37][bison] |
| `08-38-grep` | [Grep 3.12](../profiles/lfs-13.1-systemd/chapter08/grep.sh) | Suppress the obsolete wrapper warning as prescribed, run `make check`, and verify matching behavior. [§8.38][grep] |
| `08-39-bash` | [Bash 5.3](../profiles/lfs-13.1-systemd/chapter08/bash.sh) | Use installed Readline; run `make tests` under Expect as `tester` with a pseudoterminal. [§8.39][bash] |
| `08-40-libtool` | [Libtool 2.6.2](../profiles/lfs-13.1-systemd/chapter08/libtool.sh) | `make check` and verify native shared-library support; remove the test-only static Libltdl archive. [§8.40][libtool] |
| `08-41-gdbm` | [GDBM 1.26](../profiles/lfs-13.1-systemd/chapter08/gdbm.sh) | `make check` with compatibility DBM support and a native database round trip. [§8.41][gdbm] |
| `08-42-gperf` | [Gperf 3.3](../profiles/lfs-13.1-systemd/chapter08/gperf.sh) | `make check` with generated output comparisons, then compile a generated lookup function. [§8.42][gperf] |
| `08-43-expat` | [Expat 2.8.3](../profiles/lfs-13.1-systemd/chapter08/expat.sh) | `make check`, include the optional HTML documentation, and exercise XML parsing. [§8.43][expat] |
| `08-44-inetutils` | [Inetutils 2.8](../profiles/lfs-13.1-systemd/chapter08/inetutils.sh) | Apply the book's Telnet compiler fix, configure the selected client utilities and run `make check` in private UTS and network namespaces. [§8.44][inetutils] |
| `08-45-less` | [Less 704](../profiles/lfs-13.1-systemd/chapter08/less.sh) | `make check` and verify the installed pager and helper programs. [§8.45][less] |
| `08-46-perl` | [Perl 5.44.0](../profiles/lfs-13.1-systemd/chapter08/perl.sh) | Build with threads, shared Libperl and the installed compression libraries; run `make test_harness` with the selected worker count. [§8.46][perl] |
| `08-47-autoconf` | [Autoconf 2.73](../profiles/lfs-13.1-systemd/chapter08/autoconf.sh) | `make check` with Autotest accounting, then generate and execute a configuration script. [§8.47][autoconf] |
| `08-48-automake` | [Automake 1.18.1](../profiles/lfs-13.1-systemd/chapter08/automake.sh) | Parallel `make check` with the selected job count; verify the native configure and Makefile generation pipeline. [§8.48][automake] |

### Library and shell replacement boundaries

The current shell can have the temporary Ncurses shared library mapped into
memory. The recipe installs the final version into a temporary destination
inside its source directory, adjusts the staged header to use the wide ABI,
then copies the staged installation with `--remove-destination` as specified
in §8.33. Unlinking the old destination first lets existing processes keep
using their mapped inode until they exit. New processes load the final ABI 6
libraries. The non-wide linker and pkg-config names point to the wide
libraries, so programs built against those names use the matching header
layout. The optional documentation is included. The conditional ABI 5 build
for binary-only or LSB compatibility is unnecessary for this source-built
milestone. Ncurses' separate debug library variant is disabled as prescribed
in the book. The milestone's overall symbol-retention policy remains in
effect. Its upstream interactive post-installation tests are described in
`test/README` in the pinned archive. Automated native probes exercise the
installed library and terminfo interfaces in a fresh chroot.

Bash uses the final Readline library from Phase 2. Its test suite requires
a non-root account controlling a terminal, so Expect spawns the test command
with a pseudoterminal in the managed chroot under `tester`. The pinned
instruction uses `C.UTF-8` to exercise the shell's multibyte behavior. The
runner leaves the recipe shell normally after installing Bash to preserve
its source cleanup and log collection, then invokes the installed Bash in
a new chroot process. This serves the purpose of the book's manual shell
restart while keeping the sanitized environment and checkpoint transaction.

### Language, networking and build-system tests

Inetutils' upstream `hostname` and `ifconfig` tests exercise kernel state.
A filesystem chroot with private mount and PID namespaces still shares the
host's hostname and network interfaces. The recipe runs these tests in
additional private UTS (hostname) and network namespaces, bringing up only
their own loopback interface before invoking the book's test command. This
retains the local test prerequisites without modifying the WSL host's state.

Perl's final version uses the already installed Zlib and Bzip2 libraries and
separates the core, locally installed and vendor module directories. Its
shared and threaded build supports both the native interpreter and programs
that embed it. The upstream harness can use parallel testing workers through
`TEST_JOBS`. Wisteria derives that count from the selected `-Jobs` value to
fit the same resource budget as the surrounding build. Automake's test
invocation likewise uses the selected job count, as the book permits.

The recipes capture applicable suite output and the real command and log
capture statuses, along with native report files and aggregate results.
Grep and Libtool check the expected case identities against the reference
results and compare individual statuses with the native harness totals.
Bash's harness can return success while printing differing output, so its
recipe accounts for every registered group and accepts only the exact
known diagnostic differences. The missing BIG5 and SJIS locale cases and
the core-file limit case also require matching environment evidence.
Gperf saves the generated output and expected files for direct comparison.
Perl retains the TAP summary and a per-file harness state record. Use the
release reference logs alongside the pinned source and actual diagnostics
when reviewing results. Unexpected outcomes stop installation with the
preceding package checkpoint retained. [LFS 13.1 build logs][reference-logs]

The fresh Phase 4 verifier checks programs, library and header interfaces,
and generated output. In particular it exercises native pattern matching,
terminal APIs, message catalog generation, parser generation,
shared-library loading, database and XML operations, the final Perl modules,
and native configuration and Makefile generation. At the final Automake
boundary it also delegates checks for all previous packages to the existing
verifiers. All 16 Phase 4 installations passed native verification.

## Phase 5 package instructions and verification

The next 11 packages supply native libraries, replace Chapter 7's
temporary Python and install the Python build tools required by later
Chapter 8 packages. The recipe order is important because each wheel
must be built with the tools already installed in the target.

| Step | Package and recipe | Book's checks and implementation policy |
| --- | --- | --- |
| `08-49-openssl` | [OpenSSL 4.0.1](../profiles/lfs-13.1-systemd/chapter08/openssl.sh) | Build shared libraries with dynamic Zlib. Capture `make test` using the selected harness jobs. [§8.49][openssl] |
| `08-50-libelf` | [Libelf from Elfutils 0.195](../profiles/lfs-13.1-systemd/chapter08/libelf.sh) | Build and install Libelf only. Review all `make -k check` results from Elfutils. [§8.50][libelf] |
| `08-51-libffi` | [Libffi 3.8.0](../profiles/lfs-13.1-systemd/chapter08/libffi.sh) | Run `make check` with native CPU tuning and verify a call through the shared library. [§8.51][libffi] |
| `08-52-sqlite` | [SQLite 3.53.4](../profiles/lfs-13.1-systemd/chapter08/sqlite.sh) | Verify the documentation ZIP and enable FTS4, FTS5 and the book’s feature flags. Check an in-memory database. [§8.52][sqlite] |
| `08-53-mpdecimal` | [mpdecimal 4.0.1](../profiles/lfs-13.1-systemd/chapter08/mpdecimal.sh) | Run `make check_local` and exercise decimal arithmetic in C and C++. [§8.53][mpdecimal] |
| `08-54-python` | [Python 3.14.7](../profiles/lfs-13.1-systemd/chapter08/python.sh) | Verify the OpenSSL patch and HTML manual archive, build the optimized interpreter and run `make test` with a 120-second per-test timeout. [§8.54][python] |
| `08-55-flit-core` | [Flit-Core 4.0.2](../profiles/lfs-13.1-systemd/chapter08/flit-core.sh) | Bootstrap the wheel build backend from its source tree. [§8.55][flit-core] |
| `08-56-packaging` | [Packaging 26.3](../profiles/lfs-13.1-systemd/chapter08/packaging.sh) | Build with Flit-Core and check version and requirement parsing. [§8.56][packaging] |
| `08-57-wheel` | [Wheel 0.48.0](../profiles/lfs-13.1-systemd/chapter08/wheel.sh) | Build with Flit-Core and check the wheel command. [§8.57][wheel] |
| `08-58-setuptools` | [Setuptools 84.0.0](../profiles/lfs-13.1-systemd/chapter08/setuptools.sh) | Use the source tree’s own backend and check the installed build interface. [§8.58][setuptools] |
| `08-59-meson` | [Meson 1.12.0](../profiles/lfs-13.1-systemd/chapter08/meson.sh) | Build with Setuptools, install shell completions, and configure, compile and test a local project. [§8.59][meson] |

### Native libraries and the final interpreter

OpenSSL uses the selected job count for its test harness. The book
mentions `30-test_afalg.t`, `c_rehash` and the engines directory.
The pinned 4.0.1 archive omits these entries. The recipe checks the
registered test files and the verifier checks the installed provider
module directory. The `openssl rehash` subcommand supplies rehashing.
Libelf's `make -k check` builds and tests additional Elfutils components,
but installation is limited to the shared ELF library, headers and
pkg-config metadata. Libffi uses the book's native CPU setting for the
current WSL2 machine. Its generated code depends on that machine's CPU
features. [OpenSSL][openssl] · [Libelf][libelf] · [Libffi][libffi]

The SQLite source archive has no upstream suite. The native checks exercise
the configured SQL features, including full-text search. The runner checks
the separate documentation archive before unpacking it. The mpdecimal
recipe uses the local tests, and its final libraries provide decimal
arithmetic for Python. [SQLite][sqlite] · [mpdecimal][mpdecimal]

Python uses the exact OpenSSL 4 patch, the system Expat library and
profile-guided optimization. It installs the bundled pip and optional
HTML documentation. The optional `/etc/pip.conf` suppresses the expected
root-user warning and automatic pip version checks in the managed chroot.
The test harness uses the selected worker count and the book's per-test
timeout. It saves the JUnit report and runs inside a private network
namespace with only loopback enabled for local socket tests. This keeps
the suite from reaching external services. Review final outcomes after
automatic retries. The book identifies
`test_urllib2` and `test_urllibnet` as possible name-resolution failures in
the unfinished system. [Python][python]

### Local Python wheels and Meson

The five Python packages use [`python-wheel.sh`](../profiles/lfs-13.1-systemd/chapter08/python-wheel.sh)
to build a wheel from verified source with `pip3 wheel`. The helper
disables build isolation, dependency fetching and caching.
The install command uses `--no-index --find-links dist` so it resolves the
package from the local wheel directory. Flit-Core bootstraps itself and
builds Packaging and Wheel. Setuptools bootstraps its own backend and
builds Meson. The pinned Setuptools 84.0.0 archive supplies
`_distutils_hack` and `setuptools`. The book's inventory also lists
`pkg_resources`, which is absent from that archive.

The book provides no suite commands for the four Python packages and
Meson's full suite requires additional packages outside LFS. The native
verifier exercises installed interfaces and builds a small C project with
Meson and Ninja. This also checks that a later package can use the newly
installed build tools in the clean chroot. [Flit-Core][flit-core] ·
[Packaging][packaging] · [Wheel][wheel] · [Setuptools][setuptools] ·
[Meson][meson]

## Phase 6 package instructions and verification

The next 15 packages replace temporary tools and add the utilities used
to manage modules, networks, archives and documentation. Read each book
section alongside its recipe. The [Phase 6 verifier](../profiles/lfs-13.1-systemd/chapter08/verify-phase6.sh)
checks the installed tools in a fresh chroot.

| Step | Recipe | Tests and native checks |
| --- | --- | --- |
| `08-60-kmod` | [Kmod 34.2](../profiles/lfs-13.1-systemd/chapter08/kmod.sh) | Check the module command links and create a Libkmod context. [§8.60][kmod] |
| `08-61-coreutils` | [Coreutils 9.11](../profiles/lfs-13.1-systemd/chapter08/coreutils.sh) | Run root and tester suites, check multibyte text and the relocated chroot command. [§8.61][coreutils] |
| `08-62-diffutils` | [Diffutils 3.12](../profiles/lfs-13.1-systemd/chapter08/diffutils.sh) | Run both suites and compare a unified diff. [§8.62][diffutils] |
| `08-63-findutils` | [Findutils 4.11.0](../profiles/lfs-13.1-systemd/chapter08/findutils.sh) | Run the tester suites and check NUL-delimited paths and the locate database location. [§8.63][findutils] |
| `08-64-groff` | [Groff 1.24.1](../profiles/lfs-13.1-systemd/chapter08/groff.sh) | Build serially, run the suite and render a paragraph. [§8.64][groff] |
| `08-65-grub` | [GRUB 2.14](../profiles/lfs-13.1-systemd/chapter08/grub.sh) | Install BIOS and x86-64 UEFI modules and build two disposable images. [§8.65][grub] |
| `08-66-gzip` | [Gzip 1.14](../profiles/lfs-13.1-systemd/chapter08/gzip.sh) | Run the suite and verify compression, integrity and extraction. [§8.66][gzip] |
| `08-67-iproute2` | [IPRoute2 7.1.0](../profiles/lfs-13.1-systemd/chapter08/iproute2.sh) | Check the namespace path and read the loopback interface with netlink. [§8.67][iproute2] |
| `08-68-kbd` | [Kbd 2.10.0](../profiles/lfs-13.1-systemd/chapter08/kbd.sh) | Run Autotest and read the installed US keymap. [§8.68][kbd] |
| `08-69-libpipeline` | [Libpipeline 1.5.8](../profiles/lfs-13.1-systemd/chapter08/libpipeline.sh) | Compile a C program that runs two commands in a pipeline. [§8.69][libpipeline] |
| `08-70-make` | [Make 4.4.1](../profiles/lfs-13.1-systemd/chapter08/make.sh) | Run the regression suite as tester and build a dependent target. [§8.70][make] |
| `08-71-patch` | [Patch 2.8](../profiles/lfs-13.1-systemd/chapter08/patch.sh) | Run the suite and apply a unified diff. [§8.71][patch] |
| `08-72-tar` | [Tar 1.35](../profiles/lfs-13.1-systemd/chapter08/tar.sh) | Check all test groups and round-trip a named ACL. [§8.72][tar] |
| `08-73-texinfo` | [Texinfo 7.3](../profiles/lfs-13.1-systemd/chapter08/texinfo.sh) | Run the recursive suites and read a generated Info manual. [§8.73][texinfo] |
| `08-74-vim` | [Vim 9.2.1025](../profiles/lfs-13.1-systemd/chapter08/vim.sh) | Run serial tests as tester and edit a local file using the system vimrc. [§8.74][vim] |

### Build choices and isolation

- Kmod uses the final Meson and Ninja. Its suite needs raw kernel
  headers. The GRUB suite needs additional packages, IPRoute2 lacks a
  working suite and Libpipeline requires Check. Their recipes record
  the reason and the native verifier exercises the installed interfaces.
- GRUB builds the book's i386-pc and x86_64-efi targets in sequence.
  The second configure follows a clean build tree. Both sets of modules
  stay in the target. The verifier uses `grub-mkimage` on local files.
  Chapter 10 covers deployment.
- Coreutils uses the internationalization patch, regenerates the build
  files and runs the root suite before the tester suite. For this recipe
  the [chroot launcher](../bootstrap/run-in-chroot.sh) supplies a private
  tmpfs at `/dev` with standard character devices and private terminals.
  The upstream disk seek and loop mount tests can skip when the devices
  are absent. The temporary `dummy` group gives tester supplementary
  membership. A cleanup trap removes it, and the verifier checks that
  both its name and GID 102 are free.
- Groff uses `PAGE=letter`. A later `/etc/papersize` setting can override
  the default. IPRoute2 installs its default tables in `/usr/share/iproute2`
  and Texinfo installs its XS modules under `/usr/lib/texi2any/XS_extension`.
  These paths follow the pinned Makefiles and release logs. Texinfo's
  optional TeX installation is outside the base system.
- The Coreutils, Kbd and Tar recipes check their additional patches
  against the release manifest before applying them. All 15 archives
  and three patches matched the cached inputs on `build-001`.

### Suite evidence

[Phase 6 test capture](../profiles/lfs-13.1-systemd/chapter08/phase6-tests.sh)
preserves the console, exit codes and individual reports for Diffutils,
Gzip, Kbd, Patch and Texinfo. It reconciles Automake's aggregate totals
with the individual verdicts and checks all 89 numbered Kbd unit tests.
The [release test logs][phase6-reference] provide the expected group
sizes. A skip remains visible in the summary.

Findutils allows the documented `test-regex-el` fastmap mismatch and Groff
allows the named `neqn-smoke-test.sh` failure. Tar checks all 244 groups
and accounts for the filesystem-dependent capability test. Vim runs
with a UTF-8 locale and a private pseudo-terminal. Its
binary transcript goes directly to `vim-test.log`. The pinned harness
provides the totals because the reference uses an earlier patch level.
Only the two editor cases named by the book can qualify for acceptance.
The recipe also requires both indentation and syntax checks.


## Phase 7 package instructions and verification

These eight recipes finish the Chapter 8 package list. The
[Phase 7 verifier](../profiles/lfs-13.1-systemd/chapter08/verify-phase7.sh)
delegates earlier checks to Phase 6, then checks each requested
installation in a fresh chroot.

| Step | Recipe | Tests and native checks |
| --- | --- | --- |
| `08-75-markupsafe` | [MarkupSafe 3.0.3](../profiles/lfs-13.1-systemd/chapter08/markupsafe.sh) | Build a native wheel and check the C extension and HTML escaping. [§8.75][markupsafe] |
| `08-76-jinja2` | [Jinja2 3.1.6](../profiles/lfs-13.1-systemd/chapter08/jinja2.sh) | Build a pure Python wheel and render a template with automatic escaping. [§8.76][jinja2] |
| `08-77-systemd` | [Systemd 261.2](../profiles/lfs-13.1-systemd/chapter08/systemd.sh) | Run Meson tests, install manuals, initialize the target identity and apply presets offline. [§8.77][systemd] |
| `08-78-dbus` | [D-Bus 1.16.2](../profiles/lfs-13.1-systemd/chapter08/dbus.sh) | Run six base tests and check the shared machine ID, socket unit and message API. [§8.78][dbus] |
| `08-79-man-db` | [Man-DB 2.13.1](../profiles/lfs-13.1-systemd/chapter08/man-db.sh) | Run three suites and render an installed systemd manual. [§8.79][man-db] |
| `08-80-procps-ng` | [Procps-ng 4.0.7](../profiles/lfs-13.1-systemd/chapter08/procps-ng.sh) | Run the tester suites and check the process library and ps. [§8.80][procps-ng] |
| `08-81-util-linux` | [Util-linux 2.42.2](../profiles/lfs-13.1-systemd/chapter08/util-linux.sh) | Run the unprivileged harness and verify the filesystem tools and libraries. [§8.81][util-linux] |
| `08-82-e2fsprogs` | [E2fsprogs 1.47.4](../profiles/lfs-13.1-systemd/chapter08/e2fsprogs.sh) | Check all 407 cases, install the Info manuals and inspect a disposable ext4 image. [§8.82][e2fsprogs] |

### Template dependencies and service setup

The two wheel builds use the installed backends and local sources.
MarkupSafe's recipe requires a CPython 3.14 x86-64 wheel because its
build can fall back to pure Python. Jinja2 reuses the earlier wheel
helper. Its isolated build metadata requests `flit_core<4`. The book's
`--no-build-isolation` procedure instead uses the installed Flit-Core
4.0.2. The verifier checks the imported modules, wheel tags and actual
escaping. Systemd uses Jinja2 to generate files during compilation.

Systemd's release build substitutes the existing video group in udev
rules, removes references to the unavailable sgx group and sets the KVM
mode to 0660. The recipe creates the book's minimal `/etc/os-release`
for tests and verifies the separate man-page archive before unpacking it.
The target gets its own `/etc/machine-id`. Both identity setup and
`systemctl preset-all` use `--root=/` inside the chroot. Presets create
unit links on disk. D-Bus links `/var/lib/dbus/machine-id` to the same file.

### Test isolation and acceptance

The [launcher](../bootstrap/run-in-chroot.sh) supplies a private
`/dev` without block or loop devices and read-only sysfs for Systemd,
Util-linux and E2fsprogs. Systemd's tests get a second mount namespace
as prescribed by LFS. A separate network namespace and UTS namespace
isolate interface, route and hostname changes. The test shell raises
its own loopback and mounts a read-only sysfs view for that namespace.

- Systemd saves the registered tests, Meson results and original suite
  logs before retrying a `test-copy` timeout alone. The classifier
  checks the three documented chroot failures by name and diagnostic.
  It also recognizes the exact missing `/dev/kmsg` assertion in
  `test-namespace` when the private device tree excludes that interface.
  Other failures stop the step for review.
- D-Bus uses Meson's `nofallback` mode to prevent fetching GLib. The
  six available base tests must all pass. Man-DB checks 53 individual
  results across its program and manual suites.
- Procps-ng runs as `tester`. If the documented process-accounting
  failure interrupts Make, the recipe completes the standalone suite
  separately. The saved DejaGNU summaries and detailed results must
  agree. Util-linux runs only its unprivileged suite, uses a temporary
  empty fstab when needed and removes that placeholder on exit. A
  failure in the named inotify case requires the saved diagnostic.
- E2fsprogs runs the default `make check` on ext4. Its two loop-device
  tests must report their upstream no-device skips. The classifier
  compares named results with marker files because one device-mapper
  skip also writes an `.ok` marker. The native probe creates, checks and
  reads a regular-file image in private staging without mounting it.
  The recipe installs both Info manuals and keeps the release's default
  ext4 feature list.

The [release test logs][phase6-reference] provide comparison data.
The private device tree and WSL kernel can change which tests run.
The recorded summaries distinguish skips from successful checks.


## Phase 8 final cleanup and debugging symbols

Run the finalization command from Windows PowerShell once all 80
packages are verified. It uses the same named build and workspace
lock as the package runner.

```powershell
.\bootstrap\finish-system.ps1 -BuildName build-001 -Jobs 4
```

[`finish-system.ps1`](../bootstrap/finish-system.ps1) passes
`--finalize` to [`build-system.sh`](../bootstrap/build-system.sh).
The package command stops at the Phase 7 boundary until finalization.
After finalization either launcher verifies the cleaned system again.

### What the transaction changes

1. Reverify the 80 packages and the Chapter 7 handoff. The
   [symbol inventory](../bootstrap/section4-symbols.sh) uses the host's
   `readelf` to inspect `.debug_info`, `.debug_line` and `.symtab` in
   GCC, Glibc, Libstdc++, Libpython and Libsystemd. It hashes the sorted
   paths and contents of the native ELF files and archives under
   `/usr/bin`, `/usr/sbin`, `/usr/lib` and `/usr/libexec`. The temporary
   compiler paths are excluded because the book removes them. This
   preserves binaries as installed, including Vim's already stripped
   executables.
2. Save an unmounted rollback checkpoint. Publish `stage=cleaning`,
   `active-step=08-85-cleanup`, the archive digest and the original
   binary inventory digest before starting the [cleanup script](../profiles/lfs-13.1-systemd/chapter08/cleanup.sh).
3. Follow [LFS §8.85][cleanup] inside the chroot. Empty `/tmp` including
   hidden entries, delete Libtool `.la` files under `/usr/lib` and
   `/usr/libexec`, and remove the temporary `x86_64-lfs-linux-gnu`
   compiler paths. The final compiler uses `x86_64-pc-linux-gnu`.
   Use `userdel -r tester` to remove the temporary account and home.
   Shadow manages its own historical database backups.
4. Recheck all 80 packages in a fresh chroot. The ACL and Tar probes
   use the permanent `nobody` account. The Shadow probe checks a single
   command with an explicit shell while retaining the account's disabled
   login shell. The [cleanup verifier](../profiles/lfs-13.1-systemd/chapter08/verify-cleanup.sh)
   checks for remaining files, live account entries, temporary IDs and
   group memberships. After unmounting, compare the native inventory
   with its original digest and recheck the source and backup hashes.
5. Flush the target and publish `stage=ready` with the 80 package
   records, `symbols-sha256` and the separate `completed=08-85-cleanup`
   fingerprint. Only then discard the rolling archive. The permanent
   Chapter 7 backup remains available for an explicit reset.

### Phase 8 acceptance checks

The read-only inventory on `build-001` found 66 direct children of
`/tmp`, 77 Libtool archives and 11 temporary compiler paths. All five
sample binaries contained the three required sections. All 80 recipe
fingerprints still matched the Phase 7 receipt. These are pre-cleanup
observations.

For runtime validation, interrupt the cleanup before commit and run
`build-system.ps1` to restore the 80-package boundary. Confirm that the
temporary entries, tester account and original receipt return. Repeat
`finish-system.ps1` to finish the transaction. Compare the two native
inventory digests, check the absence of the temporary paths and verify
that a healthy rerun leaves the ready receipt unchanged. The attempt
log is `logs/section4/08-85-cleanup.<attempt>.log`.

### Observed Phase 8 validation

#### Controlled interruption and rollback

Stage `section4.u9AReSsK.log` verified all 80 packages and saved a
5,408,215,040-byte rollback archive owned by root with mode 0600.
Its SHA-256 matched the active receipt
`669c8c08116b6d6a9a820d9b658d2f2d2f8ba5227120d3445be3cdfef3ce4141`.
The archive included the 66 temporary entries, 77 Libtool files,
11 compiler paths and tester's home, with staging excluded.

In `08-85-cleanup.XPSp2et8.log` a temporary probe sent SIGTERM after
all four cleanup operations. The worker exited with status 143 before
commit. The receipt showed `stage=cleaning` and
`active-step=08-85-cleanup`. The temporary entries, old compiler,
Libtool archives and live tester account were absent. The workspace
lock was free and all private mounts were released. The original
cleanup script was restored with SHA-256
`e59d049bf749a82dfd2290a870eaff831504ec4fa951f4bd5198d52b89a9bf64`.

The package runner restored the checkpoint in
`section4.vbSZhALh.log` and reverified all 80 installations. The
89-line receipt returned to `stage=building` with the original SHA-256
`2d59c35f351c007b3197e35d99ed42099709d20f2a238dcf918c74034ecd8d9e`.
Independent fingerprints of paths, contents, ownership, permissions
and modification times matched for all five groups.

| Restored group | Entries checked |
| --- | ---: |
| Temporary tree including `/tmp` | 79 |
| Tester home and history file | 2 |
| Account databases and their backups | 10 |
| Libtool archives | 77 |
| Temporary compiler trees and drivers | 947 |

The restored inventory matched the original native binary digest.
The runner discarded the rolling archive and stopped at the package
boundary.

#### Final cleanup and repeat verification

Stage `section4.PPSMIUMH.log` and cleanup log
`08-85-cleanup.Ai8WXhh4.log` each recorded 80 native package checks.
The cleanup left `/tmp` empty and removed the 77 Libtool archives and
11 compiler paths. The tester account, private group, home and live
UID/GID 101 entries were gone. Shadow reported that the tester mail
spool was absent, matching the pre-cleanup inventory. The native GCC
directories, compiler links and LTO plugin remained usable.

The 2,489 ELF files and 35 archives retained their combined SHA-256
`140189f5437747c5b43937e49104801784b013bf2e9fa90d9295c9a7856bc0c4`.
GCC, Glibc, Libstdc++, Libpython and Libsystemd each retained
`.debug_info`, `.debug_line` and `.symtab`. The 91-line ready receipt
recorded the inventory and the separate cleanup fingerprint with no
active step or checkpoint.

Both `finish-system.ps1` in `section4.DPSPLems.log` and
`build-system.ps1` in `section4.CoCZe81b.log` verified the cleaned
target and all 80 packages. Neither started a new transaction. The
receipt's inode, size, modification time and SHA-256 stayed unchanged.
Its digest was
`9f0d8a012e48b12db99ca8b98848008a58558530504e501512dfa09257c59350`.
All 80 recipe fingerprints, 94 source checksums, the Chapter 7 receipt
and the permanent backup hash matched. The lock was free and no
checkpoint, staging directory, extracted sources or build mounts
remained. Chapter 9 starts from this boundary.

## Progress, rolling recovery and logs

The working rootfs and the permanent Chapter 7 backup belong to the same
named build; the compressed backup remains available throughout Chapter 8.

```text
/var/lib/wisteria/builds/build-001/
├── section1.state
├── section2.state
├── section3.state
├── section3-ready.tar.xz
├── section4.state
├── section4-checkpoint.tar         present during a package or cleanup
├── logs/
│   └── section4/
│       ├── section4.<attempt>.log
│       └── 08-05-glibc.<attempt>/
│           ├── build.log
│           └── test-results/
│               └── glibc/
│                   ├── status.txt
│                   ├── environment.txt
│                   ├── make-check.log
│                   ├── tests.sum
│                   ├── individual-results.tar
│                   ├── initial-failures/
│                   └── retries/
└── rootfs/
```

Actual report files depend on how far an attempt progressed. The runner
copies test artifacts from its private staging location before discarding
successful or failed package work. An interrupted invocation can also
preserve surviving artifacts into a separate recovery log directory.

For Phase 2, each `08-NN-package.<attempt>/build.log` captures its recipe
and verification output. The associated `test-results/` directory contains
the package's suite log, such as `make-check.log`, `make-test.log` or
Bzip2's `make-and-test.log`. Where the harness provides structured
results, its `status.txt`, copied native reports and result summaries
record suite completion and failures. Xz preserves its `tests/` logs,
Automake packages retain their individual reports, Tcl and Expect record
their test summaries, DejaGNU saves `.sum` and `.log` files, and Pkgconf
preserves Meson's JSON, registered test list and result decision. The
Ninja bootstrap and Readline's lack of an upstream suite have their own
status evidence. If a later recipe stops inside its
source tree before copying native reports, the runner also preserves the
available harness and configure logs in `partial-native-results/` beside
`test-results/`, including on a later checkpoint-recovery attempt.

For Phase 3, the mathematical library recipes retain their individual
Automake `.trs` and `.log` results and aggregated test accounting. Attr,
Acl, Libxcrypt and Gawk likewise preserve the relevant native test evidence.
Binutils and GCC preserve dedicated `binutils/` and `gcc/` directories
within `test-results/`; these contain test-suite command logs, captured
statuses, native `.sum` and `.log` files, and their classified summaries.
GCC also records the upstream summary, platform details and the installed
compiler's sanity logs under `test-results/sanity/`.

Phase 4 preserves applicable Automake, Autotest and DejaGNU reports,
Bash's Expect transcript, the generated Gperf comparison artifacts, and
Perl's test-harness transcript. Interrupted availability depends on each
harness's output as the run progresses.

Phase 5 preserves the OpenSSL TAP transcript, Elfutils and Libffi
reports, mpdecimal's local test output, the Python test log and JUnit
XML, and each locally built wheel with its two pip transcripts.

The Section 4 receipt links to the unchanged Section 3 ready receipt and
its permanent backup SHA-256. It pins the complete Chapter 8 package plan,
the ordered completed recipe fingerprints, and the active step and
checkpoint digest when a recipe is underway. The Glibc, Binutils and GCC
completion fingerprints additionally cover each one's test classification
script. Each of the five Python wheel recipes also includes the shared
wheel helper's fingerprint. Jinja2 uses the same helper and fingerprint
rule. Phase 6 fingerprints include the shared
test helper for the five recipes that use it.

For each package, the runner creates a complete uncompressed rolling
checkpoint of the unmounted filesystem using the same proven ext4
checkpoint procedure as earlier stages. It then records the active step,
runs the build and its tests in chroot, preserves test evidence, cleans
the extracted and staged work, and performs native verification. All
mounts must be released and the target flushed before the completion
receipt is written and the rolling archive discarded. This simple
checkpoint format trades storage and copying time for recovery at
individual package boundaries; its size grows with the Chapter 8 system.

If a package fails or a build is interrupted, rerun `build-system.ps1`.
The runner verifies the saved checkpoint digest, restores the preceding
target into a clean sibling directory and replaces it at the original
absolute path. Earlier successful package records remain committed, and
the failed package is retried from fresh sources. Healthy reruns verify
the installed prefix without rebuilding it. The Phase 1 boundary retains
`stage=building` with three completed records. The verified Phase 2 and
Phase 3 boundaries contain 19 and 30 completed records respectively. The
Phase 4 boundary contains 46 completed records. Phase 5 requires 57
and Phase 6 requires 72. Phase 7 requires all 80 package records.
Each completed phase has an inactive step and no rolling checkpoint.
Phase 8 uses a separate cleanup record. An interrupted cleanup restores
the checkpoint before verifying the package prefix. The package launcher
stops at that restored boundary. The finalization launcher retries cleanup.

Inspect the receipt and logs from Windows:

```powershell
wsl -d WisteriaBuild -u root --exec cat /var/lib/wisteria/builds/build-001/section4.state
wsl -d WisteriaBuild -u root --exec ls -lt /var/lib/wisteria/builds/build-001/logs/section4
```

### Explicitly restore the Chapter 7 starting point

Use the reset command only when intentionally restarting Chapter 8's
filesystem progress. Ordinary package failures use the rolling checkpoint
recovery above.

```powershell
.\bootstrap\restore-bootstrap.ps1 -BuildName build-001 -WhatIf
.\bootstrap\restore-bootstrap.ps1 -BuildName build-001
```

The reset uses PowerShell's confirmation prompt because it replaces the
target's installed Chapter 8 files. `-WhatIf` previews the operation.
The command retains the original permanent backup, earlier receipts,
and external build logs. It saves the existing Section 4 receipt in its
log directory before publishing `stage=restoring-bootstrap`, with no
completed package records or active checkpoint.

[`section4-reset.sh`](../bootstrap/section4-reset.sh) verifies the original
backup SHA-256 and XZ integrity and restores it into the private sibling
`.section4-restore`. The extracted filesystem receives its recorded numeric
owners, exact modes, hardlinks, symlinks, ACLs and extended attributes.
The runner compares its complete file set and ordinary metadata against
the archive and verifies its source inputs. Once validated, it replaces
rootfs at the original path using the `.section4-dirty` displaced-tree
boundary and clears any obsolete rolling checkpoint. An interrupted reset
can resume the same procedure. On success, `section4.state` returns to
`stage=building` with zero completed Chapter 8 packages. Chapter 8 can
then start again from the verified temporary system.

## Acceptance checks

Phase 1 and its recovery workflows passed runtime validation on
WisteriaBuild using `build-001`. Syntax checks passed for the Bash and
PowerShell scripts, and all 80 plan entries were
checked against the cached archive filenames and extracted directory
names. A read-only handoff check on `build-001` matched its historical
receipt fingerprints and all 20,635 archive members, including file
contents and ordinary metadata, against the untouched Chapter 7 target.
No Section 4 receipt or checkpoint was created during that check.

The following checks form the runtime acceptance path for this phase.

1. Build through Man-pages and Iana-Etc. Verify the installed manual pages,
   exact protocol and service data, two ordered completion records, and
   an inactive receipt. Check source inputs and checkpoint cleanup.
2. Build through final Glibc. Inspect `test-results/glibc/status.txt`, the
   suite summary and any dispositions or retries. The final test decision
   must be accepted before installation. Confirm that the native C and C++
   checks, locales, NSS files, loader paths and UTC timezone checks pass.
3. Inspect the receipt after Phase 1. It must link to the same Chapter 7
   ready receipt and backup, with three completed package fingerprints,
   `active-step=none` and `checkpoint-sha256=none`. No virtual mounts,
   rolling archive, staging or restoration work directories should remain.
4. Rerun the Phase 1 command through `08-05-glibc`. Verify that its checks
   pass and the receipt remains unchanged, with no packages rebuilt.
5. Exercise an interrupted package and confirm recovery preserves the
   earlier records and test evidence before retrying the failed package.
   The permanent backup and Section 3 receipt must remain unchanged.
6. Exercise the explicit confirmed reset on a build whose Chapter 8 work
   can be discarded. Verify that the original backup is restored, the old
   receipt is archived in logs, and the new receipt starts with no completed
   Chapter 8 packages.

### Observed Phase 1 validation

The first three Chapter 8 packages were built on `build-001` with four
jobs. Their logs record recovery from a verification failure, a
controlled recipe interruption, an explicit permanent reset of a
disposable build and the final Glibc test and installation results.

- The initial Man-pages installation succeeded, but verification returned
  status 1 because the upstream build substitutes `6.18` for the
  `(unreleased)` placeholder in the `.TH` header of each representative
  page. The active receipt retained its 3,201,085,440-byte rolling
  checkpoint with SHA-256
  `3c2dab8913139964e1156b64df571dfa32c4ee592483a3468e9f16caf8410071`.
  After correcting the verifier to reproduce that transformation, the
  next invocation restored the checkpoint and retried Man-pages. The
  successful attempt took 11 seconds and verified 3,096 installed
  manual-page entries.
- The Iana-Etc interruption was exercised by temporarily appending commands
  to save a distinct `recovery-probe.txt` after installing both files and
  terminate the recipe with SIGTERM. The attempt exited with status 143.
  The retained 3,214,909,440-byte checkpoint was owned by root with mode
  0600 and independently matched the receipt's SHA-256
  `3e333a6f7b5f698b5412c540f9cacabd159a4c9399765a59967d7becf7ed4e0a`.
  Its contents included the completed Man-pages installation and excluded
  `/etc/services`, `/etc/protocols`, the extracted Iana-Etc directory and
  recipe staging. The private mounts were released and the workspace lock
  was available. The original recipe was restored byte-for-byte with
  SHA-256
  `5e261f94191d8d20822cf87d57bbb079d81755d910e738d67b2ef4dedb2e1fd0`.
- On the next invocation, the runner restored the rolling checkpoint,
  reverified Man-pages without rebuilding it, and preserved the identical
  recovery probe in `08-04-iana-etc-recovery.ty8rd7Qd/test-results`.
  The successful Iana-Etc retry took five seconds and both installed data
  files matched their pinned archive members. The receipt then held two
  completed package records, an inactive step and no rolling checkpoint
  or recipe staging.
- A disposable copy of this two-package build, named
  `build-001-section4-reset-check`, included an independent copy of its
  permanent Chapter 7 archive. The explicit Windows restore command
  reset the copy to the original Chapter 7 boundary and archived its
  previous receipt in `section4-before-restore.Er5dDLHg.state`. The
  restored filesystem matched all 20,635 archive entries by full tar
  content and ordinary metadata comparison and by comparing sorted member
  sets. All 94 restored release inputs matched their pinned MD5 checksums.
  The Chapter 8 data package files were absent, the new receipt recorded
  zero completed packages with an inactive step, and the rolling archive,
  mounts, recipe staging and restore work directories were gone. Earlier
  receipts and the permanent backup SHA-256 matched the original values.
  An independent check also confirmed the main build's two-package
  receipt and installed data were intact. The disposable build was removed
  after verification, and its logs and before/after receipts were saved
  in the main build's `logs/section4/reset-verification.wqTgi5rl/`.
- Final Glibc built, ran its complete test suite, installed, and passed
  its verification in 1,429 seconds. GNU Make returned status 2 because
  of the sole failure, `io/tst-lchmod`, and the log capture returned
  status 0. The detailed output reports that making a mount namespace
  private failed with `EINVAL`. The descriptor check subsequently saw a
  different pathname for the same output file, with identical device and
  inode information. This matches the book's documented chroot failure.
  The accepted test decision permitted installation without a timeout
  retry or an unexplained failure.
- An independent audit matched all 7,375 unique summary records against
  the archived individual result files. The archive contains 7,490
  individual records, including 115 additional passing records. All 591
  `UNSUPPORTED` summary records have Glibc's original exit status 77.
  The only nonpassing result requiring a disposition was `io/tst-lchmod`.
  The complete suite log, summary, individual results and failure output
  are preserved under `08-05-glibc.mQdg57vO/test-results/glibc/`.

| Glibc summary status | Count |
| --- | ---: |
| PASS | 6,767 |
| XFAIL | 16 |
| UNSUPPORTED | 591 |
| FAIL (documented chroot issue) | 1 |
| XPASS | 0 |
| UNRESOLVED | 0 |
| **Total** | **7,375** |

- The fresh native chroot verified C and C++ compilation, linking and
  execution, the Glibc 2.44 loader and `ldd`, NSS account and network
  data, all 34 selected locale character maps, UTC timezone and loader
  configuration. ELF inspection independently confirmed `.debug_info`,
  `.debug_line` and `.symtab` in both `libc.so.6` and the dynamic loader.
- The final Section 4 receipt contains three ordered completed package
  fingerprints, `stage=building`, `active-step=none` and
  `checkpoint-sha256=none`. The Chapter 7 ready receipt and backup kept
  their original SHA-256 values. All 94 cached and target release inputs
  were verified. The 3.1 GiB rootfs has no extracted Glibc tree, staging
  directory, rolling checkpoint, restore work or remaining virtual mount.
- Two healthy full Phase 1 reruns repeated all native and source checks
  and left the receipt's bytes, inode and modification time unchanged.
  The verifier's two harmless `grep` escape warnings were removed before
  the second rerun. Both reruns preserved the same five package-attempt
  directories, confirming that no package was rebuilt. The earlier
  Chapter 7 launcher also rejected the advanced build as intended. The
  workspace lock was available after completion.

The verified Section 4 receipt SHA-256 is
`5abd382311f60ce5425c09f2033d30972ac5424d7d35fca5a3158d21a80a9df5`.
That verified Phase 1 boundary provided the starting point for Zlib in
Phase 2.

The corresponding logs are under
`/var/lib/wisteria/builds/build-001/logs/section4`.

| Log | Observed result |
| --- | --- |
| `section4.XdcyiudD.log` | Man-pages installed, verification stopped |
| `08-03-man-pages.GBPeDavs/build.log` | Initial Man-pages installation and verification failure |
| `section4.tfEJfm4N.log` | Checkpoint restored and Man-pages retried |
| `08-03-man-pages.mTasJSlD/build.log` | Successful Man-pages retry and verification |
| `08-04-iana-etc.SfTULmwP/build.log` | SIGTERM after installing Iana-Etc data |
| `section4.WXe4PdvB.log` | Iana-Etc recovery, previous package reverified |
| `08-04-iana-etc.oz4lzSSK/build.log` | Successful Iana-Etc retry and verification |
| `reset-verification.wqTgi5rl/section4.7or1F7fS.log` | Successful explicit permanent reset of disposable build |
| `reset-verification.wqTgi5rl/verification.log` | Independent restored tree and receipt verification |
| `section4.cUa8TPo9.log` | Final Glibc committed and Phase 1 complete |
| `08-05-glibc.mQdg57vO/build.log` | Glibc build, full test suite, installation and native verification |
| `08-05-glibc.mQdg57vO/test-results/glibc/status.txt` | Accepted complete suite, with individual results and failure diagnostics alongside |
| `section4.C0XZUisM.log` | Healthy Phase 1 verification-only rerun |
| `section4.6QZ2Arpc.log` | Healthy rerun with corrected loader-check patterns |

### Phase 2 acceptance checks

Phase 2's recipes, expanded runner and native verifier are implemented.
Runtime validation on `build-001` began at the verified three-package
Phase 1 boundary. The validation completed through Pkgconf, including
successful recovery from an interrupted Lz4 recipe and an initial Tcl
test-review stop. All 19 packages through Pkgconf passed native verification.

1. Build through `08-06-zlib`, then progress through the remaining
   compression packages, or continue directly through Pkgconf. Confirm
   the final library versions, shared library linkage, compression round
   trips, completed upstream tests and removal of the static libraries
   specified by the book. Verify each package's receipt and cleanup.
2. Verify File's classification and magic database, Readline's linked
   libraries and history API, and PCRE2's Unicode and JIT support,
   compressed-input matching and suite reports.
3. Verify M4 macro expansion, Bc and Dc arithmetic, Flex scanner
   generation, Tcl interpretation and configuration files, Expect's
   pseudo-terminal dialogue, and DejaGNU's native test infrastructure.
   Review their suite reports, including the Tcl, Expect and DejaGNU
   summaries, for unexplained failures.
4. Verify Ninja's bootstrap and minimal installed dependency graph, and
   Pkgconf's complete Meson-registered suite, installed library, package
   configuration metadata and compatibility links. Confirm the temporary
   Meson sources were cleaned up.
5. At the `08-21-pkgconf` boundary, require all 19 ordered package
   fingerprints, `stage=building`, `active-step=none` and
   `checkpoint-sha256=none`. The prior receipts and permanent Chapter 7
   archive fingerprints should be intact. Confirm that all release
   inputs still match, and that the source trees, staged scripts, mounts
   and rolling checkpoint have been cleaned up.
6. Rerun through the same Phase 2 boundary. It should only verify the
   committed prefix. Verify an interrupted or failed Phase 2 package can
   resume from its checkpoint with its earlier records and available
   test artifacts preserved. Once the checks finish, review the logs and
   record the actual runtime results before proceeding into Phase 3.

### Observed Phase 2 validation

All sixteen Phase 2 packages successfully built and passed native
verification on `build-001` with four jobs. The saved suite reports and
their individual test evidence were independently audited. Successful
recipe times totalled 674 seconds. Elapsed times below are from the
successful package attempts. The corresponding attempt directories, each
containing `build.log` and `test-results/`, are under
`/var/lib/wisteria/builds/build-001/logs/section4`.

| Package | Elapsed | Successful attempt directory | Observed tests |
| --- | ---: | --- | --- |
| Zlib | 6 s | `08-06-zlib.bGHd6UHM` | Three successful static, 64-bit and shared checks |
| Bzip2 | 7 s | `08-07-bzip2.Ty0XEOJn` | Three sample compressions and three decompressions matched byte-for-byte |
| Xz | 21 s | `08-08-xz.cNU0G5yX` | All 19 individual `.trs` records PASS |
| Lz4 | 19 s | `08-09-lz4.qnmEMCry` | All seven required essentials test groups completed on the retry |
| Zstd | 64 s | `08-10-zstd.dY8gcWP0` | Complete suite reported success, with two intentional dictionary-training error diagnostics |
| File | 13 s | `08-11-file.BTgG75ia` | All 83 fixture classifications matched their pinned reference text |
| Readline | 11 s | `08-12-readline.mQyKoIco` | Book records no upstream suite, native library and history checks passed |
| PCRE2 | 32 s | `08-13-pcre2.sy3G7EqD` | Four top-level harnesses PASS, including regular expression, compressed grep, JIT and POSIX tests |
| M4 | 61 s | `08-14-m4.qSrADb2q` | Portability suite 334 PASS and 48 SKIP, separate macro language checks 236 passed and 7 skipped |
| Bc/Dc | 10 s | `08-15-bc.vwtIm68I` | Both configured calculator test suites reported complete success |
| Flex | 24 s | `08-16-flex.bLFZrrF8` | All 114 individual `.trs` records PASS |
| Tcl | 318 s | `08-17-tcl.jCKk5asn` | 44,729 PASS, 3,540 harness-declared SKIP, zero assertion failures, five unavailable external backend runs |
| Expect | 23 s | `08-18-expect.ZKYjH98q` | Successful pseudo-terminal probe, all 29 tests PASS |
| DejaGNU | 10 s | `08-19-dejagnu.LUGTXKqo` | 604 expected passes across all four native harnesses |
| Ninja | 39 s | `08-20-ninja.7zP5ru8M` | Completed the 36-step native self-rebuild and installed graph probe |
| Pkgconf | 16 s | `08-21-pkgconf.J9KJV5Y8` | All 32 registered Meson tests returned OK |

- The Lz4 essentials run exercised basic compression, multiple files,
  multiple legacy files, frame concatenation, test mode, content size
  and dictionaries. The pinned dictionary script uses `datagen -g$$l`
  in one loop, which expands to a process ID followed by `l` and prints
  a usage diagnostic. That script completed its final comparisons and
  returned success.
- Zstd reported exactly one `All tests completed successfully` banner
  and zero standalone uppercase `FAIL` markers. The two lowercase
  `failed` diagnostics arose from intentionally invalid dictionary
  training sample sizes and FASTCOVER parameters. The book-prescribed
  `make check` target omits its long tests.
- File's saved 83 unique fixture names were compared with the pinned
  source archive. Each of the 83 actual classification texts matched
  its corresponding `.result` file exactly. Both the native test and
  capture exit codes were 0. Readline built its shared libraries against
  wide-character Ncurses, installed the optional formatted documentation,
  and passed the native linkage, API and history behavior checks.
- PCRE2's configure report confirmed all three code-unit widths,
  Unicode, JIT, shared libraries, both compressed grep dependencies
  and Readline support. Its four saved `.trs` records all reported PASS.
  The `RunTest` harness selected 23 of 30 numbered groups for the 8-bit
  library, and 22 of 30 for each of the 16-bit and 32-bit libraries. The
  remaining groups were conditional skips for alternate widths or
  configuration features. The JIT log reported successful regression
  tests for ordinary and invalid UTF-8, UTF-16 and UTF-32 inputs. The
  grep tests exercised both `.gz` and `.bz2` inputs and the POSIX test
  returned status 0.
- All 382 of M4's archived individual portability results matched the
  summary. Each of the 48 skipped tests returned status 77, including
  33 Windows-specific cases, 12 requiring enabled multithreading, one
  requiring enabled POSIX threads, and two requiring unavailable CVS
  or Git commands. The standalone macro test harness listed 243 checks,
  skipped seven `changeword` cases because that experimental feature
  was disabled, and reported `All checks successful`.
- Bc and Dc both reported that all their tests passed, with the test
  invocation and log capture returning 0. The parallel output contained
  244 Bc and 188 Dc running-test headings, which include aggregate test
  actions, and 435 literal `pass` output tokens. The book's `-G`
  option accounts for 13 named generated-reference omissions. An
  optional `timeconst.bc` kernel-script test also skipped because that
  external script was unavailable. There are 88 saved native output
  artifacts, 46 for Bc and 42 for Dc. Flex's 114 saved `.trs` records
  contained only PASS, with zero skipped, expected-failure, failure,
  unexpected-pass or error counts. Its native verifier generated and
  compiled a scanner linked against the installed Libfl library.
- Expect's Python pseudo-terminal preflight returned the expected `ok`.
  All seven test-file names appeared in the saved suite log, with 29
  passed assertions, zero skips and zero failed assertions. Both the
  test and capture returned 0. The installed Expect interpreter also
  passed its native pseudo-terminal dialogue check.
- DejaGNU's four saved `.sum` reports independently matched their
  individual PASS entries. The launcher reported 54 passes, Libdejagnu
  five, Report-card 245 and Runtest 300, for 604 in total. The outer
  harness reports contained no FAIL, XPASS, KPASS, UNRESOLVED or ERROR
  results, and both the test and capture returned 0.
- Ninja completed its native compiler bootstrap and logged all 36
  self-rebuild steps, including the final executable link. Both the
  bootstrap and capture returned 0. The installed Ninja passed the
  verifier's minimal one-step dependency graph. The book's separate
  upstream test suite requires CMake, outside this base-system plan.
- Pkgconf's preserved Meson registration list and JSON result log were
  independently compared. All 32 distinct registered names exactly
  matched 32 distinct executed records, each with result `OK` and
  `is_fail=false` and return code 0. The inner integration harness
  enumerated the exact 425 unique source fixtures across 14 groups,
  with 421 passes, four skips and zero failures. Each skipped fixture
  is a Windows-specific sysroot test that explicitly declares Unix
  among its skip platforms. The test and capture returned 0, and the installed
  metadata queries, shared-library checks and Zlib compilation with
  Pkgconf-provided flags passed native verification.

#### Phase 2 checkpoint recovery

The `section4.8lHsCQ9R.log` invocation deliberately interrupted Lz4
after its essential tests and installation by sending SIGTERM. The
`08-09-lz4.YmDKmUoH` attempt preserved its full 1,893,590-byte test log
and `recovery-probe.txt`, and released the private mounts and workspace
lock. Six earlier package completion records remained in the receipt,
with Lz4 as the active package. The 3,261,143,040-byte checkpoint had
mode 0600 and independently matched its recorded SHA-256
`d15270e9ef24e8afa7c0fbba2b08ad8ea9689cb9b64f4c6ee22cd32c3f18fe51`.
The archive included the preceding Zlib, Bzip2 and Xz library links and
excluded the Lz4 command, library, extracted source and recipe staging
files. The original Lz4 recipe was restored byte-for-byte with SHA-256
`65d9d99b37036a502827c7b598c4e94532c243666b7d7011f4896a09351e9f58`.

On the next invocation, `section4.SAO8LnsU.log` records the restored
checkpoint and recovery evidence under
`08-09-lz4-recovery.gwslbG6f/test-results/`. Independent comparison
confirmed that the preserved test log and probe marker were identical
to the interrupted attempt. The runner reverified the earlier prefix
without rebuilding Zlib, Bzip2 or Xz, each of which still had a single
attempt. Lz4's retry, `08-09-lz4.qnmEMCry`, completed all seven essentials
test groups again and passed native package verification. This committed
the original recipe fingerprint and allowed Phase 2 to continue.

#### Tcl test disposition and retry

The initial Tcl attempt, `08-17-tcl.pLLI2we6`, saved the full suite log,
summary and decision under `test-results/tcl/`. Both the upstream
`make test` and log capture returned status 0. The stricter Wisteria
classifier initially stopped with `decision=review-required` because
the bundled database backend tests could not load their client libraries.
Fourteen earlier package records remained committed. The retained
3,288,719,360-byte checkpoint had mode 0600 and independently matched
the receipt's SHA-256
`ee09e026901d0b514b636133989c870ec71e424385d0e3de7078e499dbd2cf26`.

The six available aggregate suites accounted for 48,269 assertions,
including 44,729 passing tests, 3,540 harness-defined skips and zero
failed assertions. The core Tcl suite alone recorded 47,159 assertions,
including 43,704 passes. Five additional backend suite summaries each
reported zero executed assertions because their sole test file could
not source the client package. MySQL had one such summary for
`tdbcmysql.test` and missing `libmysql.so.15`. The three ODBC modes
(Jet, SQL Server and SQLite) each reported missing `libiodbc.so` in
`tdbcodbc.test`, and PostgreSQL reported missing `libpq.so.5` in
`tdbcpostgres.test`. The pinned stub initialization sources confirm that
these backend packages call `Tcl_LoadFile` to load their external
database clients. Those libraries are absent from the target and their
packages are outside the base LFS sequence. This disposition follows
the observed prerequisite errors and pinned backend initialization
code. The LFS Tcl instructions do not designate these errors by name.

The corrected recipe runs the full suite serially (`make -j1 test`) so
concurrent backend reports cannot interleave. It verifies the exact
backend, client-loading error, zero-assertion aggregate summary and
test-file error counts before classifying a suite as unavailable. A
classifier fixture based on the observed report accepted this exact
pattern and rejected an unrelated loader error, a missing suite, a
failed assertion and the wrong test filename. The `section4.N9msh7k2.log`
invocation restored the verified checkpoint and reverified the fourteen
earlier packages. The recovery directory `08-17-tcl-recovery.gKR7M0sV`
retains the initial status, summary and complete test log byte-for-byte.
The original failed attempt logs also remain available.

Tcl's retry (`08-17-tcl.jCKk5asn`) ran all eleven configured aggregate
suites again. It captured the same 48,269 assertions and five unavailable
external backend runs with all missing-library and test-file counts
accounted for. Both the serial test invocation and log capture returned
0 and the classifier recorded `decision=accepted`. The installed Tcl
interpreter, private headers, cleaned configuration paths and
documentation passed native verification before Expect was built.

#### Final Phase 2 boundary

The successful stage invocation `section4.N9msh7k2.log` committed the
remaining five packages and completed all nineteen supported Chapter 8
steps. The receipt records `stage=building`, `active-step=none` and
`checkpoint-sha256=none`, with 19 completed package fingerprints.
An independent audit verified each recipe fingerprint against the exact
plan, all 94 target source MD5 checksums and the source directory's 95
entries including the manifest. The rootfs occupied 3.2 GiB. It retained
the native Glibc debug sections from Phase 1. The prior ready receipt
and permanent Chapter 7 archive SHA-256 values were unchanged.

The extracted source trees, temporary Meson source, package staging,
rolling checkpoint, restoration work and private mounts were cleaned
up. The workspace lock was available. The healthy full-prefix
verification-only rerun `section4.XcWgHxwI.log` passed all 19 native
checks and preserved the receipt's SHA-256, inode, mode and modification
time. There were still 23 package-attempt directories, including five
from Phase 1 and eighteen from Phase 2 (the extra Lz4 and Tcl attempts).
This confirms the completed prefix was verified without rebuilding
earlier packages. The receipt's inode was 18046, mode 0600 and SHA-256
was `d7360277838aa1679925bac984353da2f803d9add211cbd0b1940c0142c25219`.

Phase 2 is verified. Runtime validation of Phase 3 began with Binutils
in LFS §8.22.

### Phase 3 acceptance checks

The Phase 3 recipes, expanded runner and native verifier are implemented
and all 30 packages have been committed on `build-001`. The complete
acceptance sequence and observed results are recorded below.

1. Build through `08-22-binutils`. Review its complete critical suite
   report pairs and disposition of any failures; require native assembler,
   archive and linker verification. Continue through GMP, MPFR and MPC
   with the prescribed test counts and arithmetic/ABI acceptance probes.
2. Build Attr, Acl, Libcap and Libxcrypt. Check the individual native
   results and the evidence supporting expected and skipped tests. Verify
   extended attributes, ACLs, capability round trips and the modern crypt
   interface in a fresh chroot, including the updated crypt manual pages.
3. Verify Shadow's utilities, protected databases, locked root account
   and preserved test user. Run Gawk's full unprivileged test suite and
   check its version, linked libraries, arithmetic support and updated
   executable and manual page links.
4. Build final GCC and review all required compiler and runtime test
   summaries and detailed logs. Require the book's final link sanity
   checks and the fresh C and C++ toolchain verification, including
   native compiler paths, default PIE, SSP and working LTO.
5. At `08-32-gcc`, require all 30 ordered package fingerprints,
   `stage=building`, `active-step=none`, and `checkpoint-sha256=none`.
   Confirm the earlier 29 completion records and permanent Chapter 7
   archive fingerprint are preserved. Verify all 94 release inputs and
   absence of staged scripts, extracted sources, private mounts, restore
   directories and rolling checkpoints after completion.
6. Verify a healthy rerun through final GCC checks the full prefix and
   leaves the receipt and package-attempt records unchanged. Exercise
   interrupted or failed Phase 3 package recovery, and confirm the earlier
   records and available native test evidence survive the checkpoint
   restore. Record the observed results before beginning Phase 4.

### Observed Phase 3 validation

#### Initial Binutils test disposition

The first Phase 3 stage invocation, `section4.oOybErgo.log`, ran final
Binutils's full critical test target. The attempt `08-22-binutils.RrHp13kA`
preserved all six required DejaGNU summary and detailed log pairs under
`test-results/binutils/native-reports/`. Independent accounting of the
completed suites produced 5,966 PASS, 46 UNSUPPORTED, seven UNTESTED,
59 XFAIL and one FAIL. The single failing test was `tmpdir/gp-gmon`,
from the gprofng suite. Make returned 2 and log capture returned 0.
The initial conservative classifier stopped before installation, leaving
all 19 earlier completion records intact and retaining the rolling
checkpoint. Its 3,320,821,760-byte archive had mode 0600 and was verified
against its recorded SHA-256
`d331c16f20b0c7889a671d627f2448e3601b2abbab7c245a174b107719673796`.

Review of the exact pinned source, the detailed log and the [LFS 13.1
reference Binutils test log][binutils-reference-log] identified the same
`gp-gmon` failure. The profiled PIE executable was built and executed,
and the conversion produced a profile, but the profiler's call-tree
check reported `No calltree`. Its `map.xml` recorded a file offset of zero
while the ELF section table identified `.text` at file offset `0x10a0`.
This matches the pinned gprofng converter's PIE mapping limitation.
The attempt's diagnostic evidence is saved under
`test-results/binutils/gp-gmon/`.

The revised `binutils-tests.sh` classifier accepts this exact result only
with the corresponding call-tree diagnostic, successful conversion,
PIE ELF information and differing mapping offset. It also requires the
complete make error chain associated with this test (`check-small`,
`check-am`, `check-recursive`, `check-gprofng` and `do-check`) and rejects
unrelated make errors or adverse test records. Replaying the saved
initial attempt against the revised classifier succeeded.

#### Final Binutils installation and verifier recovery

The next invocation, `section4.L1gzTaE6.log`, restored the checkpoint
and preserved the initial attempt under
`08-22-binutils-recovery.mf0ZGyZj`. Independent hash comparisons confirmed
37 shared test files and 35 partial native-report files. The first
attempt's separately archived `gp-gmon` diagnostic remains available.
The second Binutils attempt, `08-22-binutils.k2uksAb2`, reproduced and
accepted all six suite summaries with the same exact status counts.
Its installed-tool verifier initially stopped when checking `dwp`, a
tool listed by the book but supplied by the Gold directory absent from
the pinned Binutils 2.47 archive. The archive's `BFD_VERSION_DATE`
value of `20260726` also makes the installed tool banner `2.47.20260726`.
The verifier was corrected to match these pinned-source facts. An
independent native verification in the active chroot passed, with the
initial corrected probe's date finding in `verification-corrected.log`
and the successful dated-version probe in `verification-dated-version.log`.

The third attempt, `08-22-binutils.WubRY3WA`, ran in
`section4.JiD9B6qD.log` after restoration from the same checkpoint.
Recovery under `08-22-binutils-recovery.0IeSVvVc` preserved all 40 shared
test files byte-for-byte. The full critical suites again accounted for
5,966 PASS, 46 UNSUPPORTED, seven UNTESTED, 59 XFAIL and the single
corroborated `gp-gmon` FAIL. The revised post-install verifier passed
and Binutils committed successfully after 281 seconds.

#### Supporting packages and test results

The successful package attempts and their native verification appear in
the following table. The attempt name is the directory beneath
`logs/section4/`, which contains the console log, preserved test output
and native reports when supplied by the package. Times are the observed
successful attempt durations, excluding earlier failed attempts.

| Package | Successful attempt | Seconds | Verified test evidence |
| --- | --- | ---: | --- |
| Binutils | `08-22-binutils.WubRY3WA` | 281 | Six DejaGNU suites, one scoped `gp-gmon` failure with detailed evidence |
| GMP | `08-23-gmp.QOGW8I1p` | 54 | 199 of 200 PASS, one supported exit-77 skip |
| MPFR | `08-24-mpfr.WoTOX9wv` | 43 | 198 of 198 PASS |
| MPC | `08-25-mpc.91exf5yw` | 20 | 75 of 75 PASS |
| Attr | `08-26-attr.tzsl3tre` | 9 | Three of three PASS, 159 of 159 subchecks |
| Acl | `08-27-acl.ROHv3Ylf` | 13 | 13 PASS, two NFS XFAIL, one scoped `cp.run` FAIL |
| Libcap | `08-28-libcap.5XFwIsmb` | 7 | All configured capability and thread tests passed |
| Libxcrypt | `08-29-libxcrypt.NMa3Xu3S` | 22 | 38 PASS and 14 harness SKIP among 52 tests |
| Shadow | `08-30-shadow.VsjDFndw` | 19 | Native account and protected-database checks, no upstream suite |
| Gawk | `08-31-gawk.hRkAidCR` | 28 | Full unprivileged suite reported `ALL TESTS PASSED` |

- GMP's only skip was `t-addaddmul` with exit 77 because the native
  assembly operation that test requires was unavailable. The critical GMP
  and MPFR suites and the dependent MPC suite met their exact registered
  counts. All three installed mathematical interfaces passed compiled
  native probes before the dependent compiler was built.
- Attr independently accounted for every one of 159 subchecks. Acl's
  suite reports accounted for 448 subchecks, with 439 passing and the
  remaining nine belonging only to the documented NFS and `cp.run`
  groups. The `cp.run` evidence identified the expected ACL loss when
  copying recursively with preservation using temporary Coreutils.
  The native extended-attribute and ACL round trips passed.
- Libcap preserved evidence for `cap_test`, `psx_test`, `libcap_psx`,
  the weaver and `b219174` checks, and the Libcap and Libpsx shared
  library tests. The successful retry accounted for 37 thread results
  and 19 keepcaps comparisons, with native capability verification also
  passing.
- Libxcrypt's 14 exit-77 skips comprised 13 tests of seven hash types
  excluded by the book's selected configuration (`bcrypt_x`, `bigcrypt`,
  `bsdicrypt`, `nt`, `sha1crypt`, `sm3crypt` and `sunmd5`) and the
  `getrandom-fallbacks` test because configuration detected
  `arc4random_buf`. The installed Yescrypt interface and crypt manual
  pages passed verification.
- Shadow's independently inspected native utility and account-database
  predicates passed while keeping the existing `tester` account and
  the root password locked. Gawk's saved suite trace accounts for 642
  registered checks across basic (303), Unix (11), extensions (274),
  dynamic extensions (28), MPFR (21), persistent memory allocator (one)
  and machine-specific (four) groups. The array-debug option was
  unavailable and the charset group skipped 27 registrations due to
  the missing `el_GR.iso88597@euro` locale. The test and capture returned
  0, no residual failures were observed, and Gawk passed its native
  arithmetic, linkage and executable checks.

#### Phase 3 package checkpoint recovery

The first MPC attempt, `08-25-mpc.VuIEdQ7w`, completed all 75 tests and
installed the package before a deliberate SIGTERM stopped the recipe
with status 143. Twenty-two previous package fingerprints remained
committed. The 3,379,138,560-byte archive had mode 0600 and independently
matched the receipt's SHA-256
`26c40d7c2251b450dd72063b1ef88566d596c8c91e0299a61dbbf144b04325a1`.
The archive contained the preceding installed packages and excluded
MPC's new library and headers, extracted build tree and staged recipe
files. The original MPC recipe was restored with SHA-256
`0181bb217d3c88f4e98dde9091b10ae747c5ca52850f8e9178a8d3a9c1d44f41`.
The next stage, `section4.MMeqwU4h.log`, restored the verified checkpoint
and retained all 155 test files from the interrupted attempt, including
the probe marker, byte-for-byte under `08-25-mpc-recovery.lyY2IW6I`.
The successful retry `08-25-mpc.91exf5yw` again completed all 75 tests
and passed the native package verifier.

Libcap's first attempt, `08-28-libcap.hBoS7DJy`, ran all configured
checks successfully, with the upstream test and capture both returning
0. Its initial completeness check missed the `./psx_test` marker because
parallel test output interleaved it with another result. The runner
retained a 3,381,698,560-byte rolling checkpoint with mode 0600 and
verified SHA-256
`ae454608e14ee4676a3351e0af9e2aaa648a78a34e3afacac004bc9a02c4d692`.
The marker check was corrected to recognize the actual interleaved
output. The stage `section4.FtoLaJdB.log` restored the checkpoint;
`08-28-libcap-recovery.G0pfoSOJ` preserved the original test log and
status report byte-for-byte. The retry `08-28-libcap.5XFwIsmb` passed the
full suite and native verifier and allowed the remaining packages to
continue.

#### Final GCC build and test disposition

All 29 packages through Gawk were committed before GCC. The classifier was
refined before this build using the pinned GCC sources and the
[LFS 13.1 reference log][gcc-reference-log]. It matches the known
assembly assertions to successful compilation for the same case and
options, checks the reference's six additional i386 assertion results
and exact link-test names, and accounts for the two nested plugin
diagnostic clusters with their specific unexpected-pass records. It
retains a requirement for evidence-backed dispositions for each
failure. The unprivileged test suite used four jobs and
`RUNTESTFLAGS=--verbose` to preserve native execution diagnostics.

The original build and test attempt, `08-32-gcc.VsS3AMxm`, ran for 9,651
seconds in stage `section4.98oz18xY.log`. The `make -k check`, its log
capture, upstream `test_summary -t` and its log capture all returned 0.
The six merged DejaGNU suites contained the following results.

| Suite | PASS | FAIL | XFAIL | XPASS | UNSUPPORTED |
| --- | ---: | ---: | ---: | ---: | ---: |
| GCC (C) | 218,832 | 39 | 1,569 | 2 | 3,992 |
| G++ (C++) | 267,590 | 33 | 2,373 | 0 | 2,023 |
| Libatomic | 54 | 0 | 0 | 0 | 0 |
| Libgomp | 6,123 | 0 | 46 | 0 | 487 |
| Libitm | 44 | 0 | 3 | 0 | 1 |
| Libstdc++ | 18,597 | 0 | 122 | 0 | 478 |
| **Total** | **511,240** | **72** | **4,113** | **2** | **6,981** |

The separate Libbacktrace suite also completed 38 of 38 tests. The
DejaGNU counts match the reference for C++ and the runtime suites. The C
suite has one additional passing result and one fewer failure than the
reference. All 72 failures and both unexpected successes have the
required named and corroborated dispositions.

The classifier still stopped before installation when it interpreted two
`ERROR: Failed to mmap` lines in the C and C++ detailed logs as extra
DejaGNU result records. The pinned `c-c++-common/asan/rlimit-mmap-test-1.c`
test deliberately reduces `RLIMIT_AS` to zero, calls `malloc`, and
requires the resulting AddressSanitizer error message. Both languages
recorded successful compilation, the expected failing execution and the
passing output-pattern assertion. The corrected classifier consumes that
exact diagnostic in its corroborated test context. Replaying the original
138 preserved report files accepted the suite. Negative fixtures with
a duplicate diagnostic, missing execution spawn, or missing passing
output-pattern assertion required review.

#### Final GCC installation and checkpoint completion

Because the completed compiler suite took nearly three hours and the
classifier stopped at its review gate before installation, the user chose
a one-time continuation of the tested build. The stage
`section4.0zOUZcys.log` used the existing checkpoint and active receipt
for `build-001`. The pre-GCC checkpoint was a 3,398,051,840-byte archive,
mode 0600, with verified SHA-256
`c076699d575e7a4e759138a38107354b886f2fd54a8d1f0caee34f11eb1b3996`.
Before proceeding, the guarded continuation validated the complete
29-package receipt prefix, the original staged scripts and four test
statuses, the byte-for-byte equality of both copies of the test reports,
and the retained canonical build directory. GNU tar compared the archived
`./usr`, `./etc`, `./var` and `./root` files against the live target
without differences. All 29 installed packages passed fresh native
verification.

The continuation `08-32-gcc-resume.fFHsjziM` reclassified the original
test evidence in a clean native chroot. It then ran the exact unchanged
suffix of the GCC recipe starting at `make install`, including the book's
compiler and linker sanity checks. Its `resume-audit/` directory retains
the temporary continuation scripts, original and corrected classifier
copies, original recipe and wrapper, original active receipt, exact
installation suffix and SHA-256 manifest. All 136 raw reports are
byte-identical to the original attempt. Only the classifier decision
and classified summary were regenerated, with the original rejected
versions still available in `08-32-gcc.VsS3AMxm`.

The fresh verifier passed the installed compiler and linker checks,
including native C and C++ toolchain paths, default PIE and SSP, and
LTO through the installed Binutils plugin. The normal package transaction
tail collected the reports, removed extracted sources and staging,
verified the entire prefix, flushed the target, recorded the GCC recipe
and classifier fingerprint and discarded the rolling checkpoint. The
continuation committed in 27 seconds after its pre-install validation.
Ordinary failure and interruption recovery continues to restore the
active checkpoint and rebuild the incomplete package from fresh sources.

#### Verified Phase 3 boundary

The Section 4 receipt contains all 30 ordered completion fingerprints.
The first 29 records match their preceding receipt. Its fields are
`stage=building`, `active-step=none` and `checkpoint-sha256=none`.
The 3,091-byte receipt has inode 19278, mode 0600 and SHA-256
`9196ced47806dfb701d85849dda75376941fb45b6f6cefd638f81de566855c97`.
The earlier Chapter 7 ready receipt and permanent backup fingerprints
were verified unchanged. All 94 cached and target source files passed
verification. The 4.6 GB rootfs has no extracted source or staging
directories, rolling checkpoint, restoration work or private mounts.
The workspace lock was available.

ELF inspection confirmed `.debug_info`, `.debug_line` and `.symtab` in
`libc.so.6`, `gcc`, `cc1` and `libstdc++.so.6`, consistent with retaining
debugging symbols for this milestone. The Shadow verifier now starts the
`tester` account probe from `/`, allowing the account to enter the clean
shell without a root-only working-directory warning.

The healthy verification-only rerun `section4.1F0okUhq.log` passed all 30
native package checks with no builds. The receipt and all 39 package-attempt
directories were unchanged (23 from Phases 1–2 and 16 from Phase 3). This
completes Phase 3 runtime validation through final GCC. Phase 4 begins
with LFS §8.33, Ncurses.

### Phase 4 acceptance checks

The following checks passed on `build-001`. The observed results below
document the installation, recovery and verification evidence.

1. Build final Ncurses. Check its staged replacement, wide-character
   headers and libraries, pkg-config aliases, terminfo and the preceding
   Readline dependency in a new native chroot.
2. Continue through Sed, Psmisc, Gettext, Bison and Grep. Inspect the test
   suite accounting, unprivileged Sed execution, native process probes,
   message catalogs, generated parser and regular expression behavior.
3. Build final Bash and review the complete unprivileged pseudoterminal
   test transcript. Require the freshly installed shell and Readline to
   work. Test Libtool, GDBM and Gperf, preserving native report and output
   comparisons and exercising the installed library and generator interfaces.
4. Verify Expat, Inetutils and Less. Check the Inetutils suite's private
   hostname and networking context and its local interface tests. Exercise
   the installed XML parser and pager.
5. Run the final Perl, Autoconf and Automake test suites. Check Perl's
   harness completion, installed thread and module support, and the
   generated Autoconf/Automake native build pipeline.
6. At `08-48-automake`, require all 46 ordered package fingerprints,
   `stage=building`, `active-step=none`, and `checkpoint-sha256=none`.
   Confirm the preceding 30 completion records and permanent Chapter 7
   archive still match their verified fingerprints. Verify all pinned
   release inputs and absence of extracted sources, staging, private mounts,
   restore directories or rolling checkpoints.
7. Exercise Phase 4 interruption recovery and a healthy rerun. Confirm
   completed records survive rollback of the incomplete package, available
   test reports are retained, and a completed healthy prefix needs no rebuild.

### Observed Phase 4 validation

All 16 Phase 4 packages passed native verification in `build-001`,
bringing the committed prefix to 46 of 80 packages through Automake. Times
below are the runner's successful attempt durations. The corresponding
build and test reports are under `logs/section4/`.

| Package | Successful attempt | Seconds | Test evidence |
| --- | --- | ---: | --- |
| Ncurses | `08-33-ncurses.4tNTMUnt` | 38 | Wide-character API, terminfo and Readline linkage passed. Interactive demonstrations deferred. |
| Sed | `08-34-sed.lfuzEmA4` | 53 | Sed 66 PASS, 9 SKIP. Gnulib 241 PASS, 46 SKIP. |
| Psmisc | `08-35-psmisc.ZqpVqCMV` | 11 | 77 PASS across killall, pslog and fuser. |
| Gettext | `08-36-gettext.xfB8QJqP` | 322 | 1,092 PASS and 77 SKIP across five suites. |
| Bison | `08-37-bison.qJyM24BE` | 369 | 13 Automake passes. Autotest 712 successful and 64 skipped. |
| Grep | `08-38-grep.IrYyTO7C` | 71 | Grep 118 PASS, 8 SKIP, 2 XFAIL. Gnulib 280 PASS, 35 SKIP. |
| Bash | `08-39-bash.E9h717Kk` | 149 | All 86 groups completed, with 11 reviewed reference differences. |
| Libtool | `08-40-libtool.CjIOZ7ID` | 131 | Autotest 79 PASS, 69 XFAIL, 39 SKIP. Gnulib 4 PASS, 2 SKIP. |
| GDBM | `08-41-gdbm.lOoWPq3r` | 23 | All 38 Autotest groups passed. |
| Gperf | `08-42-gperf.MeKbIU3B` | 29 | 24 matching output pairs and three compiled lookup runs. |
| Expat | `08-43-expat.mzp2imgm` | 27 | One harness PASS covering 4,860 checks, zero failed. |
| Inetutils | `08-44-inetutils.E8VI9O36` | 51 | 10 PASS, one documented `test-snprintf` SKIP. |
| Less | `08-45-less.hSzL5SV7` | 18 | 18 scenarios, zero errors. |
| Perl | `08-46-perl.5bo08W80` | 332 | 2,942 files and 1,392,305 assertions, harness PASS. |
| Autoconf | `08-47-autoconf.5xGCheDS` | 296 | 556 PASS, 4 XFAIL, 69 SKIP. |
| Automake | `08-48-automake.Kg2QikfD` | 642 | 2,761 PASS, 160 SKIP, 39 XFAIL across 1,347 scripts. |

#### Sed installation and checkpoint recovery

Stage `section4.HQVjENbu.log` committed Ncurses and then ran Sed as
`tester`. Both Sed suites completed successfully. During parallel
installation, Automake's `install-man1` pipeline invoked `/usr/bin/sed`
while the installer was replacing that executable. The log recorded
three permission errors. The installation command returned success, but
the fresh verifier detected the missing `sed.1` manual and stopped the
transaction. The recipe now serializes just the installation with
`make -j1 install` so the replacement finishes before the manual is
installed.

Stage `section4.trIwnz9h.log` restored the pre-Sed checkpoint. The
recovery directory `08-34-sed-recovery.mOk1G46d` preserved all 729
test-result files from `08-34-sed.DAXzpxis` byte-for-byte. The retry
reproduced all 362 outcomes, with individual log exit statuses of 0 for
passes and 77 for skips. It installed the manual page and passed the
native editing and documentation checks.

#### Process, catalog and parser checks

The same stage continued through Psmisc, Gettext and Bison. Psmisc's
DejaGNU summaries matched the detailed logs for all 66 killall, two
pslog and nine fuser passes. The fuser suite left two scratch paths in
the target's `/tmp`, the empty file `tmp.L52PHiUxIm` and the Unix socket
`tmp.pHyrsI0b8c`. The preserved `testsuite/fuser.log` identifies both
paths. The suite stopped its socket process and left the socket entry
behind. Subsequent checkpoint creation reported `socket ignored` because
GNU tar omits sockets from the archive.

Gettext's five configured suite totals were 0 for the runtime, 4 for
Libtextstyle, 672 for the tools, 14 for the system Libintl checks and
479 for Gnulib. All 1,169 individual reports matched their recorded exit
statuses. The single additional skip compared with the [LFS reference
run][gettext-reference-log] was Gnulib's `test-getaddrinfo`. Its log
reported `skipping getaddrinfo test: no network?` and exit 77. The pinned
source explicitly returns that skip status when name resolution reports
`EAI_AGAIN`. The installed Gettext tools passed the message catalog and
translation checks.

Bison's 13 Automake result pairs all reported success. Each of the 776
numbered Autotest groups appeared exactly once, with the totals shown
above. The native verifier generated, compiled and ran parsers through
both Bison and its Yacc compatibility wrapper.

#### Grep report naming and checkpoint recovery

The first Grep attempt, `08-38-grep.7hmpe4S0`, completed both suites
with successful command and capture statuses. The classifier stopped
on a passing result because Automake named the report
`filename-lineno.log` while its status line identified the actual script
as `filename-lineno.pl`. The classifier now accounts for that exact
filename mapping and requires the matching exit status.

Stage `section4.Ng5WRlcC.log` restored the pre-Grep checkpoint.
All 891 test-result files in `08-38-grep-recovery.6TSMnqdD` matched
the original attempt byte-for-byte. The retry reproduced all 443
outcomes, including the two upstream expected failures
`glibc-infloop` and `triple-backref`. Both had exit status 1. The native
PCRE2 matcher and the `egrep` and `fgrep` compatibility wrappers passed
their functional checks.

The restore removed the Psmisc socket omitted from the archive. After
GDBM committed, the workspace lock protected removal of the single
empty file identified by the fuser log. Both scratch paths were clear
before the next checkpoint.

#### Bash descriptor isolation and native library checks

The first Bash attempt, `08-39-bash.9H1iG6WV`, completed all 86 groups
with successful test and capture statuses. The classifier stopped for
ten additional differences. The inherited workspace lock occupied file
descriptor 10, shifting the dynamically allocated descriptors in
`run-nameref` and `run-vredir` by one. The recipe now closes the identified
workspace directory descriptor in the test child only. The recipe shell
and its supervisors keep their lock throughout the package transaction.

Stage `section4.VHngN2xS.log` restored the checkpoint, and
`08-39-bash-recovery.nL2aJ273` preserved all six original report files
byte-for-byte. The retry recorded the closure of descriptor 10 and
eliminated all ten differences. Its 11 remaining differences matched the
release reference, including four signal-order changes, five BIG5-related
differences, one Unicode test-count difference and one printf difference.
The installed Bash passed the Readline linkage and new-shell probes.
Libtool then loaded and called a native shared module, and GDBM verified
record storage and retrieval through both its native and DBM interfaces.

#### Controlled interruption after Gperf installation

The first Gperf attempt, `08-42-gperf.ftaDI9Lv` in
`section4.RrCr7qqK.log`, passed all 24 byte comparisons and three
compiled lookup runs. A temporary probe verified the installed program
and documentation, wrote a marker to the test reports and sent SIGTERM
to the recipe shell. The worker stopped with status 143 before commit.
The original recipe was restored byte-for-byte with SHA-256
`389b3b87e9180050216dbed16ac609fa6e5627b97330d98bf1bf1832a975eefb`.

The active checkpoint was 4,862,586,880 bytes, mode 0600, with SHA-256
`64fbcd8364a1dce0cb3cf4985553ecd036e7a567752cea15bef7473d8c79b758`.
Its digest matched the active receipt. The archive contained the previous
GDBM installation and excluded Gperf's executable, documentation, source
tree and staging. A run through `08-41-gdbm`, recorded in
`section4.KPWbuCWj.log`, restored the checkpoint and verified all 39
earlier packages. The restored receipt matched the pre-interruption
SHA-256 `88ba0be54a3dd08ae28ce0c601b0ed21ad07fe12649ace69666a118352a7b4ea`.
The partial installation and rolling checkpoint were gone. All 51 saved
test files, including the marker, matched the originals byte-for-byte in
`08-42-gperf-recovery.q6Drvxor`.

#### Private loopback and interface verification

Stage `section4.z2PYIfB2.log` rebuilt Gperf from fresh sources and
verified the generated lookup function. Expat passed its parser suite
and the native XML checks. Inetutils then started a separate UTS and
network namespace, recording the different parent and child namespace
IDs. The first attempt, `08-44-inetutils.WcFTdW9N`, skipped three
network tests. Its `runtime-ipv6` helper uses `AI_ADDRCONFIG`, and
Glibc's `check_pf.c` excludes the two loopback addresses from that
capability check. The harness therefore misidentified the isolated
loopback-only network as lacking both address families.

Stage `section4.wlDoiPUe.log` restored the checkpoint and retained all
26 test files under `08-44-inetutils-recovery.RHGQtyr4`. The corrected
recipe uses the newly built ping clients to verify both `127.0.0.1`
and `::1` inside the isolated namespace. Only after both succeed does
it enable the harness's `TEST_IPV4` and `TEST_IPV6` switches. The
retry `08-44-inetutils.MeNAW2iY` passed all three previously skipped
tests, including UDP and ICMP traceroute. The sole skip was the pinned
`test-snprintf` exit 77 for overlapping input and output buffers.

The post-install verifier then stopped on `ifconfig --list` returning
2. The saved `verification-diagnostic.log` and pinned `ifconfig.c`
confirmed that list mode returns the number of interfaces printed.
The verifier now checks that count against the listed names and requires
loopback. Stage `section4.iyRHQ40u.log` restored the checkpoint again,
with all 26 files preserved in `08-44-inetutils-recovery.BOid2J0n`.
The successful retry passed both local ping probes with zero packet loss,
all required test cases and the native verifier. Less then passed all
18 terminal scenarios and the redirected pager check.

#### Perl and the GNU build tools

Perl's four-worker TAP harness completed in 210 seconds. The saved state
accounted for all 2,942 files with zero failing results, including 162
whole-file skips matching the reference. The assertion total was 38
higher than the reference. The fresh native verifier checked the core,
site and vendor paths, the threaded interpreter, shared Libperl, and
compression round trips through the installed Zlib and Bzip2 libraries.
Autoconf accounted for all 629 groups, with the same expected failures
(31, 34, 35 and 36) and skips as the reference. Its generated configure
script found the native C compiler and standard headers.

The initial Automake attempt, `08-48-automake.6I6bXNQO`, completed
`make check` and its log capture with status 0. The 1,347 registered
scripts accounted for 2,960 outcomes. The aggregate matched the reference
with 2,761 PASS, 160 SKIP and 39 XFAIL. The initial classifier also read
summaries inside the detailed diagnostics of deliberately failing sample
suites, including `tap-bad-prog`. It stopped on a duplicate total.
The corrected classifier requires the top-level summary immediately
following the Automake header and reconciles that block with all registered
script reports. Replaying the original evidence passed. Stage
`section4.2cvZzUFG.log` restored the pre-Automake checkpoint and retained
all 2,760 report files byte-for-byte under
`08-48-automake-recovery.QmjXlh2m`.

The retry reproduced all 2,960 outcomes, with zero FAIL, XPASS or ERROR.
All 199 skipped and expected-failure identifiers matched the release
reference. The native verifier generated a configure script and Makefile
from a small project with `autoreconf -fi`, built its C program and ran it
successfully. The runner then verified the full 46-package prefix before
committing Automake.

#### Additional Ncurses checks after installation

The standalone programs in the pinned Ncurses `test/` directory include
interactive demonstrations and noninteractive checks. A separate private
chroot built the test programs against the installed wide library. The
first attempt lacked the parent directory's `install-sh` script. Extracting
the complete archive into disposable staging resolved that prerequisite.
The second attempt passed the header and terminal setup checks. Its
parameter test exercised more cases than the initial count predicted
because Ncurses included extended xterm capabilities.

The final log `ncurses-post-install.dcDqy1Gf/check.log` records all ten
header checks, four successful `test_setupterm -a` results for vt100,
dumb, lpr and unknown, and 396 `test_tparm` cases with zero failures.
The verbose run confirmed six capabilities with 66 parameter combinations
each. The interactive demonstrations remain deferred. The test source
and generated programs were removed with the private staging directory.

#### Verified Phase 4 boundary

The Section 4 receipt contains all 46 ordered recipe fingerprints with
`stage=building`, `active-step=none` and `checkpoint-sha256=none`.
The first 30 records reproduce the verified Phase 3 receipt. The 4,493-byte
receipt has inode 24281, mode 0600 and SHA-256
`1d0526564bf5b123ae7d6d03e7ef58d8f15c3e3ce3969296da3b0efdc4386bbf`.
The Chapter 7 receipt and permanent backup both match their original
digests. All 94 source checksums passed. The 4.6 GiB rootfs was clear
of extracted source trees, staged scripts, sockets, rolling checkpoint
and restoration work. The private mounts were gone and the workspace
lock was available. ELF inspection confirmed `.debug_info`, `.debug_line`
and `.symtab` in GCC, Glibc, Libstdc++, Bash and Perl.

The standard rerun in `section4.Pfjk036v.log` verified all 46 packages
without rebuilding any. The receipt's inode, timestamp, size and SHA-256
and all 62 package-attempt directories matched the pre-rerun inspection.
Phase 4 is complete. Phase 5 begins with [OpenSSL in §8.49](https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/openssl.html).

### Phase 5 acceptance checks

1. Review OpenSSL's test transcript, the Elfutils reports and Libffi's
   DejaGNU results. Verify the installed shared libraries in fresh chroots.
2. Check the SQLite features and documentation, mpdecimal's local suite,
   and the C and C++ interfaces. Verify the extra archives and Python patch
   against the pinned manifest.
3. Inspect the final Python test results, including retries and any
   documented name-resolution failures. Check the installed interpreter,
   extensions, system libraries and bundled pip.
4. Confirm each wheel comes from its local source and inspect the installed
   distribution metadata. Verify the installed Meson and Ninja pipeline.
5. Exercise a package interruption and verify rollback and preserved
   reports. At `08-59-meson`, check all 57 ordered completion records,
   the prior 46 fingerprints, the Chapter 7 backup and all 94 source inputs.
   Check for remaining mounts, staged scripts, source trees and checkpoints.
6. Run the same command again to verify the full prefix without rebuilding.
   Record the actual suite outcomes and recovery evidence before Phase 6.

### Observed Phase 5 validation

All 11 Phase 5 installations passed native verification on
`build-001`, bringing the committed prefix to 57 of 80 packages.
The times below are the runner's successful attempt durations. The
attempt directories are under `logs/section4/`.

| Package | Successful attempt | Seconds | Test evidence |
| --- | --- | ---: | --- |
| OpenSSL | `08-49-openssl.HgwuqFsU` | 298 | Main harness PASS, 363 files and 4,382 assertions, with 23 skipped files. |
| Libelf | `08-50-libelf.2wMdqX9k` | 65 | 253 PASS and nine SKIP across three Elfutils suites. |
| Libffi | `08-51-libffi.IZOMlCv3` | 255 | 2,564 PASS across seven DejaGNU groups. |
| SQLite | `08-52-sqlite.WDwtMvOu` | 61 | Native database, library and documentation checks passed. |
| mpdecimal | `08-53-mpdecimal.7KWHaRS4` | 24 | 100 local PASS results and successful C and C++ probes. |
| Python | `08-54-python.NdI5ZHTu` | 546 | 48,270 cases with two documented network failures. Native checks passed. |
| Flit-Core | `08-55-flit-core.S63OuYNZ` | 6 | Built a local probe wheel using the installed backend. |
| Packaging | `08-56-packaging.jrUIFoqd` | 6 | Native version and requirement checks passed. |
| Wheel | `08-57-wheel.H3MMu4sI` | 7 | The installed CLI unpacked a probe wheel. |
| Setuptools | `08-58-setuptools.xVnJSvLD` | 7 | Backend and `distutils` compatibility checks passed. |
| Meson | `08-59-meson.Bp7sN9Bp` | 23 | Ninja compiled the C probe and Meson reported one test passed. |

#### Native library suites

Stage `section4.EpAuSwdC.log` built OpenSSL, Libelf and Libffi in book
order. OpenSSL's four-worker harness accounted for all 364 registered
recipes once each. The separate preparation run skipped its single FIPS
configuration test and reported `NOTESTS`. The main run reported
`PASS`, and both Make and the log capture returned 0. All 24 skip names
and reasons, including the preparation step, matched the
[release reference][openssl-reference-log]. The saved `tests.tap`
transcript contains 8,421,443 bytes.

Elfutils reported one pass each in Libelf and Libdw, plus 251 passes
and nine skips in the main suite. All 262 individual `.trs` verdicts
matched their detailed log footers. The nine exit-77 skips matched the
[release reference][libelf-reference-log]. Four needed thread locks,
two needed support for both architectures, one needed a generated core
file, and one required large-file symbol checks that were inapplicable.
The large-ELF case could not establish the required 6 GiB of available
memory. The verifier read a native executable's ELF header through the
installed Libelf API.

Libffi's summary and detailed log contained the same 2,564 passing
records in the same order, matching the [reference][libffi-reference-log].
The native probe used the installed library to call a C function with
two integer arguments and checked the returned sum.

#### SQLite linkage and recovery

The SQLite autoconf archive has no upstream suite. The first installation
in `section4.J98FhuES.log` reached the native verifier, which expected
the compiled probe to depend on `libsqlite3.so.0`. The saved
`08-52-sqlite.xVyUyyGC/verification-diagnostic.log` showed that the probe
loaded `libsqlite3.so` and reported version 3.53.4. The installed library
has no embedded SONAME, so the linker records the name it used to open
the library. The verifier now checks that dependency and confirms that
both `libsqlite3.so` and the compatibility link `libsqlite3.so.0` resolve
to `libsqlite3.so.3.53.4`.

Stage `section4.v3WXBGLw.log` restored the pre-SQLite checkpoint and
preserved the original status report byte-for-byte in
`08-52-sqlite-recovery.KGxPQ9Jo`. The retry passed the installed library
and CLI checks, including FTS4 and FTS5 queries, the configured feature
flags and the absence of an embedded runtime search path.

#### Controlled interruption after mpdecimal installation

The first mpdecimal attempt, `08-53-mpdecimal.HpxlBXfN` in
`section4.OHmSiSrO.log`, passed all 100 local checks. A temporary
probe recorded a marker and interrupted the recipe after installation
but before commit. The original recipe was restored with SHA-256
`d4dcb44ea43b69fc479f5e2cfa5a16a217fabfb4e1dda75bb194248a49fa7832`.
The worker exited with status 143. The active checkpoint was a
5,014,077,440-byte archive with mode 0600 and verified SHA-256
`4bf3c778312dc217403cf94875a9bb39519f21e4458b4434df5c4c51ad5a9013`.
It included SQLite and excluded the extracted mpdecimal tree and
staging. The newly installed C and C++ library hashes differed from
the previous versions, so the rollback could be verified independently.

Stage `section4.wQ1uwlYw.log` restored the checkpoint and stopped at
SQLite. It reverified all 50 preceding packages. The restored receipt
matched its original SHA-256
`331ac28c3bbcccb5ed6591b8ba980fea8e0773e161ccccb342928aefe8ffa444`.
The previous headers and shared libraries were back in place. The C
library matched SHA-256
`366d9f9c82a9819b6d87816362d3cb111e37866c8cbcb386e5d81f3c4e84fbb4`
and the C++ library matched
`587bfee792d0c9d8e96dbf0efbe826088ad2a5e49918c15382d8082c813f9f87`.
All four test files, including the interruption marker, matched the
originals byte-for-byte under `08-53-mpdecimal-recovery.gVFw4Dq1`.

The retry in `section4.LfmEMWEe.log` passed the same 15 decimal case
files for each library and all 35 C++ API cases in both single-threaded
and threaded modes. The native verifier confirmed the C version and
exact decimal addition in C++. The runner then started final Python.

#### Python test accounting and recovery

The initial Python attempt, `08-54-python.yFHjVJAA`, applied the verified
OpenSSL patch and completed all 43 profile-generation tests before the
optimized build. The optional `_tkinter` extension was unavailable because
the base system lacks Tk. The native test command ran with four workers,
a 120-second per-test timeout and a private network namespace.

The suite accounted for all 492 test files. The first run and automatic
retry recorded 48,270 test cases, 27 skipped files, three resource-denied
files and two persistent failures. The JUnit report contains only the two
documented network cases, each recorded twice. The FTP test
`test_urllib2.HandlerTests.test_ftp_error` reported a resolver error
for `www.pythontest.net` before the test could reach its mock FTP handler.
The HTTP test `test_urllibnet.urlopenNetworkTests.test_getcode` caught
the resulting `URLError` and then tried to read an HTTP 404 status code.
The exception lacked that attribute. Ten sibling cases reported that the
same host was unavailable. [Python test guidance][python]

The initial classifier required direct resolver text in both tracebacks.
The corrected classifier recognizes that exact HTTP assertion only with
the matching exception, the same host's unavailable-resource skip and
the corresponding FTP resolver error. Replaying the saved evidence
accepted both cases. Stage `section4.XYXAwMhk.log` restored the pre-Python
checkpoint and preserved all four test files, including the original JUnit
report, byte-for-byte in `08-54-python-recovery.vxNQ5HF8`.

The retry, `08-54-python.h5QAMMTS`, reproduced the same suite totals
and passed the corrected classifier. The post-install verifier stopped
at the OpenSSL version tuple. The installed Python reported
`ssl.OPENSSL_VERSION_INFO` as `(4, 0, 0, 1, 0)`, with the patch number
in the fourth field. The diagnostic log confirmed the corresponding
OpenSSL 4.0.1 version string and header definitions. The corrected
verifier checks both representations. A fresh private chroot verified
the installed interpreter, extensions and libraries, recorded in
`verification-corrected.log` in that attempt directory.

Stage `section4.zBV5ogEQ.log` restored the checkpoint again and preserved
all four test files byte-for-byte under `08-54-python-recovery.utkIxtpw`.
The regular retry reproduced the two network failures and the same
suite totals. Make returned 2 and log capture returned 0. The saved
`status.txt` records the classifier's acceptance decision. The installed
interpreter passed native verification and the runner committed package 52.

#### Offline wheels and recovery

Flit-Core's first attempt built and installed the wheel successfully.
The recipe then tried to write its acceptance decision using a variable
local to the shared helper. All five recipes now use the runner's
`section4_test_results` directory. Stage `section4.bINOlm94.log` restored
the pre-Flit-Core checkpoint and saved the four original files under
`08-55-flit-core-recovery.S68AHuBq`. It committed four wheels in order
before the Meson verifier rejected an empty `mesonbuild/__init__.py`.

The installed Meson wheel's `RECORD` lists a zero-byte initializer and
the SHA-256 digest of an empty file. The verifier now checks each
initializer against its recorded size and digest before importing it
from the expected system path. Stage `section4.zkZwWGh3.log` restored
the pre-Meson checkpoint, preserved four files under
`08-59-meson-recovery.UNnuqF8J` and committed Meson after the C build
and test passed. All five saved wheels passed ZIP integrity checks and
matched the SHA-256 values in their pip build logs. The four packaging
tools use native probes. Meson's upstream suite requires dependencies
outside the base system.

#### Phase 5 boundary

The healthy rerun in `section4.T4OlAueh.log` verified each of the 57
installed packages once without starting another build. The 79 attempt
directories and the receipt's inode, size, modification time and SHA-256
stayed unchanged. The receipt digest was
`b5412a0f2b417763210e849cdf9b1a3a106c0f9f004557b142dfff985d2b38ff`.
All 57 fingerprints matched the plan and the first 46 records matched
the Phase 4 receipt. All 21 recovered test files matched their originals.

The Chapter 7 receipt and permanent backup matched their recorded hashes.
All 94 source checksums passed. The runner released its lock and left
no active package, rolling checkpoint, staged script, extracted source
tree or private mount. GCC, Glibc and Libpython retained their debug
information and symbol tables. The next planned package is Kmod in §8.60.

### Phase 6 acceptance checks

1. Check the 57 prior records and the pinned source inputs. Verify the
   Coreutils root and tester transcripts separately, including the
   device-dependent skips, temporary group removal and chroot relocation.
2. Review the saved suite summaries, documented failures and native probes.
   Confirm that both GRUB images were generated in private staging.
3. Exercise an interruption after installation and before commit. Check
   that the preceding receipt, installed files and test evidence survive
   recovery. Retry the package and finish through Vim.
4. Confirm 72 ordered records, an inactive step, no rolling archive,
   no private mounts or staging and the original Chapter 7 backup hash.
   Repeat the build command and verify all 72 packages without rebuilding.

### Observed Phase 6 validation

#### Kmod through Groff

Stage `section4.xFw7smXR.log` on `build-001` verified the preceding
57 packages and committed the first five Phase 6 installations. Each
passed its native checks in a fresh chroot. The times below are the
runner's successful attempt durations. The attempt directories are
under `logs/section4/`.

| Package | Successful attempt | Seconds | Test evidence |
| --- | --- | ---: | --- |
| Kmod | `08-60-kmod.MU7WWz0g` | 9 | Verified six command links, Libkmod metadata and a native context probe. |
| Coreutils | `08-61-coreutils.H8kxuwVC` | 197 | 1,140 PASS and 213 SKIP across three suites. |
| Diffutils | `08-62-diffutils.wQNr9NqK` | 62 | 333 PASS, 43 SKIP and one XFAIL across two suites. |
| Findutils | `08-63-findutils.Kcz9WYxv` | 103 | 615 DejaGNU passes and 406 Automake passes, with 48 skips and one documented failure. |
| Groff | `08-64-groff.FCaWArHw` | 97 | 297 PASS, 14 SKIP, four XFAIL and one documented failure. |

Kmod installed `libkmod.so.2.5.1` and its two library links. The
native probe created a context using an empty directory. The upstream
suite requires raw kernel headers outside the base system. [LFS Kmod][kmod]

Coreutils saved the root reports before the tester run reused their
filenames. All 1,353 individual results matched the captured test names.
Both suite commands and both log writers returned 0. Native checks
confirmed removal of the temporary group, the relocation of `chroot`
and its manual, and the multibyte character count.

| Suite | PASS | SKIP | Release PASS | Release SKIP |
| --- | ---: | ---: | ---: | ---: |
| Root | 21 | 20 | 24 | 17 |
| Tester | 595 | 140 | 596 | 139 |
| Gnulib | 524 | 53 | 525 | 52 |

Compared with the [Coreutils reference log][coreutils-reference-log],
the differences were limited to these cases.

- Both local Coreutils suites skipped `tests/cp/sparse-extents-2.sh` for insufficient
  `SEEK_DATA` support.
- The root run also skipped `tests/dd/skip-seek-past-dev.sh` and
  `tests/tail/end-of-device.sh`. The private device setup kept block
  devices out of the chroot. Both tests reported that they could not
  determine the size of the filesystem source, shown as `-`.
- The tester run skipped `tests/df/df-symlink.sh` because it could not
  get information for `-` and `tests/df/skip-duplicates.sh` because it
  found no root filesystem entry. Two reference skips passed here.
  The reference skipped `tests/chmod/only-op.sh` because root did not
  own `/` and `tests/tail/tail-sysfs.sh` because its profiling file
  was missing.
- Gnulib also skipped `test-getaddrinfo` with the diagnostic
  `skipping getaddrinfo test: no network?`.

Diffutils reported 30 passes, two skips and one expected failure
in its own suite. Gnulib reported 303 passes and 41 skips. All 43
skip names and the `large-subopt` XFAIL matched the
[Diffutils reference log][diffutils-reference-log].

Findutils recorded 487 expected passes for `find`, 96 for `xargs`
and 32 for `locate` in DejaGNU. The library suite passed both cases.
Gnulib reported 379 passes, 44 skips and the documented
`test-regex-el` failure. Its log showed three Greek locale fastmap
mismatches. The final shell suite reported 25 passes and four skips.
All 48 skip names and the failure matched the
[Findutils reference log][findutils-reference-log]. Make returned 2,
the log writer returned 0 and the classifier accepted the documented
failure before installation.

Groff's `neqn-smoke-test.sh` reported `exec: eqn: not found`. The 14
skips, four expected failures and this single failure all matched the
[Groff reference log][groff-reference-log]. Make returned 2 and the log
writer returned 0. A fresh chroot rendered a paragraph and confirmed
the default paper size in the installed PostScript device description.

#### GRUB and controlled Gzip interruption

Stage `section4.QXWw0mqq.log` committed GRUB in 107 seconds under
`08-65-grub.0eIusNg1`. It installed 294 i386-pc modules and 293
x86_64-efi modules. The linker reported missing `.note.GNU-stack`
sections in assembly objects, a warning also present in the
[release build log][grub-reference-log]. The verifier checked a local
configuration, generated both images and checked the EFI signature.
The upstream suite needs packages outside the base system.

At 63 packages, the receipt SHA-256 was
`064e4427c0cb9e81e788b8195477dae2142f726f7113c28e0de611bc66648cba`.
The temporary Gzip binary had SHA-256
`a6d16d7cca08845a3c96bd7c86fa3a2105fc754e85811974ef32d7a47aacd7be`.
The `gunzip` and `uncompress` names shared an inode, and the Gzip
manual pages were absent.

In `section4.2IB6amIM.log`, attempt `08-66-gzip.TfFHZpV9` completed
the tests and installation, recorded a marker and received SIGTERM
before commit. The worker exited with status 143. The new binary had
SHA-256 `fd8ac277447337fb5f89133206b564cbcb92b962dfb9a99d9c4edc8c2d4554d4`.
The original recipe was restored with SHA-256
`73f657bc4dfa28d1bba6e5ed750304a52e5e5bca1936ad5e8d6401f62797c649`.
The active checkpoint was a 5,238,804,480-byte root-owned archive
with mode 0600. Its digest matched the receipt
`31d8d87b60ef066ec72153b92cc42cc914287079f18505e1ca439f821068623d`.
It contained both GRUB kernels and the previous Gzip tools. Staging,
the extracted source tree and the new Gzip manual were absent.

Stage `section4.CkVeAv97.log` restored the checkpoint and stopped at
GRUB. It reverified all 63 packages. The receipt, four executable
hashes and hard links matched their original values. The new manuals
were gone. All 66 test files, including the marker, and all 62 partial
native reports matched byte-for-byte in `08-66-gzip-recovery.UQjeLIBE`.
The lock was available and no
checkpoint, private mount, staged script or extracted source remained.

#### Gzip through Libpipeline

Stage `section4.jB71ym9j.log` resumed at Gzip. The retry and the
interrupted attempt both had 29 passes and one `write-error` skip.
The root account can still write to the protected directory in that
case. All 30 verdicts matched the [Gzip reference log][gzip-reference-log].

| Package | Successful attempt | Seconds | Test evidence |
| --- | --- | ---: | --- |
| Gzip | `08-66-gzip.4GydwGzR` | 25 | Compression, integrity and extraction passed. |
| IPRoute2 | `08-67-iproute2.wPHkhKP2` | 15 | The read-only loopback query and namespace path checks passed. |
| Kbd | `08-68-kbd.v8p3rDgb` | 19 | 71 PASS and 18 SKIP across all 89 unit tests. |
| Libpipeline | `08-69-libpipeline.ou80vWRT` | 21 | A native C probe ran a two-command pipeline and checked its output. |

IPRoute2 has no working upstream suite. Libpipeline's suite requires
the Check library. Kbd's verifier read the compressed US keymap without
changing the console. All 89 numbered outcomes matched the
[Kbd reference log][kbd-reference-log]. Four binary keymap cases and
14 XKB cases skipped.

#### Make through Texinfo

| Package | Successful attempt | Seconds | Test evidence |
| --- | --- | ---: | --- |
| Make | `08-70-make.l6ZDz9CI` | 67 | 1,431 tests in 133 categories with no failures. |
| Patch | `08-71-patch.TG3bNPUO` | 26 | 45 PASS, two SKIP and two XFAIL. |
| Tar | `08-72-tar.LXPWhDyI` | 95 | 223 PASS, 20 SKIP and one documented failure. |
| Texinfo | `08-73-texinfo.0xODFcTw` | 61 | 273 PASS and 46 SKIP across eight suites. |

Make's Perl driver returned 0. The harness marked `features/loadapi`,
`functions/guile` and `vms/library` as inapplicable. Patch skipped
`ed-style` and `read-only-files`. Its expected failures were
`context-format` and `dash-o-append`.

All 244 Tar group numbers, descriptions and outcomes matched the
[Tar reference log][tar-reference-log]. Group 233, the documented
capability test, expected `dir/file = cap_chown=ei` and recorded
`dir/file cap_chown=ei`. The capability was present in the output.
Make returned 2 and the log writer returned 0. The installed Tar also
preserved the named ACL and file contents in the native probe.

Texinfo's eight summaries included an empty Perl suite. The two
conversion suites accounted for all 46 skips. Make, Patch, Tar and
Texinfo matched the [release test logs][phase6-reference] by test name,
outcome and count. The native probe generated an Info manual and read
back its Top node.

#### Vim terminal setup and recovery

The first attempt, `08-74-vim.ZEzcZSD9`, executed 6,286 tests, skipped
128 and recorded 24 failures. In 23 cases the harness reported that
Vim exited during the test. The Ex mode case could not read its expected
output file. The worker stopped before installing Vim and retained the
71-package checkpoint. Its SHA-256 matched the receipt
`bc7e4d187c3e8758d3d9ed884d494c3e025a491cd2286658ee741b2809f1cc5b`.

An isolated copy of the test tree reproduced the affected test files
under Expect. The pseudo-terminal resolved the input-related exits.
The first replay also showed why the child needs `SHELL=/bin/bash`.
Selecting Expect with `su -s` sets `SHELL` to Expect, and Vim uses
that variable for its own subprocesses. With Bash restored, all three
test files completed without errors, including `Test_getchar()`,
`Test_autoindent_no_strip_after_cursorholdi()` and
`Test_ex_mode_with_global()`. The attempt's `verification-pty-confirmed.log`
records that replay.

The recipe now runs the book's serial Make command as tester with a
private 80-column, 24-row terminal. The raw transcript retains its
terminal sequences. The summary comparison normalizes only the line
endings added by the terminal. Stage `section4.LeGttE0A.log` restored
the checkpoint, reverified the first 71 packages and preserved all six
test files and 245 partial native reports byte-for-byte in
`08-74-vim-recovery.TdOK7BNY`.

The retry, `08-74-vim.TwR6c2ZZ`, committed in 370 seconds. The editor
suite executed 7,886 tests, skipped 170 and reported zero failures.
The two cases named by the book ran successfully. The indentation
and syntax suites each reported `FAILED: 0: []`. The verifier checked
the installed Vim version, the system vimrc, the documentation and
the vi aliases, then edited a disposable file. All 25 vi manual links
resolved to their corresponding Vim manuals.

#### Phase 6 boundary

The healthy rerun in `section4.DwJYCmgK.log` verified each of the 72
packages once. It started no new package attempts. The 96 attempt
directories and the receipt's inode, size, modification time and
SHA-256 stayed unchanged. The receipt digest was
`b68f72a328e050f34d0f975411528cabb350c4ca19d9be60eb735f52e7703ef2`.
All 72 recipe fingerprints matched the plan, including the five shared
test helper fingerprints. The first 57 records matched the Phase 5
receipt.

The Chapter 7 receipt and permanent backup matched their hashes.
All 94 source checksums passed. The workspace lock was free and the
target had no active step, checkpoint, extracted source tree, staging
directory or private mounts. GCC, Glibc and Libpython retained their
debug information and symbol tables. Vim's upstream `make install`
ran `strip` on `vim` and `xxd`. The installed Vim binary lacked the
debug and symbol sections. The milestone's decision to skip the
optional system-wide stripping pass applies to §8.84.

Phase 7 begins with MarkupSafe in §8.75.

### Phase 7 acceptance checks

Static inspection matched all 72 prior fingerprints and all nine
Phase 7 inputs, including the systemd manual archive. The new recipes
and verifier passed syntax checks. The results below cover runtime
validation and recovery on `build-001`.

1. Verify the two local wheels, native extension and template output.
   Check the complete Systemd and D-Bus results, offline presets and
   shared machine ID without exposing its value in logs.
2. Inspect the Man-DB, Procps-ng and Util-linux reports. Confirm that
   the temporary fstab is gone and that the tester account remains.
   Check all E2fsprogs outcomes, aliases, Info entries and the image probe.
3. Interrupt a package after installation and before commit. Verify
   that recovery restores the previous receipt, target files and reports.
   Retry the package and finish through E2fsprogs.
4. Confirm 80 ordered completion records, all 94 source checksums,
   the Chapter 7 backup hash and an inactive checkpoint. Check for
   residual mounts, staging and extracted trees. Repeat the build
   command and confirm all 80 packages verify without rebuilding.

### Observed Phase 7 validation

#### Python wheels and Systemd test setup

Stage `section4.fMPVLqUB.log` reverified all 72 prior packages on
`build-001` before installing the two template dependencies. Each
wheel passed its ZIP integrity check and matched the digest recorded
by pip. All 32 installed payload files matched their wheel contents.

| Package | Successful attempt | Seconds | Evidence |
| --- | --- | ---: | --- |
| MarkupSafe | `08-75-markupsafe.rakZv0vy` | 7 | Six files including the CPython 3.14 extension. Native escaping passed. |
| Jinja2 | `08-76-jinja2.sra5WIZl` | 6 | 26 files. Automatic escaping and safe markup rendering passed. |

The first Systemd attempt, `08-77-systemd.BWb3J10S` in
`section4.Op5yu8En.log`, completed all 2,503 Ninja build targets and
registered 1,862 tests. The nested `unshare` failed before any case
ran. It tried to change mount propagation on the chroot root, which
is a directory inside the mounted filesystem. The diagnostic was
`cannot change root filesystem propagation: Invalid argument`.

The launcher already establishes a private mount tree. The nested
test command now verifies private propagation and uses
`--propagation unchanged` to inherit it. The diagnostic in
`verification-diagnostic.log` confirmed distinct mount, UTS and network
namespaces, a read-only sysfs mount and a working private loopback.

The first Systemd checkpoint was 5,307,392,000 bytes with mode 0600.
Its SHA-256 matched the recorded digest
`69ee03324b218c332997a6e61e922cf8bf5a28c0c658f73f7f40a696700bc242`.
Stage `section4.cqG6SCW9.log` restored and reverified all 74 packages.
The four test setup files matched byte-for-byte in
`08-77-systemd-recovery.wB2doNWy`.

The second attempt, `08-77-systemd.dYWyW2ze`, stopped at the
propagation check. The second sysfs mount covered the outer mount and
`findmnt` returned both entries. The diagnostic showed that
`findmnt --uniq --mountpoint /sys` selects the visible read-only mount.
The revised check uses that selection. Stage `section4.WTYmZThp.log`
restored the 74-package checkpoint again. All four setup files matched
in `08-77-systemd-recovery.F5KgbJ9U`.

#### Systemd suite and installation

The successful attempt, `08-77-systemd.Ywrb8xZt`, committed in 161 seconds.
The 1,862 registered test names matched the JSON verdicts exactly.
Ninja and the log writer returned 0. The suite reported 1,827 OK,
35 SKIP and no failures. All 1,862 names matched the
[release test log][systemd-reference-log]. Seven outcomes differed.

- `test-chase` and `test-systemd-tmpfiles` passed here. Both failed in
  the reference chroot.
- `test-namespace` skipped because the kernel or available privileges
  did not support the required namespace operation. The reference failed.
- `test-copy` skipped because `/var/tmp` lacked fs-verity support.
  The reference timed out.
- `test-sd-device-monitor` detected a container, `test-sd-hwdb` found
  no compiled hardware database before installation, and
  `test-boot-timestamps` lacked firmware variables. These three cases
  passed in the reference.

The installer generated `/etc/udev/hwdb.bin` and initialized the target
machine ID from a random source. Native checks verified the ID format,
the generated udev rules, the two shared libraries, manual pages and
the console and network presets.

#### Controlled D-Bus interruption

At 75 packages the receipt SHA-256 was
`9f902c952e352f627347b64938596e01abf7700ad4e8166b566ae5711cf961bb`.
Stage `section4.91zXLF0P.log` ran all six tests in
`08-78-dbus.XBYVDAF4`. After installation and creation of the
`/var/lib/dbus/machine-id` link, a temporary probe wrote a marker and
sent SIGTERM to the worker. The worker exited with status 143 before
commit. The original recipe was restored with SHA-256
`42a0757d14d21fc22a46f5de61d37ae4e346bdb720da6ae90b2555eebaa09e9b`.

The 5,383,362,560-byte checkpoint had mode 0600 and SHA-256
`97720b86bc10c591ea66278c98d0b76a85ab1845c41110f2aed4d45094db7618`.
It included the Systemd binary, machine ID and hardware database.
The D-Bus daemon, socket, identity link, extracted sources and staging
were absent from the archive.

Stage `section4.CIav17CU.log` restored the checkpoint and reverified
the first 75 packages. The receipt and the machine ID matched the
pre-installation values. The newly installed daemon, shared library,
socket, activation link and identity link were gone. All nine test
files and three partial native reports matched byte-for-byte in
`08-78-dbus-recovery.qnSe69AP`. The checkpoint and staging directory
were gone, the lock was available and no build mounts remained.

#### D-Bus through Util-linux

| Package | Successful attempt | Seconds | Evidence |
| --- | --- | ---: | --- |
| D-Bus | `08-78-dbus.huahDY34` | 14 | Six Meson jobs passed. |
| Man-DB | `08-79-man-db.jCBPY4Yz` | 45 | 53 passes across three suites. |
| Procps-ng | `08-80-procps-ng.o9rvXjhS` | 21 | 138 DejaGNU passes and eight standalone passes. |
| Util-linux | `08-81-util-linux.rn5ZN3Ih` | 89 | All 367 scripts accounted for, with no unexpected failures. |

Stage `section4.6SRrOkiD.log` retried D-Bus with the original recipe.
The six jobs passed 30 subtests. The TAP output also recorded 13
skipped memory-leak assertions because memory instrumentation was
disabled. The native verifier confirmed the shared identity, socket
link and local message API. Man-DB passed all 32 program tests, nine
Italian manual tests and 12 main manual tests. Its verifier rendered
the installed systemctl manual.

The first Procps-ng run, `08-80-procps-ng.75i3DIUr`, failed
`pgrep matches with its own sid`. The test processes inherited a
session outside the private PID namespace, so the reported session
ID was zero. A replay in an isolated source copy with
`setsid --wait` gave the processes a visible session and passed.
The detailed `pmap` and `slabtop` logs also each had a verdict appended
to a command's last output line. The classifier now extracts those
verdicts and compares the ordered records with the summaries.

Stage `section4.1Rx4OCxu.log` restored and reverified all 77 packages
before the retry. `08-80-procps-ng-recovery.J3Eyr81J` preserved 29 test
files and 27 partial native reports. With a private session, the
13 DejaGNU suites recorded 138 passes, ten unsupported cases and two
untested cases. The eight standalone tests also passed. D-Bus, Man-DB
and Procps-ng matched the [release results][phase6-reference].

The first Util-linux run, `08-81-util-linux.l4R2P6Tl`, reported four
failed scripts. The private devpts multiplexer had mode 0000, so
`lsfd/mkfds-pty`, `script/buffering-race` and `script/options` could
not allocate a terminal. The `lsfd/column-mntid-nonroot` test found a
mount ID through statx but no matching root mount entry in findmnt.

The launcher now sets `ptmxmode=0666` on the private devpts mount.
For Util-linux it also bind-mounts the validated target directory
onto itself inside the private namespace. This makes the chroot root
visible to findmnt. The launcher unmounts that directory last.
Stage `section4.UtwMtYE5.log` restored the 78-package checkpoint.
All 40,277 test files and 40,275 partial native files matched in
`08-81-util-linux-recovery.fsOc95R5`.

The retry ran as UID 101. All four previously failing scripts passed.
The harness reported `All 367 tests PASSED`, with 161 top-level skips
and two known-failure groups, `chrt/chrt-non-root` and `ul/basic`.
The temporary fstab was removed. The native checks passed for the
installed tools and shared libraries.

The [Util-linux reference][util-linux-reference-log] has the same
top-level totals. Four multiplexing checks could not open the relevant
`/proc` syscall files, and the pidfd case required systemd as PID 1.
The private PID namespace has the build launcher as PID 1. Socket
diagnostics were available here, so the UNIX socket tests could run.

#### E2fsprogs and the 80-package boundary

The first run, `08-82-e2fsprogs.fMTpOIF9`, completed `make check` with
no failures. The classifier stopped at a duplicate `f_extent_htree`
verdict. The pinned script calls the filesystem checker once to prepare
the fixture and again after deleting entries. The recipe now requires
the setup success and final success in order, counting the latter as
the case verdict. Replaying the saved log accounted for all 407 cases.

Stage `section4.nKHCNSs9.log` restored and reverified 79 packages.
The 998 test files and 998 partial native files matched byte-for-byte
in `08-82-e2fsprogs-recovery.IXqS4D6X`. The retry,
`08-82-e2fsprogs.K1DZLcoj`, committed in 77 seconds.

The suite reported 391 passes, 16 skips and no failures. The 392
success markers include the skipped `f_mke2fs_baddisk` case. All
407 case names matched the [release log][e2fsprogs-reference-log].
The private device directory caused `m_assume_storage_prezeroed` and
`u_direct_io` to skip for lack of loop devices. The first failed in
the reference and the second passed. The `m_devdir` case passed here
and skipped in the reference. The native probe created a 32 MiB ext4
image, passed all five e2fsck checks, confirmed the type and label
with blkid and opened the image through Libext2fs. Both Info manuals
were present in the system menu.

The full rerun in `section4.jPs5OgXA.log` verified all 80 packages
once without starting another build. The 110 attempt directories and
the receipt's inode, size, modification time and SHA-256 stayed
unchanged. The receipt digest was
`2d59c35f351c007b3197e35d99ed42099709d20f2a238dcf918c74034ecd8d9e`.
All 80 recipe fingerprints matched, including the original 72 records
from Phase 6. Across the six Phase 7 recoveries, all 82,623 saved
files matched their originals byte-for-byte.

The Chapter 7 receipt and backup matched their hashes. All 94 source
checksums passed. The lock was available and no checkpoint, staged
script, extracted source or private mount remained. Systemd's machine
ID still matched the value before D-Bus installation. The temporary
fstab was absent. Phase 8 covers the remaining temporary files and
the `tester` account.

[util-linux-reference-log]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/879-util-linux-2.42.2
[e2fsprogs-reference-log]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/880-e2fsprogs-1.47.4
[systemd-reference-log]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/875-systemd-261.2
[markupsafe]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/markupsafe.html
[jinja2]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/jinja2.html
[systemd]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/systemd.html
[dbus]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/dbus.html
[man-db]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/man-db.html
[procps-ng]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/procps-ng.html
[util-linux]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/util-linux.html
[e2fsprogs]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/e2fsprogs.html
[gzip-reference-log]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/864-gzip-1.14
[kbd-reference-log]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/866-kbd-2.10.0
[tar-reference-log]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/870-tar-1.35
[groff-reference-log]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/862-groff-1.24.1
[grub-reference-log]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/logs/863-grub-2.14
[coreutils-reference-log]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/859-coreutils-9.11
[diffutils-reference-log]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/860-diffutils-3.12
[findutils-reference-log]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/861-findutils-4.11.0

[kmod]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/kmod.html
[coreutils]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/coreutils.html
[diffutils]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/diffutils.html
[findutils]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/findutils.html
[groff]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/groff.html
[grub]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/grub.html
[gzip]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gzip.html
[iproute2]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/iproute2.html
[kbd]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/kbd.html
[libpipeline]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libpipeline.html
[make]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/make.html
[patch]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/patch.html
[tar]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/tar.html
[texinfo]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/texinfo.html
[vim]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/vim.html
[phase6-reference]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/
[openssl-reference-log]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/847-openssl-4.0.1
[libelf-reference-log]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/848-libelf-0.195
[libffi-reference-log]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/849-libffi-3.8.0
[openssl]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/openssl.html
[libelf]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libelf.html
[libffi]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libffi.html
[sqlite]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/sqlite.html
[mpdecimal]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/mpdecimal.html
[python]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/Python.html
[flit-core]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/flit-core.html
[packaging]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/packaging.html
[wheel]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/wheel.html
[setuptools]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/setuptools.html
[meson]: https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/meson.html
[intro]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/introduction.html
[debug]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/aboutdebug.html
[strip]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/stripping.html
[cleanup]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/cleanup.html
[man-pages]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/man-pages.html
[iana-etc]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/iana-etc.html
[glibc]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/glibc.html
[zlib]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/zlib.html
[bzip2]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/bzip2.html
[xz]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/xz.html
[lz4]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/lz4.html
[zstd]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/zstd.html
[file]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/file.html
[readline]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/readline.html
[pcre2]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/pcre2.html
[m4]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/m4.html
[bc]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/bc.html
[flex]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/flex.html
[tcl]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/tcl.html
[expect]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/expect.html
[dejagnu]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/dejagnu.html
[ninja]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/ninja.html
[pkgconf]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/pkgconf.html
[binutils]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/binutils.html
[binutils-reference-log]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/820-binutils-2.47
[gmp]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gmp.html
[mpfr]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/mpfr.html
[mpc]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/mpc.html
[attr]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/attr.html
[acl]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/acl.html
[libcap]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libcap.html
[libxcrypt]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libxcrypt.html
[shadow]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/shadow.html
[gawk]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gawk.html
[gcc]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gcc.html
[gcc-reference-log]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/830-gcc-16.2.0
[ncurses]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/ncurses.html
[sed]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/sed.html
[psmisc]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/psmisc.html
[gettext]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gettext.html
[gettext-reference-log]: https://www.linuxfromscratch.org/lfs/build-logs/13.1/i7-14700K/test-logs/834-gettext-1.0
[bison]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/bison.html
[grep]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/grep.html
[bash]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/bash.html
[libtool]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/libtool.html
[gdbm]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gdbm.html
[gperf]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/gperf.html
[expat]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/expat.html
[inetutils]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/inetutils.html
[less]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/less.html
[perl]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/perl.html
[autoconf]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/autoconf.html
[automake]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/automake.html
[tests]: https://linuxfromscratch.org/lfs/view/13.1-systemd/chapter04/abouttestsuites.html
[reference-logs]: https://linuxfromscratch.org/lfs/build-logs/13.1/
