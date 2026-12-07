#!/usr/bin/env bash
# Boot the freshly built kernel in QEMU and fuzz syscalls with trinity.
# Requirements: qemu-system-x86, busybox-static, trinity, cpio, gzip.
set -euo pipefail
VER="${VER:-7.0.14}"
K="$(pwd)/linux-${VER}"
WORK="${WORK:-$(pwd)/ktest}"
FUZZ_SECONDS="${FUZZ_SECONDS:-300}"
mkdir -p "$WORK"
R="$WORK/initramfs"

rm -rf "$R"
mkdir -p "$R"/{bin,lib/x86_64-linux-gnu,lib64,proc,sys,dev,tmp,etc}
cp /usr/bin/busybox "$R/bin/"
for a in sh mount umount mkdir cat dmesg poweroff grep tail head sleep timeout basename ls chmod echo; do
  ln -sf busybox "$R/bin/$a"
done
cp /usr/bin/trinity "$R/bin/"
cp /lib/x86_64-linux-gnu/libc.so.6 "$R/lib/x86_64-linux-gnu/"
cp /lib64/ld-linux-x86-64.so.2 "$R/lib64/"

cat > "$R/init" <<EOF
#!/bin/sh
mount -t proc proc /proc
mount -t sysfs sys /sys
mount -t devtmpfs dev /dev 2>/dev/null
mkdir -p /sys/kernel/security /tmp
mount -t securityfs securityfs /sys/kernel/security 2>/dev/null
echo "=== KTEST START ==="
uname -a
cat /proc/cmdline
echo "=== LOCKDOWN ==="
cat /sys/kernel/security/lockdown 2>/dev/null || echo "lockdown: not available"
echo "=== CPU MITIGATIONS ==="
for f in /sys/devices/system/cpu/vulnerabilities/*; do
  [ -e "\$f" ] || continue
  echo "\$(basename "\$f"): \$(cat "\$f")"
done
echo "=== ASLR (randomize_va_space) ==="
cat /proc/sys/kernel/randomize_va_space
echo "=== TRINITY START \$(date -u +%H:%M:%S) ==="
timeout $FUZZ_SECONDS /bin/trinity -C 4 -N 1000000 -x reboot --dangerous -q
echo "=== TRINITY EXIT \$? ==="
dmesg > /tmp/dmesg.txt
echo "=== INTERESTING ==="
grep -E 'BUG|Oops|WARNING|panic|general protection|KASAN' /tmp/dmesg.txt | tail -40
echo "=== DMESG TAIL ==="
tail -25 /tmp/dmesg.txt
echo "=== KTEST END ==="
poweroff -f
EOF
chmod +x "$R/init"
(cd "$R" && find . -print0 | cpio --null -ov --format=newc 2>/dev/null | gzip -9 > "$WORK/initramfs.gz")

ACCEL=()
[ -r /dev/kvm ] && [ -w /dev/kvm ] && ACCEL=(-enable-kvm)
echo "accel: ${ACCEL[*]:-tcg}"
timeout $((FUZZ_SECONDS + 300)) qemu-system-x86_64 \
  -kernel "$K/arch/x86/boot/bzImage" -initrd "$WORK/initramfs.gz" \
  -append "console=ttyS0 panic=-1 oops=panic" -nographic -m 4096 -smp 4 \
  -no-reboot "${ACCEL[@]}" -serial "file:$WORK/qemu-attack.log"

echo "serial log: $WORK/qemu-attack.log"
grep -aE 'BUG:|Oops|kernel panic|general protection' "$WORK/qemu-attack.log" && exit 1 || echo "no kernel crashes detected"
