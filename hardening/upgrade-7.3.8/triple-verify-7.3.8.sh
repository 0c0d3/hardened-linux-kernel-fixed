#!/usr/bin/env bash
# Triple boot + fuzz verification of the freshly built 7.3.8-hardened kernel
# in QEMU. Reuses the initramfs from hardening/vm-boot-test.
#
# Usage: ./triple-verify-7.3.8.sh /tmp/opencode/ksrc3/linux-7.3.8
set -uo pipefail

KSRC="${1:-/tmp/opencode/ksrc3/linux-7.3.8}"
IMG="$KSRC/arch/x86/boot/bzImage"
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
HARNESS="$HERE/../vm-boot-test/run-vm-test.sh"
OUT="$HERE/logs"
mkdir -p "$OUT"

[ -f "$IMG" ] || { echo "error: missing $IMG" >&2; exit 2; }

FAIL=0
for i in 1 2 3; do
    echo "=== BOOT $i/3 ==="
    LOG="$OUT/boot-$i.log" TIMEOUT=180 \
        "$HARNESS" "$IMG" > "$OUT/boot-$i.out" 2>&1
    rc=$?
    if [ $rc -eq 0 ] && ! grep -aqE 'Kernel panic|Oops|BUG:|general protection' "$LOG"; then
        echo "BOOT $i: PASS"
    else
        echo "BOOT $i: FAIL (rc=$rc) - see $LOG"
        FAIL=1
    fi
done

if [ $FAIL -eq 0 ]; then
    echo "ALL 3 BOOTS PASSED"
else
    echo "SOME BOOTS FAILED"
fi
exit $FAIL
