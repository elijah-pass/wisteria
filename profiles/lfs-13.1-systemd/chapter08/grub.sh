#!/bin/bash
# LFS 13.1-systemd, sections 8.65.1 and 8.65.2 — GRUB-2.14.
# https://www.linuxfromscratch.org/lfs/view/13.1-systemd/chapter08/grub.html

# GRUB's startup code depends on its own compiler and linker settings.
# Brace expansion names all four flag variables in a single unset.
unset {C,CPP,CXX,LD}FLAGS

# The 2.14 configure probe can select the wrong image-base option.
# The book's deliberately invalid option makes the probe take its fallback.
sed -i 's/--image-base/--nonexist-linker-option/' configure

# On this x86_64 build the default PC platform produces i386-pc modules
# for BIOS. Omit EFI emulation and allow newer Flex warnings.
./configure --prefix=/usr     \
            --sysconfdir=/etc \
            --disable-efiemu  \
            --disable-werror
make
make install

# Each firmware target needs its own object files. Cleaning the source
# tree leaves the installed BIOS modules in /usr/lib/grub/i386-pc.
# The second installation adds the 64-bit UEFI modules alongside them.
make clean
./configure --prefix=/usr       \
            --sysconfdir=/etc   \
            --target=x86_64     \
            --with-platform=efi \
            --disable-efiemu    \
            --disable-werror
make
make install

# Chapter 8 installs tools and modules inside the target. Chapter 10
# covers bootloader deployment. The book advises against running the
# upstream suite here because it depends on packages outside LFS.
printf '%s\n' 'upstream-suite=not-run' 'reason=dependencies-outside-LFS' \
    'platforms=i386-pc,x86_64-efi' 'decision=accepted' > "$section4_test_results/status.txt"
