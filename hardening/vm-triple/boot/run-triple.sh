#!/usr/bin/env bash
# run-triple.sh - three independent cold boots of the kernel under QEMU/KVM.
# Serial console -> boot/logs/runN-serial.log, qemu stderr -> runN-qemu.err,
# duration/metadata -> runN-meta.txt. Writes only inside boot/.
set -uo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
KERNEL="${KERNEL:-/tmp/opencode/ksrc3/linux-7.3.8/arch/x86/boot/bzImage}"
TIMEOUT="${TIMEOUT:-180}"
MEM="${MEM:-2048}"
CPUS="${CPUS:-2}"
WORKDIR="$SCRIPT_DIR/work"
LOGDIR="$SCRIPT_DIR/logs"
INITRAMFS="$WORKDIR/initramfs.cpio.gz"

mkdir -p "$WORKDIR" "$LOGDIR"

[ -r "$KERNEL" ] || { echo "error: kernel not readable: $KERNEL" >&2; exit 2; }
command -v qemu-system-x86_64 >/dev/null 2>&1 || { echo "error: qemu not found" >&2; exit 2; }
[ -r /dev/kvm ] && [ -w /dev/kvm ] || { echo "error: KVM not usable" >&2; exit 2; }

echo "kernel:    $KERNEL"
echo "initramfs: $INITRAMFS"
echo "accel:     -enable-kvm -cpu host"
echo "resources: ${CPUS} vCPU, ${MEM} MiB"
echo "timeout:   ${TIMEOUT}s"

for n in 1 2 3; do
    LOG="$LOGDIR/run${n}-serial.log"
    ERR="$LOGDIR/run${n}-qemu.err"
    META="$LOGDIR/run${n}-meta.txt"
    rm -f "$LOG" "$ERR" "$META"

    echo "=== cold boot #$n -> $LOG ==="
    start=$(date +%s.%N)
    timeout --foreground "$TIMEOUT" qemu-system-x86_64 \
        -enable-kvm -cpu host \
        -m "$MEM" -smp "$CPUS" \
        -kernel "$KERNEL" -initrd "$INITRAMFS" \
        -append "console=ttyS0,115200 earlyprintk=serial,ttyS0,115200 panic=-1 oops=panic" \
        -display none -monitor none -serial "file:$LOG" -no-reboot \
        2>"$ERR"
    rc=$?
    end=$(date +%s.%N)
    dur=$(awk -v a="$start" -v b="$end" 'BEGIN{printf "%.2f", b-a}')

    if grep -aq 'BOOT-OK' "$LOG" 2>/dev/null; then
        result=PASS
    else
        result=FAIL
    fi

    {
        echo "run=$n"
        echo "result=$result"
        echo "qemu_rc=$rc"
        echo "duration_s=$dur"
        echo "timeout_s=$TIMEOUT"
        echo "kernel=$KERNEL"
    } > "$META"

    echo "    result=$result qemu_rc=$rc duration=${dur}s"
done

echo "done; logs in $LOGDIR"
