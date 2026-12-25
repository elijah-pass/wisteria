# How Wisteria learned to build itself

*The story of Milestone 1 · A relaxed hour of reading*

## A message from inside the build

At the end of the first milestone, two Linux systems each printed the same little message.

**wisteria-c-ok**

It was a line of text from a C program small enough to fit on a postcard. We wrote the program inside each system, compiled it there, and ran it. It printed its message and exited successfully.

The interesting part is where the compiler came from.

At the beginning, the directory that would become Wisteria was empty. It had no shell to read a command, no compiler to translate a program, and no C library to help that program print a line of text. There was a Windows computer, a Debian installation running under WSL2, and a plan for building a Linux system from source.

Somewhere between that empty directory and the little message, we had to get a compiler into the new system. To do that, we needed a compiler. Then we needed a way to tell which system the compiler was building for. Both systems used the same kind of processor, so a program built for one could look perfectly at home on the other.

That puzzle took us through three builds of GCC, two builds of M4, a change in what the word “root” meant to a running process, and a surprisingly long investigation into what counts as a passing test.

### What we set out to make

We picked Linux From Scratch, or LFS, as our starting point. The book walks a reader through assembling a Linux system from individual pieces of software. We chose the 13.1-systemd edition, fixed its package versions and patches, and turned the instructions into annotated scripts we could run from Windows.

For this milestone, WSL2 would supply the running Linux kernel. The kernel handles things like scheduling processes, managing memory, and talking to devices. We would build the part that runs on top of it, called **userspace**. That includes the shell, the compiler, the libraries, and the everyday commands that make a Linux system familiar.

We wanted to know whether we could do it twice. Each run would start with an empty target, and each would have to make it all the way to that little C program.

There’s a second story here, too. While getting the first working system together, we learned how to stop halfway through a package, put the filesystem back together, and try again. Some of the most useful moments came when a check stopped us and we had to figure out what it was actually measuring.

You can read this straight through. Everything you need for the story is here. The full study guide is waiting for the day you want to open the scripts and follow the details yourself.

## 1. A place to build

### The Linux system we started with

When you open a PowerShell window in the Wisteria checkout and ask for a build, the first Linux system you encounter is Debian. It lives in a WSL2 instance called `WisteriaBuild`. Somewhere inside Debian, a directory is waiting to become another Linux system.

That arrangement lets us do a surprising amount of distribution engineering from a Windows machine. PowerShell handles the trip into WSL2. Debian supplies the programs that can unpack source archives, compile C and C++, and put the resulting files in place. WSL2 supplies the running Linux kernel. For the first milestone, that kernel will still be doing the work when we sit down at a Wisteria shell.

The dedicated Debian instance gives us a starting point we can describe quite precisely. We imported a Debian 13.8 filesystem image from November 23, 2026, and checked the downloaded image against its published SHA-256 fingerprint. We also pointed Debian’s package manager at a historical snapshot of its repositories from that date.

Imagine coming back to this project six months later and setting up the build host again. A live Debian mirror would have spent those six months receiving updates. Even with the same shopping list of packages, we could end up with a different compiler or a newer version of a utility that thousands of build instructions depend on. The snapshot gives us a way to go shopping on the same day twice.

There’s a lovely little moment in the host checks where we ask the compiler to do some actual work. The version checks tell us that the required tools are present and recent enough for Linux From Scratch. Then the build account tries to compile and link a C++ program. That second check gives us a chance to catch a missing header or library while the problem is still small enough to understand over coffee.

### A directory with a future

Inside `WisteriaBuild`, the first development build lives under `/var/lib/wisteria/builds/build-001`. Open that directory in your imagination and you’ll find a collection of logs, a record of preparation, and a directory called `rootfs`.

That last directory is the one to keep an eye on. Early in the build, a variable called `$LFS` holds its full path. Every time a recipe refers to `$LFS`, you can picture it reaching into the same place. A file written to `$LFS/usr/bin` today will be sitting in `/usr/bin` when we eventually change our view of the filesystem.

The Linux From Scratch book walks through preparing a partition for the new system. In WSL2 we already had a Linux filesystem, ext4, inside the guest’s virtual disk. A named directory on that filesystem gave us room to build several systems side by side. We could leave `build-001` alone for a while and try something risky in `build-003`.

The initial layout is small enough to hold in your head. There’s a `sources` directory for the raw materials, a `tools` directory for the first compiler, and a handful of familiar places under `usr`, `etc`, and `var`. Some of the names at the top level are symbolic links. Follow `bin` and you land in `usr/bin`. Follow `lib` and you land in `usr/lib`.

Those links are relative. The destination of `bin` is simply `usr/bin`, so the link works from wherever the new system sees its root. That detail will come in handy when we give the directory a new meaning in Chapter 7.

### The day we interrupted a download

The book we chose was Linux From Scratch 13.1-systemd. For the first milestone we took its package versions and patches as a set. Two lists in the repository describe the 94 inputs. One tells us where to find each file. The other gives us a checksum to compare with the bytes that arrive.

