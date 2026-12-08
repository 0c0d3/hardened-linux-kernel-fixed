#!/usr/bin/env bash
# run-vm-test.sh - boot-test a Linux kernel in QEMU with a minimal initramfs.
#
# IMPORTANT (kernel image permissions):
#   /boot/vmlinuz* images are often mode 0600 owned by root. This script never
#   uses sudo. Either copy the image to a readable path first (as root), e.g.
#       install -m 0644 /boot/vmlinuz-7.0.14-opencode-hardened /tmp/vmlinuz-test
#   or run this script as root. An unreadable image produces an explanatory
#   error, not a silent failure.
#
# Usage:
#   ./run-vm-test.sh /path/to/vmlinuz [extra qemu args...]
#
# Environment:
#   TIMEOUT  seconds before QEMU is killed            (default: 120)
#   MEM      guest RAM in MiB                        (default: 512)
#   CPUS     guest vCPUs                             (default: 2)
#   KVM      auto|1|0, use KVM when available         (default: auto)
#   LOG      serial log path                         (default: <script dir>/logs/vm-boot-<timestamp>.log)
#   WORKDIR  build directory                         (default: <script dir>/work)
#
# Exit status: 0 only if the serial log contains "VM-BOOT-OK".
set -uo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TIMEOUT="${TIMEOUT:-120}"
MEM="${MEM:-512}"
CPUS="${CPUS:-2}"
KVM="${KVM:-auto}"
WORKDIR="${WORKDIR:-$SCRIPT_DIR/work}"
LOG="${LOG:-$SCRIPT_DIR/logs/vm-boot-$(date +%Y%m%d-%H%M%S).log}"

usage() {
    cat >&2 <<EOF
usage: $(basename "$0") <vmlinuz> [extra qemu args...]
  env: TIMEOUT=$TIMEOUT MEM=$MEM CPUS=$CPUS KVM=$KVM
EOF
}

[ $# -ge 1 ] || { usage; exit 2; }
KERNEL="$1"
shift

[ -f "$KERNEL" ] || { echo "error: kernel image not found: $KERNEL" >&2; exit 2; }
if [ ! -r "$KERNEL" ]; then
    cat >&2 <<EOF
error: kernel image is not readable: $KERNEL

/boot kernel images are commonly mode 0600 owned by root. This script never
uses sudo. Copy the image to a readable location first, e.g. as root:
  install -m 0644 "$KERNEL" /tmp/vmlinuz-test
or run this script as root.
EOF
    exit 2
fi

command -v qemu-system-x86_64 >/dev/null 2>&1 || {
    echo "error: qemu-system-x86_64 not found" >&2
    exit 2
}

mkdir -p "$WORKDIR" "$(dirname -- "$LOG")"
INITRAMFS="$WORKDIR/initramfs.cpio.gz"
STAGE="$WORKDIR/initramfs" "$SCRIPT_DIR/mk-initramfs.sh" "$INITRAMFS" || {
    echo "error: failed to build the initramfs" >&2
    exit 2
}

kvm_usable() { [ -r /dev/kvm ] && [ -w /dev/kvm ]; }
ACCEL=()
case "$KVM" in
    1|yes|true)
        kvm_usable || { echo "error: KVM requested but /dev/kvm is not readable/writable" >&2; exit 2; }
        ACCEL=(-enable-kvm -cpu host)
        ;;
    0|no|false)
        ;;
    auto)
        if kvm_usable; then
            ACCEL=(-enable-kvm -cpu host)
        fi
        ;;
    *)
        echo "error: KVM must be auto, 1 or 0 (got '$KVM')" >&2
        exit 2
        ;;
esac

echo "kernel:    $KERNEL"
echo "initramfs: $INITRAMFS"
echo "accel:     ${ACCEL[*]:-tcg}"
echo "log:       $LOG"
echo "timeout:   ${TIMEOUT}s"

timeout --foreground "$TIMEOUT" qemu-system-x86_64 \
    "${ACCEL[@]}" \
    -m "$MEM" -smp "$CPUS" \
    -kernel "$KERNEL" -initrd "$INITRAMFS" \
    -append "console=ttyS0,115200 earlyprintk=serial,ttyS0,115200 panic=-1 oops=panic" \
    -display none -monitor none -serial "file:$LOG" -no-reboot \
    "$@"
QEMU_RC=$?

echo
if grep -aq -- "VM-BOOT-OK" "$LOG" 2>/dev/null; then
    echo "PASS: kernel booted to userspace"
    grep -a -- "VM-BOOT-OK" "$LOG" | head -n 1
    echo "log: $LOG"
    exit 0
fi

echo "FAIL: 'VM-BOOT-OK' not found in the serial log (qemu exit code: $QEMU_RC)"
[ "$QEMU_RC" -eq 124 ] && echo "      QEMU was killed after the ${TIMEOUT}s timeout"
grep -aE 'Kernel panic|Attempted to kill init|not syncing' "$LOG" 2>/dev/null | tail -n 5
echo "--- last lines of $LOG ---"
tail -n 40 "$LOG" 2>/dev/null
exit 1
