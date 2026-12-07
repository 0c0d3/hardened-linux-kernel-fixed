#!/usr/bin/env bash
# Compile the kernel and its modules.
# Build requirements (Ubuntu/Debian):
#   bison flex libelf-dev libdw-dev dwarves gawk dpkg-dev zlib1g-dev
#   libbz2-dev liblzma-dev libzstd-dev libssl-dev pkg-config bc cpio rsync kmod
set -euo pipefail
cd "linux-${VER:-7.0.14}"
make -j"$(nproc)"
echo "built:"
ls -la arch/x86/boot/bzImage vmlinux