The source cache lives alongside the builds, in a directory of its own. A download goes to a temporary location first. Once the checksum matches, the finished file gets its place in the cache. Each build receives its own copy in `sources`, where it will still be accessible when we’re working inside the new system.

The first time through, `build-001` downloaded and verified all 94 files. A second pass through preparation checked the existing work. Then `build-002` started with an empty target and filled its `sources` directory entirely from the cache.

For `build-003`, we interrupted a download on purpose. At that moment the target had 44 completed files. Its preparation record still said `preparing`. This was a useful state to be in. We could see precisely what a person coming back after a lost connection would find.

On the next attempt, the runner reused 93 files from the cache and downloaded one again. We compared that last file with a copy we’d saved before the experiment. The bytes matched. All 94 inputs passed verification, the temporary download area was clear, and the preparation record finally said `ready`.

That record lives outside `rootfs` with the logs. It also carries fingerprints of the two lists we used. Months later, if we want to know which set of inputs a build was prepared against, we have a way to check.

### A clean shell for every recipe

The early compilation runs under a Linux account named `lfs`. Root controls the top of the target tree and owns the source archives. The build account has room to work in selected directories, including `tools` and the places under `usr` where programs and libraries will land.

The `sources` directory has a particularly useful arrangement. Anyone with access can create files there, and a permission called the sticky bit restricts who can remove or rename someone else’s files. The build user can unpack an archive, spend an afternoon compiling its contents, and clear away the extracted tree. The original archive belongs to root.

Every time Wisteria starts one of these jobs, it switches to `lfs`, clears the inherited environment, and gives Bash a short, deliberate set of variables. Bash skips its usual startup files. A compiler flag you once set for a different project or a Windows directory that WSL added to your search path stays out of the picture.

One of those variables, `PATH`, tells the shell where to look for a program by name. The first stop is `$LFS/tools/bin`, which starts out empty. Debian’s programs are available farther down the path. As we install our own tools, the search begins to turn up different answers.

Bash usually remembers where it found a command last time. We turn that shortcut off so a tool installed five minutes ago gets a fair chance the next time the shell looks for it.

At this point we have a clean place to work, a known set of materials, and a working Debian compiler. Somewhere in those 94 archives is the source code for a compiler we’d like to use in Wisteria. Getting from one to the other takes a little ingenuity.

## 2. A compiler for a system that doesn’t exist yet

### Where does the compiler think it lives?

Suppose you write a tiny C program that prints a greeting. The compiler understands the language, the assembler turns instructions into machine code, and the linker brings pieces of that code together. Somewhere along the way, the tools need to know what the printing function looks like and where to find the library that implements it.

On Debian, those questions have comfortable answers. The headers and libraries are already installed. If we took the ordinary Debian compiler and started building programs for Wisteria, it would happily use those answers even while we were putting the finished programs in a different directory.

That’s how you can spend an entire afternoon filling a new filesystem with executables and discover later that they all expect to find pieces of Debian.

Our way around this is a cross-compiler. You might have come across one in the context of building software for a Raspberry Pi from a desktop PC. Here the machine doing the work and the system receiving the programs both use x86-64. The interesting distance between them is the stretch of filesystem between Debian’s `/usr` and the one growing under `$LFS`.

The tools get a name for the system they’re building for, `x86_64-lfs-linux-gnu`. They also get a *sysroot*, a directory to treat as the root of the system when looking for target headers and libraries. Ours is `$LFS`.

There’s a small vocabulary puzzle in the configuration of a compiler. The *build* system is where the compiler is being made. The *host* is where that compiler will run. The *target* is where the programs it produces are meant to run. For our first compiler, Debian fills the first two roles and the emerging LFS system fills the third.

### Getting the first program to link

The first archive we open for the toolchain is Binutils 2.47. Among its contents are the assembler and linker. We build them for the new target and install them under `$LFS/tools`, where the clean shell can find them as soon as they’re ready.

Now we can build GCC 16.2.0. There’s a circular dependency lurking here. We want a compiler that understands the new system’s C library, and we need a compiler to build that library. The first pass through GCC gets us out of the circle by building a limited compiler that can work without the target’s C headers. For now, we leave out features such as threading and the C++ standard library.

In `build-001` we checked that this compiler could produce valid object files from both C and C++ source. An object file contains machine code with some connections still to be made. We had enough machinery to get that far. A fully linked program would have to wait a little longer.

Next came 1,032 headers from Linux 7.1.8. These describe interfaces that programs in userspace can use to ask the kernel for services. Think of the information a program needs to open a file or ask about a running process. The headers give the code on our side of that conversation a shared vocabulary. The kernel answering those requests throughout this milestone comes from WSL2.

With those headers in place, we built Glibc 2.44, the GNU C library. Now we could try linking a program. The entire source for the book’s sanity check fits on one line, `int main(){}`. It does almost nothing, which makes it a wonderful way to see how much work goes into getting a program ready to do anything at all.

