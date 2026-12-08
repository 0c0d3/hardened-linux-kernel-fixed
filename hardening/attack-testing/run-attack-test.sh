#!/usr/bin/env bash
# run-attack-test.sh - boot a kernel in QEMU and run a bounded trinity stimulus.
#
# This runs ONLY inside QEMU. It never touches the host system.
#
# Usage:
#   ./run-attack-test.sh [vmlinuz] [extra qemu args...]
#
# Environment:
#   TIMEOUT  seconds before QEMU is killed            (default: 420)
#   MEM      guest RAM in MiB                        (default: 1024)
#   CPUS     guest vCPUs                             (default: 4)
#   KVM      auto|1|0, use KVM when available         (default: auto)
#   LOG      serial log path                         (default: <script dir>/logs/attack-<timestamp>.log)
#   WORKDIR  build directory                         (default: <script dir>/work)
#
# Exit status: 0 only if the serial log does NOT contain kernel failure markers
# (Kernel panic / Oops / BUG: / general protection).
set -uo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DEFAULT_KERNEL="$SCRIPT_DIR/../vm-boot-test/work/vmlinuz-7.0.14-opencode-hardened"
KERNEL="${1:-$DEFAULT_KERNEL}"
if [ $# -ge 1 ]; then
    shift
fi

TIMEOUT="${TIMEOUT:-420}"
MEM="${MEM:-1024}"
CPUS="${CPUS:-4}"
KVM="${KVM:-auto}"
WORKDIR="${WORKDIR:-$SCRIPT_DIR/work}"
LOG="${LOG:-$SCRIPT_DIR/logs/attack-$(date +%Y%m%d-%H%M%S).log}"

[ -f "$KERNEL" ] || { echo "error: kernel image not found: $KERNEL" >&2; exit 2; }
if [ ! -r "$KERNEL" ]; then
    echo "error: kernel image is not readable: $KERNEL" >&2
    echo "copy it to a readable location first (no sudo used by this script)." >&2
    exit 2
fi

command -v qemu-system-x86_64 >/dev/null 2>&1 || {
    echo "error: qemu-system-x86_64 not found" >&2
    exit 2
}

mkdir -p "$WORKDIR" "$(dirname -- "$LOG")"
INITRAMFS="$WORKDIR/initramfs-fuzz.cpio.gz"
STAGE="$WORKDIR/initramfs" "$SCRIPT_DIR/mk-initramfs-fuzz.sh" "$INITRAMFS" || {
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
echo "cpus/mem:  ${CPUS}/${MEM}M"

START_TS=$(date +%s)
timeout --foreground "$TIMEOUT" qemu-system-x86_64 \
    "${ACCEL[@]}" \
    -m "$MEM" -smp "$CPUS" \
    -kernel "$KERNEL" -initrd "$INITRAMFS" \
    -append "console=ttyS0,115200 earlyprintk=serial,ttyS0,115200 panic=-1 oops=panic" \
    -display none -monitor none -serial "file:$LOG" -no-reboot \
    "$@"
QEMU_RC=$?
END_TS=$(date +%s)
DURATION=$((END_TS - START_TS))

echo
echo "duration: ${DURATION}s (qemu exit code: $QEMU_RC)"
[ "$QEMU_RC" -eq 124 ] && echo "note: QEMU was killed after the ${TIMEOUT}s timeout"

# Basic run markers.
if grep -aq -- "=== KTEST START ===" "$LOG" 2>/dev/null; then
    echo "marker: KTEST START found"
else
    echo "marker: KTEST START NOT found"
fi
if grep -aq -- "=== KTEST END ===" "$LOG" 2>/dev/null; then
    echo "marker: KTEST END found"
else
    echo "marker: KTEST END NOT found"
fi
grep -a "TRINITY-EXIT:" "$LOG" 2>/dev/null | tail -n 1 || echo "marker: TRINITY-EXIT not found"
grep -a "KTEST-MARKERS" "$LOG" 2>/dev/null | tail -n 1 || echo "marker: KTEST-MARKERS not found"

# Failure detection. oops=panic means an oops becomes a panic; we check for both.
# Avoid matching the boot command line which legitimately contains "oops=panic".
FAIL=0
if grep -avE "Command line:|Kernel command line:|oops=panic" "$LOG" 2>/dev/null \
    | grep -aqE "Kernel panic|\\[.*\\] Oops|BUG:|general protection fault"; then
    FAIL=1
fi

if [ "$FAIL" -ne 0 ]; then
    echo "RESULT: FAIL - kernel failure marker found in log"
    grep -aE "Kernel panic|Oops|BUG:|general protection fault" "$LOG" 2>/dev/null | head -n 20
    echo "log: $LOG"
    exit 1
fi

if ! grep -aq -- "=== KTEST START ===" "$LOG" 2>/dev/null; then
    echo "RESULT: FAIL - test did not start (no KTEST START marker)"
    echo "--- last lines of $LOG ---"
    tail -n 40 "$LOG" 2>/dev/null
    echo "log: $LOG"
    exit 1
fi

echo "RESULT: PASS - no panic/oops/BUG/GPF markers detected"
echo "log: $LOG"
exit 0
