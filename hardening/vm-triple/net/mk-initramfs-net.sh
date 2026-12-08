#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BUSYBOX="${BUSYBOX:-/usr/bin/busybox}"
TRINITY="${TRINITY:-/usr/bin/trinity}"
STAGE="$SCRIPT_DIR/work/initramfs"
OUT="$SCRIPT_DIR/work/initramfs-net.cpio.gz"

die() { echo "mk-initramfs: $*" >&2; exit 1; }
command -v cpio >/dev/null 2>&1 || die "cpio not found"
command -v gzip >/dev/null 2>&1 || die "gzip not found"
[ -x "$BUSYBOX" ] || die "busybox not found: $BUSYBOX"
[ -x "$TRINITY" ] || die "trinity not found: $TRINITY"

rm -rf "$STAGE"
mkdir -p "$STAGE"/{bin,sbin,dev,proc,sys,tmp,etc,lib64,lib/x86_64-linux-gnu,usr/bin}

cp "$BUSYBOX" "$STAGE/bin/busybox"
# Applets
APPLETS=(sh mount umount mkdir cat echo printf uname dmesg grep head tail sleep poweroff reboot ls date cut basename sync ip ping timeout sed awk tr wc sort uniq find xargs cp mv ln)
available="$("$BUSYBOX" --list)"
for a in "${APPLETS[@]}"; do
    if grep -qx -- "$a" <<<"$available"; then
        ln -sf busybox "$STAGE/bin/$a"
    fi
done

# Trinity (dynamic) + libs
cp "$TRINITY" "$STAGE/bin/trinity"
# Copy required libs (resolve symlinks)
cp -L /lib/x86_64-linux-gnu/libc.so.6 "$STAGE/lib/x86_64-linux-gnu/libc.so.6"
cp -L /lib64/ld-linux-x86-64.so.2 "$STAGE/lib64/ld-linux-x86-64.so.2"
# also common location
mkdir -p "$STAGE/lib/x86_64-linux-gnu"
cp -L /lib/x86_64-linux-gnu/ld-linux-x86-64.so.2 "$STAGE/lib/x86_64-linux-gnu/ld-linux-x86-64.so.2" 2>/dev/null || true

cat > "$STAGE/init" <<'INIT'
#!/bin/sh
export PATH=/bin:/sbin:/usr/bin

mount -t devtmpfs devtmpfs /dev 2>/dev/null || mount -t tmpfs tmpfs /dev 2>/dev/null
mkdir -p /dev/pts /dev/shm
mount -t proc proc /proc 2>/dev/null
mount -t sysfs sysfs /sys 2>/dev/null
mount -t tmpfs tmpfs /tmp 2>/dev/null
mount -t devpts devpts /dev/pts 2>/dev/null

if [ -c /dev/console ]; then
    exec 0</dev/console 1>/dev/console 2>&1
elif [ -c /dev/ttyS0 ]; then
    exec 0</dev/ttyS0 1>/dev/ttyS0 2>/dev/ttyS0 2>&1
fi

echo "=============================================================="
echo "NET-TRIPLE-TEST-START $(uname -a)"
echo "=============================================================="

echo "=== /proc/cmdline ==="
cat /proc/cmdline 2>/dev/null