We asked the compiler and linker to show us where they looked. The log revealed the compiler’s own headers under `tools`, followed by the system headers under `$LFS/usr/include`. It showed the linker finding the little pieces of startup code that get a program to `main`, then the C library and the dynamic loader in the target filesystem.

The executable itself carried a particularly interesting detail. It requested `/lib64/ld-linux-x86-64.so.2` as its interpreter. That’s the dynamic loader, the program that arranges for shared libraries to be available when the executable starts. The path begins at the future system’s root. The long name of our build directory has disappeared.

We left the program alone and read that path straight out of its file. Running it from Debian would have given that leading slash a different meaning.

The last piece of Chapter 5 was Libstdc++, the C++ standard library. A separate probe using `iostream`, the familiar C++ streams interface, linked against the new C++ and C libraries. We could finally start making the little programs we’d need to keep building from inside Wisteria.

### Two versions of a very small tool

The first utility in Chapter 6 was M4, a macro processor that turns patterns in text into other text. It’s a useful ingredient in the machinery that prepares source packages for compilation. Its recipe also left a file called `config.site` with answers to two questions about functions available in our new Glibc.

Normally a package’s configuration script might answer a question like that by compiling a tiny test program and running it. We’re still in Debian, so running a target executable is awkward. We checked that both functions were available and supplied the answers for later packages to use.

Ncurses, the library that helps terminal programs draw and update a screen, presented a different puzzle. Its build needs a program called `tic` to turn terminal descriptions into a database. Somebody has to run `tic` right now.

So we built a copy that could run in Debian and put it in `tools/bin`. Then we cross-compiled Ncurses, including a second copy of `tic` for the new system. The `file` utility pulled a similar trick when it needed to generate its database of clues for recognizing file formats.

Soon the target had Bash, a link called `sh` pointing to it, and the everyday tools for moving files, searching text, unpacking archives, and running builds. Each package was configured with its future home under `/usr`. At installation time, the build system added `$LFS` in front of that path to put the files where we needed them today.

### A second pass and a way back

Every one of these recipes had a small insurance policy. Before a package began, Wisteria saved the whole target tree in a checkpoint archive. An installation can change a shared library or replace a link that an earlier package put there. A list of new files would tell us very little about how to put those older pieces back.

We tried this out by interrupting the first Binutils installation in `build-003`. On the next attempt, the runner checked the archive, unpacked a fresh tree, and put it back at the original `$LFS` path. That last detail matters because the cross-tools know the address of their sysroot. The retry succeeded, and once the completed step was recorded, the checkpoint could go.

The final two recipes brought us back to Binutils and GCC. This time the tools we were making would themselves run in the new system. GCC pass 2 took roughly fifteen minutes with four parallel jobs. It installed the C and C++ compilers under `$LFS/usr/bin`, along with their helpers and runtime libraries.

After all 22 recipes, we used Debian’s `readelf` to inspect 37 target executables and follow their shared-library dependencies through the new filesystem. A healthy rerun checked the completed work and its inputs without rebuilding the packages.

We now had a shell, a compiler, and enough everyday tools to carry on from inside the directory we’d been calling `$LFS`. The next step was to give a running process a new idea of where the filesystem begins.

## 3. A new root for the same kernel

### Where did Debian go?

There’s a moment in the Wisteria build when the path `/usr/bin/bash` starts leading to a different copy of Bash. The Debian copy is still there. You can open another terminal in the Debian build host and find it exactly where you left it.

The interesting part is how little had to happen to make that possible.

From Debian’s point of view, the first Wisteria build lives in a directory called `/var/lib/wisteria/builds/build-001/rootfs`. By the end of Chapter 6, that directory contains a nearly complete set of tools for building software. There’s a shell, a compiler, a linker, a C library and enough everyday utilities to unpack a source archive and work through a build.

Somewhere in that tree is Wisteria’s copy of Bash. From the host, its full address ends in `rootfs/usr/bin/bash`. From inside the build, its address is simply `/usr/bin/bash`.

The change comes from a Linux operation called `chroot`, short for change root. Every process has a directory that the kernel treats as the starting point for absolute paths. Normally that’s the root of the host filesystem. Wisteria asks the kernel to use `rootfs` as the starting point for the build process and its children.

Think about what happens when a compiler goes looking for `/usr/include/stdio.h`. The compiler can use its ordinary search paths. The kernel starts at the process’s new root and walks down through `usr`, `include` and finally `stdio.h`. The compiler finds Wisteria’s header file without needing to know the name of the build directory.

That’s a lovely payoff for all the careful work on the cross-toolchain. We can finally let software use the paths it expects.

There’s still a little housekeeping to do. During the earlier chapters, an unprivileged build user owned the directories it needed to write to. Now the build hands those directories over to root. Wisteria also starts the new shell with an empty environment and supplies a few essentials, including a home directory of `/root` and a search path containing `/usr/bin` and `/usr/sbin`.

The first time we enter, even root has a small identity problem. The kernel knows the process belongs to user number zero. Bash needs an account database to put a name to that number, and Wisteria is about to create one. The book’s memorable shell prompt for this situation is “I have no name!”

