#!/usr/bin/env bash
# Read-only post-reboot health check for the 7.3.8-hardened kernel.
# Run after rebooting into the new kernel. Does not change anything.
set -uo pipefail
OUT="${1:-/tmp/post-reboot-$(date +%Y%m%d-%H%M%S).txt}"
exec > >(tee "$OUT") 2>&1

echo "== post-reboot check $(date -Is) =="
echo
echo "### kernel"
uname -a
echo "expected: 7.3.8-hardened"
echo
echo "### boot errors (current boot)"
journalctl -b -p err --no-pager | tail -40 || true
echo
echo "### kernel crash signatures since boot"
dmesg --level=emerg,alert,crit,err 2>/dev/null | tail -40 || true
echo
echo "### taint"
cat /proc/sys/kernel/tainted
echo "0 = clean; bits 12/13 = unsigned/forced module issues"
echo
echo "### modules"
echo "loaded: $(lsmod | tail -n +2 | wc -l)"
echo "unsigned loaded:"
for m in $(lsmod | tail -n +2 | awk '{print $1}'); do
    s="$(modinfo -F signer "$m" 2>/dev/null)"
    [ -z "$s" ] && echo "  $m"
done | head -40
echo
echo "### nvidia"
lsmod | grep -E '^nvidia' || echo "nvidia module NOT loaded"
command -v nvidia-smi >/dev/null && nvidia-smi --query-gpu=name,driver_version --format=csv,noheader || true
echo
echo "### graphics session"
loginctl list-sessions --no-legend 2>/dev/null | head -5
echo "XDG_SESSION_TYPE=${XDG_SESSION_TYPE:-unknown}"
echo
echo "### security posture"
echo -n "lockdown: "; cat /sys/kernel/security/lockdown 2>/dev/null || echo "n/a"
echo -n "randomize_va_space: "; cat /proc/sys/kernel/randomize_va_space 2>/dev/null
echo -n "modules_disabled: "; cat /proc/sys/kernel/modules_disabled 2>/dev/null
echo
echo "### CPU mitigations"
for f in /sys/devices/system/cpu/vulnerabilities/*; do
    [ -e "$f" ] || continue
    echo "$(basename "$f"): $(cat "$f")"
done
echo
echo "### pools and services"
for u in ckpool bch-ui btc-ui dgb-ui digibyted-dgb bitcoind-btc; do
    printf '%-18s %s\n' "$u" "$(systemctl is-active "$u" 2>/dev/null)"
done 2>/dev/null
echo
echo "### load"
uptime
free -h | head -2
echo
echo "### disks (IO wait)"
iostat -x 1 3 2>/dev/null | tail -25 || true
echo
echo "### network"
ip -br addr | head -10
echo
echo "report saved to $OUT"