echo "=== /sys/class/net ==="
ls -la /sys/class/net/ 2>/dev/null || echo "NO_SYS_CLASS_NET"
for ifc in /sys/class/net/*; do
    [ -e "$ifc" ] || continue
    name=$(basename "$ifc")
    addr=$(cat "$ifc/address" 2>/dev/null)
    oper=$(cat "$ifc/operstate" 2>/dev/null)
    echo "IFACE name=$name addr=$addr operstate=$oper"
done

echo "=== BRINGUP_NETWORK ==="
# bring up all non-lo interfaces
for ifc in /sys/class/net/*; do
    [ -e "$ifc" ] || continue
    name=$(basename "$ifc")
    [ "$name" = "lo" ] && continue
    echo "BRINGUP $name"
    ip link set "$name" up 2>&1 || ifconfig "$name" up 2>&1 || echo "LINK_UP_FAIL $name"
    ip addr add 10.0.2.15/24 dev "$name" 2>&1 || ifconfig "$name" 10.0.2.15 netmask 255.255.255.0 2>&1 || echo "ADDR_FAIL $name"
    ip route add default via 10.0.2.2 dev "$name" 2>&1 || route add default gw 10.0.2.2 "$name" 2>&1 || echo "ROUTE_FAIL $name"
done
ip addr show 2>&1 || ifconfig -a 2>&1
ip route show 2>&1 || route -n 2>&1

echo "=== PING_10.0.2.2 ==="
ping -c 3 -W 3 10.0.2.2 2>&1
PING_RC=$?
echo "PING_EXIT=$PING_RC"
if [ "$PING_RC" -eq 0 ]; then
    echo "NET-OK"
else
    echo "NET-FAIL"
fi

echo "=== PCI_DEVICES ==="
ls -la /sys/bus/pci/devices/ 2>/dev/null || echo "NO_PCI_SYS"
for d in /sys/bus/pci/devices/*; do
    [ -e "$d" ] || continue
    vendor=$(cat "$d/vendor" 2>/dev/null)
    device=$(cat "$d/device" 2>/dev/null)
    class=$(cat "$d/class" 2>/dev/null)
    drv=""
    if [ -L "$d/driver" ]; then drv=$(basename "$(readlink "$d/driver")"); fi
    echo "PCI dev=$(basename "$d") vendor=$vendor device=$device class=$class driver=$drv"
done

echo "=== VGA_CHECK ==="
# VGA class is 0x030000 (or 0x0300xx)
vga_found=0
for d in /sys/bus/pci/devices/*; do
    [ -e "$d" ] || continue
    class=$(cat "$d/class" 2>/dev/null)
    case "$class" in
        0x0300*|0x0301*|0x0302*)
            vga_found=1
            echo "VGA_PCI dev=$(basename "$d") class=$class vendor=$(cat "$d/vendor" 2>/dev/null) device=$(cat "$d/device" 2>/dev/null)"
            ;;
    esac
done
if [ "$vga_found" -eq 0 ]; then
    echo "VGA_NOT_FOUND_BY_CLASS"
fi
if [ -e /dev/fb0 ]; then
    echo "FB0_EXISTS"
    ls -la /dev/fb0 2>/dev/null
    cat /sys/class/graphics/fb0/name 2>/dev/null && echo " FB_NAME_END" || echo "FB_NAME_UNAVAIL"
    cat /sys/class/graphics/fb0/virtual_size 2>/dev/null && echo " FB_VSIZE_END" || true
else
    echo "FB0_MISSING"
    ls -la /dev/fb* 2>/dev/null || echo "NO_FB_DEVICES"
    ls -la /sys/class/graphics/ 2>/dev/null || echo "NO_GRAPHICS_SYSFS"
fi

echo "=== USB_DEVICES ==="
ls -la /sys/bus/usb/devices/ 2>/dev/null || echo "NO_USB_SYS"
for d in /sys/bus/usb/devices/*; do
    [ -e "$d" ] || continue
    prod=$(cat "$d/product" 2>/dev/null)
    manuf=$(cat "$d/manufacturer" 2>/dev/null)
    echo "USB dev=$(basename "$d") product=${prod:-none} manufacturer=${manuf:-none}"
done
echo "=== USB_STORAGE_BLOCK ==="
ls -la /sys/block/ 2>/dev/null || echo "NO_SYS_BLOCK"
for b in /sys/block/sd* /sys/block/sr*; do
    [ -e "$b" ] || continue
    echo "BLOCK dev=$(basename "$b") removable=$(cat "$b/removable" 2>/dev/null) size=$(cat "$b/size" 2>/dev/null)"
done
# also check dmesg for usb-storage
dmesg | grep -iE 'usb-storage|xhci|usb 1-|Mass Storage' | tail -n 30 > /tmp/usb-dmesg.txt 2>/dev/null
echo "USB_DMESG_LINES=$(wc -l < /tmp/usb-dmesg.txt 2>/dev/null)"
cat /tmp/usb-dmesg.txt 2>/dev/null

echo "=== TRINITY_START ==="
echo "TRINITY_START_TS=$(date +%s 2>/dev/null || echo 0)"
# Run trinity for 300s. -C 6 children, -N 1500000 ops, dangerous, quiet, exclude reboot
timeout 300 /bin/trinity -C 6 -N 1500000 -x reboot --dangerous -q 2>&1 | tail -n 120
TRINITY_RC=$?
echo "TRINITY_EXIT=$TRINITY_RC"
echo "TRINITY_END_TS=$(date +%s 2>/dev/null || echo 0)"

echo "=== DMESG_SCAN ==="
dmesg > /tmp/dmesg.full 2>/dev/null || echo "DMESG_READ_FAIL"
DMESG_LINES=$(wc -l < /tmp/dmesg.full 2>/dev/null || echo 0)
echo "DMESG_LINES=$DMESG_LINES"
# count markers
for pat in "BUG:" "Oops:" "WARNING:" "RIP:" "Call Trace" "panic" "general protection fault" "GPE:" "UBSAN"; do
    c=$(grep -c "$pat" /tmp/dmesg.full 2>/dev/null || echo 0)
    echo "DMESG_COUNT_${pat}=${c}"
done

echo "=== DMESG_CRASH_EXCERPTS ==="
# show context around severe markers (exclude benign WARNING lines? show all, report will classify)
grep -B5 -A40 -E "BUG:|Oops:|Kernel panic|general protection fault|RIP:" /tmp/dmesg.full 2>/dev/null | head -n 200 || echo "NO_CRASH_EXCERPTS"

echo "=== DMESG_TAIL ==="
tail -n 60 /tmp/dmesg.full 2>/dev/null

echo "=== NET-TRIPLE-TEST-END ==="
sync
# poweroff
echo o > /proc/sysrq-trigger 2>/dev/null
poweroff -f 2>/dev/null
sleep 2
echo o > /proc/sysrq-trigger 2>/dev/null
exit 0
INIT
chmod 0755 "$STAGE/init"

mkdir -p "$(dirname -- "$OUT")"
( cd "$STAGE" && find . -print0 | cpio --null -o --format=newc 2>/dev/null | gzip -9 ) > "$OUT"
echo "initramfs written: $OUT ($(du -h "$OUT" | cut -f1))"