Once the account files exist, a fresh shell can look up zero and learn that its name is `root`. Another entry introduces `tester`, user number 101, with a home directory and a Bash shell. That account will spend much of Chapter 8 running tests that need an ordinary user’s permissions.

### A private view of a busy machine

Imagine taking a photograph of the Wisteria directory on disk. You’d see places called `/proc`, `/sys`, `/dev` and `/run`. During a build, there’s a surprising amount going on under those names.

Open `/proc/self/mounts` and you get a current view of the filesystems available to the process doing the reading. Open the same path from another process and you may get a different answer. The kernel generates the contents on demand. Wisteria even makes `/etc/mtab`, the traditional place to look for a list of mounts, a symbolic link to that live view.

Under `/sys`, the kernel makes information about devices and drivers available. Under `/dev`, programs can open things like `/dev/null`, a device that accepts whatever you write and discards it. A program that needs a terminal can get one through `/dev/pts`. Meanwhile, `/run` holds short-lived information in a filesystem backed by memory.

All of this comes from the Linux kernel already running under WSL2. The build needs a way to make those facilities available inside its new root, and the host needs a way to carry on with its own work while that happens.

This is where a private mount namespace earns its keep.

A mount is an attachment between a filesystem and a directory. A mount namespace gives a group of processes its own view of those attachments. Wisteria starts a worker with a separate mount namespace and makes mount propagation private. When the worker attaches a fresh instance of `/proc` inside the target, the change stays in the worker’s view.

You can picture two terminals looking at the same directory on disk. In the first, the directory is empty. In the second, it’s full of information about running processes. Both terminals are telling the truth.

Wisteria also gives the worker its own process ID namespace. That lets the worker and its children see a local set of process numbers. It helps with cleanup, too. When the process responsible for that namespace exits, the kernel terminates the remaining processes inside it.

There’s an important detail about the word *private*. Two processes can have different mount tables and still have access to the very same device. For ordinary builds, Wisteria attaches the host’s `/dev` inside the target. For some later packages whose tests get particularly adventurous with devices, it creates a fresh `/dev` and supplies a small set of device nodes there.

During the first chroot checks on `build-001`, we looked in from the host and confirmed that the worker had separate mount and process ID namespaces. All six of its kernel filesystem mounts were private. We also interrupted a worker to see whether it would clean up after itself. It did.

Inside the target, the new compiler built a small C program and a small C++ program. Both ran using Wisteria’s own loader and libraries. For the first time, the whole journey from source text to a running program took place inside the target.

### What happens if the power goes out?

Chapter 7 has eight more temporary packages to build. The order makes a lot of sense once you get to Python.

Python can read and write compressed data through a module called `zlib`. It can also do decimal arithmetic through a fast implementation written in C. Those features depend on two libraries, Zlib and mpdecimal, so Wisteria builds both before it gets to Python. The check at the end imports the two modules and exercises the work those earlier packages did.

Zlib also gave us a good opportunity to find out what a failed installation looks like.

On `build-001`, Gettext, Bison and Perl had all finished. Wisteria saved a checkpoint of the target at that point, then built and installed Zlib. We deliberately stopped the run after installation, before the build could record Zlib as complete.

The disk now had Zlib files on it. The build record said three packages were complete. Imagine trying to work out which files an installer had managed to copy if the interruption had happened a few seconds earlier, halfway through the job.

The checkpoint gives us a much simpler answer. On the next invocation, Wisteria restored the filesystem to the moment before Zlib began. It checked the three earlier tools, built Zlib again and carried on. The earlier work survived, and the retry started with a clean target.

That checkpoint rolls forward as each package finishes. Its job is to protect the work immediately in front of us. By the time Python comes along, the useful place to return to is the point where both of its libraries are ready.

At the end of the chapter, we wanted a place we could come back to even after months of work. First we removed temporary documentation, old Libtool files and the entire `/tools` directory. Then we compiled and ran the C and C++ programs again. The target could now build software using its own tools under `/usr`.

With the chroot closed and the temporary mounts gone, Wisteria saved the whole cleaned tree, including the sources, in `section3-ready.tar.xz`. The archive came to about 1.14 GiB.

We interrupted the compressor partway through. The next run found the completed cleanup record, discarded the incomplete archive and started compression again. Later, we stopped just after the verified archive had been published. This time the runner checked the existing file and adopted it.

For a final check, we unpacked the backup into an empty directory beside the original. Over 20,000 paths matched, right down to the ownership, permissions and which names referred to the same underlying file.

That permanent backup gives us a way to start Chapter 8 over from the beginning. The rolling checkpoint lets us get back to yesterday afternoon’s work when one package goes sideways.

## 4. The tools that stay

### Building a compiler with a compiler

By now, Wisteria can compile a C program, run a shell script and unpack a source archive. So why does Chapter 8 ask us to build so many familiar packages again?

Consider Python. The version we just built has enough features to help build other software. Some of the libraries that give Python its wider range of abilities are still waiting their turn. Once OpenSSL is available, for example, Python can build the module that gives it access to secure network connections.

