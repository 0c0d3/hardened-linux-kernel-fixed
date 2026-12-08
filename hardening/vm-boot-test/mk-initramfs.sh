#!/usr/bin/env bash
# mk-initramfs.sh - build a minimal initramfs used to boot-test a Linux kernel.
#
# The image contains a statically linked busybox and an /init script that:
#   - mounts /proc, /sys and /dev (devtmpfs)
#   - prints "VM-BOOT-OK <uname>" (the success marker consumed by run-vm-test.sh)
#   - runs a few quick checks: /proc/cpuinfo, CPU mitigations, dmesg tail
#   - powers the machine off
#
# Usage:
#   ./mk-initramfs.sh [OUTPUT.cpio.gz]
#
# Environment:
#   BUSYBOX  static busybox binary   (default: /usr/bin/busybox)
#   STAGE    staging directory      (default: <script dir>/work/initramfs)
#
# Default output: <script dir>/work/initramfs.cpio.gz
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BUSYBOX="${BUSYBOX:-/usr/bin/busybox}"
STAGE="${STAGE:-$SCRIPT_DIR/work/initramfs}"
OUT="${1:-$SCRIPT_DIR/work/initramfs.cpio.gz}"

die() { echo "mk-initramfs: $*" >&2; exit 1; }

command -v cpio >/dev/null 2>&1 || die "cpio not found"
command -v gzip >/dev/null 2>&1 || die "gzip not found"
[ -x "$BUSYBOX" ] || die "busybox not found or not executable: $BUSYBOX"

# The initramfs ships no shared libraries, so busybox must be static.
if ldd "$BUSYBOX" 2>&1 | grep -qE '=>|linux-vdso'; then
    die "$BUSYBOX is dynamically linked; install a static busybox (busybox-static)"
fi

# Applets used by /init, plus the shell itself.
APPLETS=(sh mount umount mkdir cat echo printf uname dmesg grep head tail
         sleep poweroff reboot ls date cut basename sync)
available="$("$BUSYBOX" --list)"
for a in "${APPLETS[@]}"; do
    grep -qx -- "$a" <<<"$available" || die "busybox is missing applet: $a"
done

# Fresh staging tree.
rm -rf "$STAGE"
mkdir -p "$STAGE"/{bin,dev,proc,sys,tmp,etc}
cp "$BUSYBOX" "$STAGE/bin/busybox"
for a in "${APPLETS[@]}"; do
    ln -s busybox "$STAGE/bin/$a"
done

# /init is PID 1 inside the VM.
cat > "$STAGE/init" <<'INIT_EOF'
#!/bin/sh
# PID 1 inside the test initramfs.
export PATH=/bin

# Mount pseudo-filesystems. devtmpfs first: it provides /dev/console.
mount -t devtmpfs devtmpfs /dev 2>/dev/null || mount -t tmpfs tmpfs /dev 2>/dev/null
mount -t proc proc /proc 2>/dev/null
mount -t sysfs sysfs /sys 2>/dev/null

# The archive has no device nodes, so the kernel may not have found
# /dev/console before running us. Reconnect stdio now that devtmpfs exists.
if [ -c /dev/console ]; then
    exec 0</dev/console 1>/dev/console 2>&1
elif [ -c /dev/ttyS0 ]; then
    exec 0</dev/ttyS0 1>/dev/ttyS0 2>/dev/ttyS0 2>&1
fi

echo "=============================================================="
echo "VM-BOOT-OK $(uname -a)"
echo "=============================================================="

echo "--- /proc/cmdline ---"
cat /proc/cmdline 2>/dev/null

echo "--- /proc/cpuinfo ---"
grep -m1 -E '^(model name|vendor_id)' /proc/cpuinfo 2>/dev/null || head -n 5 /proc/cpuinfo 2>/dev/null

echo "--- CPU mitigations ---"
if [ -d /sys/devices/system/cpu/vulnerabilities ]; then
    for f in /sys/devices/system/cpu/vulnerabilities/*; do
        [ -f "$f" ] || continue
        printf '%-32s %s\n' "$(basename "$f"):" "$(cat "$f" 2>/dev/null)"
    done
else
    echo "not available in this kernel"
fi

echo "--- dmesg (tail) ---"
if dmesg >/tmp/dmesg.txt 2>/dev/null; then
    tail -n 15 /tmp/dmesg.txt
else
    echo "dmesg not available (restricted?)"
fi

echo "VM-BOOT-DONE"
sync
poweroff -f

# If poweroff returned, exit: with panic=-1 + -no-reboot QEMU stops anyway.
echo "VM-BOOT: poweroff failed, exiting to force a panic" >&2
exit 1
INIT_EOF
chmod 0755 "$STAGE/init"

mkdir -p "$(dirname -- "$OUT")"
( cd "$STAGE" && find . -print0 | cpio --null -o --format=newc 2>/dev/null | gzip -9 ) > "$OUT"
echo "initramfs written: $OUT ($(du -h "$OUT" | cut -f1))"
