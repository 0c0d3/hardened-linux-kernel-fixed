#!/usr/bin/env bash
# Apply the hardening delta on top of the running distribution config.
# Run inside the kernel source tree (linux-<version>/).
set -euo pipefail
BASE_CONFIG="${BASE_CONFIG:-/boot/config-$(uname -r)}"
[ -f .config ] || cp "$BASE_CONFIG" .config
cp .config .config.original

make olddefconfig
S=scripts/config

# Defence-in-depth options that do not remove features the desktop needs.
$S --enable RANDOMIZE_KSTACK_OFFSET
$S --enable RANDOMIZE_KSTACK_OFFSET_DEFAULT
$S --enable INIT_ON_FREE_DEFAULT_ON
$S --enable DEBUG_LIST
$S --enable BUG_ON_DATA_CORRUPTION
$S --enable IO_STRICT_DEVMEM
$S --enable SCHED_STACK_END_CHECK
$S --enable DEBUG_WX
$S --enable SECURITY_YAMA
$S --enable SECURITY_LANDLOCK

# Vanilla tree has no Ubuntu signing certs.
$S --set-str SYSTEM_TRUSTED_KEYS ""
$S --set-str SYSTEM_REVOCATION_KEYS ""

# Distinguish the build from the stock kernel.
$S --set-str LOCALVERSION "-hardened"

# Never turn compiler warnings into build failures.
$S --disable WERROR

make olddefconfig
make syncconfig >/dev/null

echo "== effective changes =="
diff <(sort .config.original) <(sort .config) | grep -E '^[<>] CONFIG_' || true
echo "== release =="
make -s kernelrelease