The same idea runs through the chapter. Each earlier build gave us enough of a tool to get to the next stage. Now we can build the versions we want to live with, using the libraries, headers and utilities that have become available along the way.

Chapter 8 installs 80 packages. Early on, it replaces the C library. A little later, it replaces the assembler and linker, followed by the compiler itself. By the time we reach the far end of the chapter, the system has an editor, a manual reader, tools for working with filesystems and the software that will eventually manage services at boot.

It’s worth lingering on the C library, because its work is so easy to overlook.

Suppose a little program wants to print today’s date. It needs to know what time it is, how to interpret that time in a particular place and how to turn the answer into something a person can read. The C library provides functions for all of that. It also handles everyday jobs like opening files, allocating memory and looking up a username.

Wisteria uses the GNU C Library, usually called Glibc. Alongside it comes the dynamic loader. When you start a program that uses shared libraries, the loader finds the libraries it needs, maps them into memory and connects the program’s references to the functions they provide.

Replacing such a central piece of the system calls for some care. Wisteria builds the new Glibc and runs its test suite before installing it. After installation, it starts a fresh chroot for the checks. A process that was already running could still have the old library mapped into memory. A newly started program gives us a look at what the next person to use the system will get.

The new Glibc 2.44 passed 6,767 tests on `build-001`. One failure took us back to the peculiarities of working inside a chroot.

The test, `io/tst-lchmod`, tried to make a mount namespace private and got an invalid-argument error. Later it saw a different pathname for a file it had opened. The device number and inode number still matched. Those two numbers identify the underlying file, so we had good evidence that both names referred to the same thing.

The pinned LFS book documents this particular failure in a chroot. The detailed evidence lined up with it, and the installation went ahead. In the fresh environment, C and C++ programs compiled, linked and ran. Account lookups worked, the loader found the right libraries, and all 34 selected locale character maps passed their checks.

### The trouble with a single red line

A build log can make a perfectly good afternoon look alarming. Sometimes the most interesting question is who printed the message and what they were trying to accomplish.

Take Binutils, the collection that includes the assembler and linker. One of its other tools, `gprofng`, helps programmers study how a program spends its time. A useful profile can show which function called which other function, all the way down to the part doing the expensive work.

During the Binutils tests, a little program compiled and ran. The profiler converted its data into a profile. Then the test went looking for the tree of function calls and came back with a short complaint. `No calltree`.

That was the only failure among nearly six thousand passing tests. It also appeared in the LFS release’s reference results. We could go a step further and see why.

The executable was designed to run at different addresses in memory. The profiler’s map gave the machine code a file offset of zero. The executable’s own section table put the code at hexadecimal offset `0x10a0`. The converter had a known limitation with this kind of executable, and the two records showed it in action.

Wisteria could now recognize that particular combination of evidence. A different profiler error would still stop the build for review.

The compiler suite gave us an even better story. The final GCC build and tests took nearly three hours. Across six suites, there were 511,240 passing results, 72 failures and two unexpected successes. The individual cases had been accounted for against the release evidence. There were also thousands of tests marked as expected failures or unsupported on this system.

Then Wisteria spotted two lines in the detailed logs that read `ERROR: Failed to mmap`. Installation stopped.

One of the tests was checking AddressSanitizer, a tool that helps programmers catch memory errors. To test its response to a memory allocation failure, the test set the amount of address space the process could use to zero and asked for memory. It wanted to see that exact error message.

The test ran once for C and once for C++. Both times, the compiler built the program successfully, the program failed in the expected way and the test harness confirmed that the message appeared. Wisteria’s log checker had counted the program’s own diagnostic as an extra test result.

We corrected the check and replayed the saved reports. There was still a decision to make. Ordinarily, recovery would restore the previous checkpoint and build the unfinished package again. This time we had a complete, tested compiler sitting in its build directory, ready for installation.

We chose to continue from there. First we verified the checkpoint, the 29 earlier packages, the build directory and the original test reports. We compared the installed parts of the target against the checkpoint to make sure the failed review had left them alone. Then we ran the original installation steps and every compiler and linker check.

Once those checks passed, the build recorded GCC as package number 30 and released the checkpoint. The original reports survived alongside the corrected interpretation. That saved us another long afternoon and gave us a particularly good example of why the raw logs are worth keeping.

### A terminal for Vim

Some of the most revealing tests come from software you might use every day.

Vim’s first test run produced 24 failures. In 23 of them, the editor exited while the test was still going on. In the remaining case, the test went looking for an output file and couldn’t find it.

If you’ve ever opened Vim in a terminal, you know how much of the experience depends on the conversation between the two. You press a key. The terminal sends input. Vim moves the cursor, redraws part of the screen and waits for the next key.

An automated build usually runs with its input and output connected to files or pipes. A program can tell whether it’s talking to a terminal, and that answer can change how it behaves.

We replayed the affected tests with a pseudo-terminal, a piece of kernel machinery that lets a program experience a terminal session while another program supplies the input. The early exits went away.

