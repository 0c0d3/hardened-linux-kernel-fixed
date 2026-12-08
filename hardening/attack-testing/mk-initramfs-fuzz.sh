#!/usr/bin/env bash
# mk-initramfs-fuzz.sh - build a minimal initramfs that stress-tests a kernel in QEMU.
#
# The image contains a static busybox, the trinity syscall fuzzer, and the minimal
# dynamic loader/libs required by trinity. The /init script:
#   - mounts /proc, /sys and /dev (devtmpfs)
#   - prints "=== KTEST START ===", uname -a and /proc/cmdline
#   - runs trinity with a bounded timeout and fixed parameters
#   - scans dmesg for BUG/Oops/WARNING/panic/general protection markers
#   - prints "=== KTEST END ===" and powers the machine off
#
# Usage:
#   ./mk-initramfs-fuzz.sh [OUTPUT.cpio.gz]
#
# Environment:
#   BUSYBOX   static busybox binary   (default: /usr/bin/busybox)
#   TRINITY   trinity binary          (default: /usr/bin/trinity)
#   STAGE     staging directory       (default: <script dir>/work/initramfs)
#
# Default output: <script dir>/work/initramfs-fuzz.cpio.gz
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
BUSYBOX="${BUSYBOX:-/usr/bin/busybox}"
TRINITY="${TRINITY:-/usr/bin/trinity}"
STAGE="${STAGE:-$SCRIPT_DIR/work/initramfs}"
OUT="${1:-$SCRIPT_DIR/work/initramfs-fuzz.cpio.gz}"

die() { echo "mk-initramfs-fuzz: $*" >&2; exit 1; }

command -v cpio >/dev/null 2>&1 || die "cpio not found"
command -v gzip >/dev/null 2>&1 || die "gzip not found"
command -v ldd >/dev/null 2>&1 || die "ldd not found"
[ -x "$BUSYBOX" ] || die "busybox not found or not executable: $BUSYBOX"
[ -x "$TRINITY" ] || die "trinity not found or not executable: $TRINITY"

# busybox must be static so the image boots without extra libs.
if ldd "$BUSYBOX" 2>&1 | grep -qE '=>|linux-vdso'; then
    die "$BUSYBOX is dynamically linked; install a static busybox (busybox-static)"
fi

APPLETS=(sh mount umount mkdir cat echo printf uname dmesg grep head tail
         sleep poweroff reboot ls date cut basename sync wc timeout cp)
available="$("$BUSYBOX" --list)"
for a in "${APPLETS[@]}"; do
    grep -qx -- "$a" <<<"$available" || die "busybox is missing applet: $a"
done

# Fresh staging tree.
rm -rf "$STAGE"
mkdir -p "$STAGE"/{bin,dev,proc,sys,tmp,etc,lib,lib64}
cp "$BUSYBOX" "$STAGE/bin/busybox"
for a in "${APPLETS[@]}"; do
    ln -s busybox "$STAGE/bin/$a"
done

# Copy trinity and its runtime dependencies.
cp "$TRINITY" "$STAGE/bin/trinity"
chmod 0755 "$STAGE/bin/trinity"

# Resolve and copy shared libraries needed by trinity.
# ldd output lines look like:
#   linux-vdso.so.1 (0x...)
#   libc.so.6 => /lib/x86_64-linux-gnu/libc.so.6 (0x...)
#   /lib64/ld-linux-x86-64.so.2 (0x...)
copy_lib() {
    local src="$1" dst
    [ -f "$src" ] || return 0
    dst="$STAGE$src"
    mkdir -p "$(dirname -- "$dst")"
    if [ ! -e "$dst" ]; then
        cp -L "$src" "$dst"
        echo "  lib: $src"
    fi
}

echo "copying trinity dependencies:"
while IFS= read -r line; do
    # match "=> /path"
    if [[ "$line" =~ =\>[[:space:]]*(/[^[:space:]]+) ]]; then
        copy_lib "${BASH_REMATCH[1]}"
    # match absolute path at start (dynamic loader)
    elif [[ "$line" =~ ^[[:space:]]*(/[^[:space:]]+) ]]; then
        copy_lib "${BASH_REMATCH[1]}"
    fi
done < <(ldd "$TRINITY" 2>&1)

# Sanity check: ensure the dynamic loader exists in the stage if trinity is dynamic.
if ldd "$TRINITY" 2>&1 | grep -q '/ld-linux'; then
    loader="$(ldd "$TRINITY" 2>&1 | awk '/ld-linux/ {print $1; exit}')"
    [ -f "$STAGE$loader" ] || die "dynamic loader missing in initramfs: $loader"
