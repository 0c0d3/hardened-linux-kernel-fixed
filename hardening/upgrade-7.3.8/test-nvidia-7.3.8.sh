#!/usr/bin/env bash
# Test whether the installed NVIDIA DKMS source compiles against 7.3.8-hardened.
# Does not install anything and does not use sudo.
set -uo pipefail
KSRC="${1:-/tmp/opencode/ksrc3/linux-7.3.8}"
NVID_SRC="${2:-/usr/src/nvidia-580.196.07}"
WORK="${3:-/tmp/opencode/nvidia-7.3.8-build}"
LOG="$WORK/build.log"
mkdir -p "$WORK"
rm -rf "$WORK/src"
cp -a "$NVID_SRC" "$WORK/src"
cd "$WORK/src" || exit 2

echo "kernel: $KSRC"
echo "nvidia: $NVID_SRC"
echo "log:    $LOG"
make -C "$KSRC" M="$WORK/src" modules > "$LOG" 2>&1
rc=$?
echo "make rc=$rc"
if [ $rc -eq 0 ]; then
    echo "NVIDIA-DKMS-7.3.8: PASS"
    find "$WORK/src" -name '*.ko' -printf '%f\n' | sort
else
    echo "NVIDIA-DKMS-7.3.8: FAIL"
    grep -iE 'error|fatal|incompatible|implicit' "$LOG" | tail -30
fi
exit $rc