That experiment exposed a second detail. The helper running the terminal session had become the value of the `SHELL` environment variable. Vim consulted that variable when it needed to launch a subprocess. Giving Vim Bash as its shell again cleared up the remaining trouble.

On the retry, the unprivileged `tester` account ran the suite with a private terminal 80 columns wide and 24 rows high. Vim executed 7,886 tests and reported zero failures. Even the number of tests that ran had changed. The first attempt had ended enough cases early to leave a considerable amount of work undone.

### What we kept

At the end of Chapter 8, Wisteria had a choice about how much information to keep inside its programs.

A compiler can record the relationship between machine instructions and the source lines that produced them. It can also preserve names and information about variables and types. A debugger can use those details to show you where a program stopped and what it was doing when it got there.

Removing that information can save a great deal of space. For this first milestone, we chose to skip the book’s optional system-wide stripping pass. Some packages make their own choices during installation. Vim’s installer, for example, had already stripped the `vim` and `xxd` executables.

Before cleanup, Wisteria took an inventory of the installed binaries and libraries. It checked for debugging sections in samples including Glibc and GCC, then calculated a digest covering the contents of the whole collection.

There was plenty to remove. On `build-001`, the cleanup found 66 entries under `/tmp`, 77 Libtool archives and 11 paths belonging to the temporary compiler. The `tester` account had finished its work, too.

We interrupted cleanup after deletion. The rolling checkpoint brought back the files and the account, ready for a clean retry. After the successful run, the inventory of 2,489 executable and library files and 35 archives gave exactly the same digest as before.

The temporary tools were gone. The programs and libraries we had checked still held every byte they’d had when the last package finished installing.

## 5. What a login feels like

### A small disagreement about English

By the time the last package was installed, Wisteria could compile a program, run a shell, and read the time. There was still a question about what kind of experience a person would have on opening that shell.

Imagine sitting down at a terminal and typing a long command. You notice a mistake near the beginning. You press Home, move a few characters to the right, and hit Delete. The cursor goes where you expect, the character disappears, and you carry on. A surprising number of decisions went into making those few seconds feel ordinary.

Before we got to the keyboard, we needed to decide what the system would do with text. We chose American English and UTF-8 as the everyday defaults. The locale carrying those choices is called `en_US.UTF-8`. Glibc had already installed the data during the big package build. Now it was time to select it.

A locale bundles together conventions that programs can request from the C library. One part tells a program which characters it can display. Another describes how to format a monetary amount. There are conventions for sorting words, showing dates, and writing telephone numbers.

We checked a few values from the installed data before making anything permanent. The character encoding should be UTF-8. The international currency symbol should be USD followed by a space. The international telephone prefix should be 1. For the language, the script expected the word English.

The first run stopped right there.

Glibc returned **American English**. We looked at the locale definition in the target, and there it was, in full. The library had answered the question correctly. We had written the wrong answer into the check.

So we corrected the expectation and reran the step. This time the language, the currency, the dialing prefix, and the character map all checked out. We could move on to the two files that make the choice visible to a login shell.

### One default, two kinds of terminal

The first file, `/etc/locale.conf`, is almost comically short. It sets a variable called `LANG` to `en_US.UTF-8`. A booted system can use that file to establish its default locale.

In our chroot, we enter through a shell. We wanted a new login to pick up the same setting, so we gave Bash a profile to read. The profile lives at `/etc/profile` and applies across the system. It reads the default and exports the setting, which means that programs started by the shell can see it too.

Here’s where an old setting can get in the way. Suppose the process that launched your shell already had `LC_ALL=C` in its environment. That one variable takes precedence over the default for every locale category. You could set `LANG` to American English and see the right value when you inspected it, while the programs you launched continued to behave as though the locale were C.

The profile clears inherited locale overrides first. Then it checks what kind of terminal the shell is using.

For a regular terminal emulator, the system default works well. If the terminal identifies itself as the Linux console, the profile selects `C.UTF-8`. The console has a limited set of characters it can draw, and this choice gives it simpler conventions while keeping UTF-8 encoding. A session with no terminal type set gets the ordinary default.

We tested the distinction by starting fresh login shells with different values of `TERM`, the variable that identifies the terminal. We tried a clean environment, then deliberately supplied stale settings. We asked the child processes what language setting they had inherited and checked the character encoding from inside each session.

We also tried both paths listed in `/etc/shells`. The file tells programs which shells are valid choices for a login. It lists `/bin/sh` and `/bin/bash`. Both paths lead to the installed Bash executable, which can adjust its behavior depending on the name used to start it.

That gave us a way to check console behavior in a chroot. Choosing the actual font and keyboard map for a virtual console would come later, when we had a machine to boot.

### The Delete key

When you press Delete in a terminal, the terminal can send a sequence of bytes that begins with Escape. The program reading those bytes needs to know what action you meant.

Bash uses a library called Readline for editing commands. Readline has a system-wide configuration file called `/etc/inputrc`. One of the lines we installed associates the sequence Escape, left bracket, 3, tilde with the action `delete-char`. That’s how a key press can become an instruction to remove the character under the cursor.