fi

TRINITY_ARGS="${TRINITY_ARGS:--C 4 -N 1000000 -x reboot --dangerous -q}"
TRINITY_TIMEOUT="${TRINITY_TIMEOUT:-300}"

# /init is PID 1 inside the VM.
cat > "$STAGE/init" <<INIT_EOF
#!/bin/sh
# PID 1 inside the fuzz-test initramfs.
export PATH=/bin
export LD_LIBRARY_PATH=/lib/x86_64-linux-gnu:/lib64:/lib
TRINITY_ARGS='${TRINITY_ARGS}'
TRINITY_TIMEOUT='${TRINITY_TIMEOUT}'

# Mount pseudo-filesystems. devtmpfs first: it provides /dev/console.
mount -t devtmpfs devtmpfs /dev 2>/dev/null || mount -t tmpfs tmpfs /dev 2>/dev/null
mount -t proc proc /proc 2>/dev/null
mount -t sysfs sysfs /sys 2>/dev/null
mkdir -p /dev/shm /tmp 2>/dev/null
mount -t tmpfs tmpfs /tmp 2>/dev/null || true

# Reconnect stdio now that devtmpfs exists.
if [ -c /dev/console ]; then
    exec 0</dev/console 1>/dev/console 2>&1
elif [ -c /dev/ttyS0 ]; then
    exec 0</dev/ttyS0 1>/dev/ttyS0 2>/dev/ttyS0 2>&1
fi

echo "=== KTEST START ==="
echo "--- uname ---"
uname -a
echo "--- cmdline ---"
cat /proc/cmdline 2>/dev/null

echo "--- trinity version/check ---"
if [ -x /bin/trinity ]; then
    /bin/trinity -V 2>&1 | head -n 2 || echo "trinity -V not supported"
else
    echo "TRINITY-MISSING"
fi

echo "--- trinity run ---"
# Bounded syscall-fuzzing stimulus run. -N bounds total syscalls; timeout bounds wall time.
# --dangerous allows wider syscall coverage; -q reduces noise; -x avoids reboot syscall.
TRINITY_RC=127
if [ -x /bin/trinity ]; then
    timeout 300 /bin/trinity -C 4 -N 1000000 -x reboot --dangerous -q 2>&1
    TRINITY_RC=$?
    echo "TRINITY-EXIT:$TRINITY_RC"
else
    echo "TRINITY-EXIT:missing"
fi

echo "--- dmesg scan ---"
if dmesg >/tmp/dmesg.txt 2>/dev/null; then
    # Count notable markers (case-insensitive for robustness).
    # Use `|| true` and default to 0; grep -c exits 1 when count is 0.
    BUGS=$(grep -ci "BUG:" /tmp/dmesg.txt 2>/dev/null) || BUGS=0
    OOPS=$(grep -ci "Oops" /tmp/dmesg.txt 2>/dev/null) || OOPS=0
    WARNINGS=$(grep -ci "WARNING:" /tmp/dmesg.txt 2>/dev/null) || WARNINGS=0
    PANICS=$(grep -ci "Kernel panic" /tmp/dmesg.txt 2>/dev/null) || PANICS=0
    GPF=$(grep -ci "general protection" /tmp/dmesg.txt 2>/dev/null) || GPF=0
    echo "KTEST-MARKERS BUG=$BUGS OOPS=$OOPS WARNING=$WARNINGS PANIC=$PANICS GPF=$GPF"
    echo "--- marker lines ---"
    grep -iE "BUG:|Oops|WARNING:|Kernel panic|general protection|RIP:|Call Trace" /tmp/dmesg.txt | tail -n 80 || echo "(no marker lines)"
    echo "--- dmesg tail ---"
    tail -n 40 /tmp/dmesg.txt
else
    echo "KTEST-MARKERS BUG=NA OOPS=NA WARNING=NA PANIC=NA GPF=NA"
    echo "dmesg not available"
fi

echo "=== KTEST END ==="
sync
poweroff -f

# If poweroff returned, exit: with panic=-1 + -no-reboot QEMU stops anyway.
echo "KTEST: poweroff failed, exiting" >&2
exit 1
INIT_EOF
chmod 0755 "$STAGE/init"

mkdir -p "$(dirname -- "$OUT")"
( cd "$STAGE" && find . -print0 | cpio --null -o --format=newc 2>/dev/null | gzip -9 ) > "$OUT"
echo "initramfs written: $OUT ($(du -h "$OUT" | cut -f1))"
