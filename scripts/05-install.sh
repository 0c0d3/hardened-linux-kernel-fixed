#!/usr/bin/env bash
# Install the hardened kernel NEXT TO the stock kernel and keep the stock
# kernel as the GRUB default until the user confirms the new one works.
# Must run as root from the kernel source tree.
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "run as root" >&2; exit 1; }

VER="${VER:-7.0.14}"
KSRC="$(pwd)"
KREL="$(make -s kernelrelease)"
OLD_RUNNING="$(uname -r)"
echo "installing $KREL (current running: $OLD_RUNNING)"

BK="/var/backups/kernel-backup-$(date +%Y%m%d_%H%M%S)"
mkdir -p "$BK"
cp -a /boot/grub/grub.cfg "$BK/" 2>/dev/null || true
cp -a /etc/default/grub "$BK/" 2>/dev/null || true
echo "backup: $BK"

make modules_install
find "/lib/modules/$KREL" -name '*.ko' -print0 | xargs -0 -r strip --strip-debug
depmod -a "$KREL"

# `make install` runs the distro hooks; the DKMS hook may fail before the
# module is built, so do not abort on it.
make install || echo "WARNING: make install returned non-zero (usually DKMS hook); continuing"

ln -sfn "$KSRC" "/lib/modules/$KREL/build"
if command -v dkms >/dev/null && dkms status 2>/dev/null | grep -q '^nvidia/'; then
  NVID="$(dkms status | sed -n 's|^\(nvidia/[^,]*\),.*|\1|p' | head -1)"
  dkms install "$NVID" -k "$KREL" || echo "WARNING: DKMS failed for $KREL"
fi
update-initramfs -u -k "$KREL"
update-grub

# Keep the known-good kernel as the default boot entry.
sed -i 's/^GRUB_DEFAULT=.*/GRUB_DEFAULT=saved/' /etc/default/grub
sed -i 's/^GRUB_TIMEOUT_STYLE=.*/GRUB_TIMEOUT_STYLE=menu/' /etc/default/grub
sed -i 's/^GRUB_TIMEOUT=.*/GRUB_TIMEOUT=10/' /etc/default/grub
update-grub
OLD_TITLE="$(grep -oE "menuentry 'Ubuntu, with Linux ${OLD_RUNNING}[^']*'" /boot/grub/grub.cfg | head -1 | sed -E "s/menuentry '(.*)'/\1/")"
if [ -n "$OLD_TITLE" ]; then
  grub-set-default "Advanced options for Ubuntu>${OLD_TITLE}" || true
fi
grub-editenv list

echo "done. Reboot and choose '$KREL' in the GRUB menu to test it."
