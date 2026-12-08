#!/usr/bin/env bash
# mk-initramfs.sh - minimal initramfs (static busybox) for the vm-triple boot test.
#
# Everything is built under this script's directory (boot/), never outside it.
# The /init script prints a full boot/core report and the final "BOOT-OK" marker,
# then powers the machine off.
#
# Usage: ./mk-initramfs.sh [OUTPUT.cpio.gz]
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

APPLETS=(sh mount umount mkdir cat echo printf uname dmesg grep head tail
         sleep poweroff reboot ls date cut basename dirname sync tr sort wc
         find sed awk)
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
# PID 1 inside the vm-triple test initramfs.
export PATH=/bin

# Mount pseudo-filesystems. devtmpfs first: it provides /dev/console.
mount -t devtmpfs devtmpfs /dev 2>/dev/null || mount -t tmpfs tmpfs /dev 2>/dev/null
mount -t proc proc /proc 2>/dev/null
mount -t sysfs sysfs /sys 2>/dev/null

# The archive has no device nodes, so reconnect stdio to the serial console.
if [ -c /dev/console ]; then
    exec 0</dev/console 1>/dev/console 2>&1
elif [ -c /dev/ttyS0 ]; then
    exec 0</dev/ttyS0 1>/dev/ttyS0 2>/dev/ttyS0 2>&1
fi

echo "=============================================================="
echo "=== VM-TRIPLE BOOT REPORT (category: boot + kernel core) ==="
echo "=============================================================="

echo "--- uname -a ---"
uname -a 2>&1

echo "--- /proc/cmdline ---"
cat /proc/cmdline 2>&1

echo "--- /proc/cpuinfo (model) ---"
grep -m1 -E '^(vendor_id|model name|cpu family|model|stepping)' /proc/cpuinfo 2>&1

echo "--- /proc/cpuinfo flags (relevant) ---"
flags="$(grep -m1 '^flags' /proc/cpuinfo 2>/dev/null)"
if [ -n "$flags" ]; then
    for t in smep smap nx pti pcid umip la57 fsgsbase md_clear ibpb ibrs stibp ssbd
             spec_ctrl amd_ssbd flush_l1d clflushopt clwb invpcid; do
        case " $flags " in
            *" $t "*) printf 'flag %-12s PRESENT\n' "$t" ;;
            * )        printf 'flag %-12s absent\n' "$t" ;;
        esac
    done
else
    echo "no flags line in /proc/cpuinfo"
fi

echo "--- /sys/devices/system/cpu/vulnerabilities/* ---"
if [ -d /sys/devices/system/cpu/vulnerabilities ]; then
    for f in /sys/devices/system/cpu/vulnerabilities/*; do
        [ -f "$f" ] || continue
        printf '%-32s %s\n' "$(basename "$f"):" "$(cat "$f" 2>/dev/null)"
    done
else
    echo "not available in this kernel"
fi

echo "--- /proc/sys/kernel/randomize_va_space ---"
cat /proc/sys/kernel/randomize_va_space 2>&1

echo "--- clocksource (current / available) ---"
if [ -r /sys/devices/system/clocksource/clocksource0/current_clocksource ]; then
    printf 'current:   %s\n' "$(cat /sys/devices/system/clocksource/clocksource0/current_clocksource 2>/dev/null)"
    printf 'available: %s\n' "$(cat /sys/devices/system/clocksource/clocksource0/available_clocksource 2>/dev/null)"
else
    echo "clocksource sysfs not available"
fi

echo "--- ACPI tables (/sys/firmware/acpi/tables) ---"
if [ -d /sys/firmware/acpi/tables ]; then
    ls -la /sys/firmware/acpi/tables 2>&1
else
    echo "ACPI tables dir not present"
fi

echo "--- PCI devices (/sys/bus/pci/devices) ---"
if [ -d /sys/bus/pci/devices ]; then
    for d in /sys/bus/pci/devices/*; do
        [ -e "$d" ] || continue
        printf '%s vendor=%s device=%s class=%s\n' \
            "$(basename "$d")" \
            "$(cat "$d/vendor" 2>/dev/null)" \
            "$(cat "$d/device" 2>/dev/null)" \
            "$(cat "$d/class" 2>/dev/null)"
    done
else
    echo "PCI devices dir not present"
fi

echo "--- dmesg (full) ---"
if dmesg >/tmp/dmesg.txt 2>/dev/null; then
    cat /tmp/dmesg.txt
else
    echo "dmesg not available (restricted?)"
fi

echo "=== END OF REPORT ==="
sync
echo "BOOT-OK"
sync
poweroff -f

# If poweroff returned, exit: with panic=-1 + -no-reboot QEMU stops anyway.
echo "BOOT: poweroff failed, exiting to force a panic" >&2
exit 1
INIT_EOF
chmod 0755 "$STAGE/init"

mkdir -p "$(dirname -- "$OUT")"
( cd "$STAGE" && find . -print0 | cpio --null -o --format=newc 2>/dev/null | gzip -9 ) > "$OUT"
echo "initramfs written: $OUT ($(du -h "$OUT" | cut -f1))"