Home and End are particularly interesting because terminals can send different sequences for the same key. Our file includes several ways to say “go to the beginning of the line.” The Linux console, xterm, and Konsole can each get the behavior they expect.

A file can contain all the right words and still have no effect. Maybe a user has a personal configuration that takes precedence. Maybe the program reading the file interpreted a setting differently. We wanted to see what Bash had actually loaded.

The verifier started an interactive Bash session with an empty home directory and asked Readline to print its active settings and key bindings. It checked five settings and twelve bindings. Then we repeated the check with the two terminal types. Every item matched.

There’s a lovely bit of continuity here. Early in the build, Bash was a tool we needed so we could run other scripts. By this point we were checking how it would feel to edit a line at the prompt.

### A system that knows its name

The last configuration checks covered things a program might ask about its surroundings. What time zone am I in? Where does the name `localhost` lead? Which services are configured to start on a future boot?

The target reported UTC. Its local hosts file still carried the build host’s name, `dhd`, alongside `localhost`. We checked that the local name resolved to both the IPv4 and IPv6 loopback addresses, the addresses a machine uses to talk to itself.

There was one more lesson about asking the right question. Our first IPv4 lookup used a utility that filters results based on the network interfaces available. The verifier ran in an isolated network with only loopback, so the utility filtered out the result we wanted to see. Asking the system’s name service for each address family directly gave us both answers.

For systemd, we inspected the configuration and service links on disk. Those links tell us which services the system is set up to start. A real boot would give us a chance to watch them start, wire up a network interface, and see the journal collect messages. We’d also need to choose a disk layout, write a filesystem table, build a kernel, and configure GRUB to load it.

We left those jobs for a future boot target and turned to a question we could answer right away. What would a program inside this system call it?

Chapter 8 had left a one-line placeholder in `/etc/os-release`. We replaced it with the full release information and added two companion files. The system now identified itself as Linux From Scratch 13.1-systemd. In the two places the book left for a personal codename, we put **wisteria**.

We asked Python inside the chroot to read the system’s identity. It returned the expected release and codename. The system we’d been calling Wisteria could finally tell us its name.

## 6. Two empty directories

### The difference between a working build and a repeatable one

For most of the project, we had a favorite build directory. We called it `build-001`.

It had a history. A package might have taken two attempts. A test might have taught us to change a check. Once, we had a fully tested compiler sitting there while we worked out why the installer had stopped. We learned a great deal from that directory, and it gave us a working reference for everything that followed.

Imagine handing someone the scripts at the end of that process. They have the finished version of every recipe. They have none of the history inside that first directory. Would they arrive at the same place?

We wanted to answer that question with two fresh runs. We chose `build-004` and `build-005` because both names were unused. We had already used the two numbers in between for earlier work on preparation and interrupted builds.

We fixed the Git revision, the build host, the number of parallel jobs, and the release codename. Each run would have four jobs available. Both would use the same verified source cache, and each would unpack and build its own copies.

The shared cache held the original downloads. A source archive for GCC, for example, could supply both runs with the same starting material. Every object file, library, and executable had to be built again for the second target.

The driver ran the builds one at a time. It went through the same Windows launchers we had been using throughout the project. At each stage it checked that the checkout still matched the original commit. Each target had its own logs, its own progress records, and its own permanent backup of the temporary system.

The first build had to pass a final test before the second one could begin.

### What happens when you press Enter

Here’s the whole idea of the test. Start the Bash we just built. Ask the GCC we just built to compile a C program. Then run it with the libraries we just built.

We kept the program small on purpose. It writes a line of text to standard output, flushes the output, and returns zero on success. If either the write or the flush fails, it returns a failure status.

Why bother with the flush? A library can keep a little bit of output in memory and send it along later. That saves work when a program makes lots of small writes. For this test, we wanted the program to know whether it had actually delivered its message before it reported success.

The compiler reads the C source and finds the declaration for the output function in the standard headers. It turns the code into instructions for the processor. The linker then brings together the program and the pieces it needs to start up. It records a dependency on the shared C library, `libc.so.6`.

A shared library lets many programs use the same installed code. The executable carries information about what it needs so those pieces can be found when it starts.

We looked inside the executable before running it. Linux uses a format called ELF for files like this. Among the details in that file is the path of the program interpreter. For our test it was `/lib64/ld-linux-x86-64.so.2`, the dynamic loader.

That path is worth pausing over. During the early compiler builds we had spent time checking where the tools looked for the target’s headers and libraries. Now we were about to ask the kernel to follow a path written into a program by the finished compiler.

When we ran the program, the kernel read the executable and started the loader. The loader found the shared library and arranged for the program to use its functions. The startup code called the program’s main function. It wrote the message, flushed the output, and returned.

**wisteria-c-ok**

We checked the exact bytes of the output, right down to the newline at the end. We checked the exit status separately. Then we looked at the evidence from the build that had produced it.

The first target passed. The driver started again with the second empty directory.

### Reading the report

When the second run finished, the two columns of the report agreed on the things we had set out to measure.

Each build had verified 94 source files and produced six ready receipts. The receipts told us which recipes had run, in which order, and which inputs they used. We compared all 113 ordered records. They matched.

Both builds had verified 80 native packages. Their recorded test decisions and exit codes agreed. The release files matched down to the last byte. Each chroot reported Bash 5.3.0 and GCC 16.2.0. The two C programs asked for the same loader and shared library, printed the same message, and exited with status zero.

It was especially satisfying to see the GCC results line up. Each suite had recorded 511,240 passes, 72 documented failures, and two unexpected successes. We compared the actual lists of failures and unexpected successes. Those matched too.

There was a final section in the report that gave us a different kind of answer. It listed the differences between the two filesystems.

Each tree contained 58,722 entries. Almost every path existed in both trees. Where the paths matched, the file types, ownership, permissions, and symbolic link destinations all agreed.

Then we looked at the bytes inside the files. **6,664 files differed.**

That sounds like a lot. It helps to look closely at one of them.

### Four bytes in a Python file

Python often saves a compiled form of its source code in a file ending in `.pyc`. When you import a module later, Python can use that saved bytecode. It needs some way to tell whether the source has changed since it made the file.

One way to do that is to store the source file’s modification time in the header of the bytecode file. The header comes before the compiled code. It tells Python a little about the file it is about to read.

We compared the two copies of every differing Python bytecode file. In each case, we found four bytes that held a timestamp. Everything before those four bytes matched. Everything after them matched too.

That accounted for 6,540 differences in one go.

The other 124 included generated documentation, libraries, executables, archives, and a cache used by the dynamic linker. We also found a different machine ID in each system. That’s a useful property for two installations that need their own identities. The account records differed in their dates.

Each build also had one extra file under `/var/tmp` with a name beginning with `.#sfdisk`. The names and contents differed. They were sparse files, which means much of their apparent size represented empty space that took up very little room on disk.

We could now give a precise answer to the question we started with. We could repeat the whole build from an empty directory, check the same package decisions, and run the same program in the finished system. Getting every file to match byte for byte would take a further round of work.

For the first milestone, we had our answer. We saved the report, recorded the results, and tagged that point in the project’s history as `milestone-1`.

## What happens to M4?

There’s one loose end worth following into the next phase. It begins with a small program we met twice along the way.

M4 takes text and expands macros in it. You can give a name to a piece of text, then use that name wherever you want the text to appear. In one of our checks, we taught M4 that the word `wisteria` meant `hello`. Then we gave it the word `wisteria` on a line of its own. It printed `hello`.

The first time we built M4, we needed a working copy for the temporary system. The second time, we wanted the version that would stay. We tested it, installed it, and checked that it could still give us that greeting.

Now imagine we want to give someone a copy of M4 for their own Wisteria machine. We could hand them the source and the recipe and let them spend time building and testing it. We’ve chosen another approach for the next phase. We’ll build a package once for a compatible set of machines and give those machines an archive of the tested files.

That sounds simple until you open the finished system and try to work out exactly what went into the installation.

### A manual that belongs to everybody

In `build-004`, we found the executable at `/usr/bin/m4`. There was a manual page, a longer manual spread across three Info files, and 27 translation catalogs. A search for files with M4 in their names also turned up a Vim syntax file. Vim can highlight the language used in an M4 file, and it has its own reasons for keeping that definition around.

A filename can give you a clue about what a file does. Knowing who installed it takes a little more work.

Then there’s a file called `/usr/share/info/dir`. Think of it as a table of contents for the manuals on the system. M4 has one entry in it. So does Autoconf, along with many other programs.

Imagine installing M4 on Monday. On Tuesday you add a package with a manual of its own. On Wednesday you decide to remove M4.

We could keep a copy of the table of contents as it looked on Monday morning and restore it on Wednesday. That would take us right back to the moment before M4 arrived. It would also make Tuesday’s manual disappear from the index.

During the first milestone, restoring the whole filesystem was exactly what we wanted when a build failed halfway through. Now we have a working system where people can make changes between installations. The job has changed. We want to take out one package and preserve all the useful things that happened after it arrived.

### The next experiment

Our proposed first step is to give M4 an empty staging directory of its own. We’ll build and test the program, then ask the installer to put the files there. We can look at the result before it touches a target and record what each path contains.

From there we can try the same archive in two disposable views of the systems we built. We can check that the files turn up where they belong and that the command still gives us our little greeting. Then we can put another entry in the shared index and see whether we can remove M4 cleanly.

There’s a satisfying symmetry to the experiment. The first milestone ended by asking two finished systems to build the same small program. The next phase begins with a small program we’ve already built and a question about how to share it.

For now, both systems are there in their own directories, ready for us to come back to. Somewhere inside each one is a compiler that began as an archive of source code on a Debian machine. Given a few lines of C, it can make a new program and run it.

That was the point of the little message at the beginning. We had made a place where we could carry on building.
