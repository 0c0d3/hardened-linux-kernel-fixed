#!/usr/bin/env bash
# Install the 7.3.8-hardened kernel NEXT TO the running kernel.
# Keeps the running kernel as the GRUB default until the user confirms the new
# one works. Must run as root from the kernel source tree.
#
# Key differences from scripts/05-install.sh:
#   - does NOT strip modules (stripping removes the module signature)
#   - backs up the auto-generated module signing key
#   - warns (does not abort) if the NVIDIA DKMS build fails for the new kernel
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "run as root" >&2; exit 1; }

KSRC="$(pwd)"
KREL="$(make -s kernelrelease)"
OLD_RUNNING="$(uname -r)"

if [ "$KREL" != "7.3.8-hardened" ]; then
    echo "error: kernelrelease is '$KREL', expected '7.3.8-hardened'" >&2
    exit 1
fi
if [ ! -f arch/x86/boot/bzImage ]; then
    echo "error: arch/x86/boot/bzImage not found; build first" >&2
    exit 1
fi

BK="/var/backups/kernel-backup-$(date +%Y%m%d_%H%M%S)"
mkdir -p "$BK"
cp -a /boot/grub/grub.cfg "$BK/" 2>/dev/null || true
cp -a /etc/default/grub "$BK/" 2>/dev/null || true
cp -a "/lib/modules/$OLD_RUNNING" "$BK/modules-$OLD_RUNNING" 2>/dev/null || true
echo "backup: $BK"
echo "installing $KREL (current running: $OLD_RUNNING)"

# Preserve the module signing key outside /tmp and outside the source tree.
if [ -f certs/signing_key.pem ]; then
    install -m 600 certs/signing_key.pem "$BK/signing_key.pem"
    install -m 600 certs/signing_key.pem \
        "$(dirname "$KSRC")/module-signing-key-$KREL.pem" 2>/dev/null || true
    echo "module signing key backed up to $BK/signing_key.pem"
else
    echo "WARNING: certs/signing_key.pem missing; modules may be unsigned"
fi

# 1. Install and sign modules (CONFIG_MODULE_SIG_ALL=y signs in-tree modules).
#    Do NOT strip: strip drops the appended PKCS#7 signature.
make modules_install
depmod -a "$KREL"

# 2. Install bzImage/System.map/config and run the distro hooks.
make install || echo "WARNING: make install returned non-zero (usually DKMS hook); continuing"

# 3. Point the build symlink at the real source tree (DKMS needs it).
ln -sfn "$KSRC" "/lib/modules/$KREL/build"

# 4. NVIDIA via DKMS. Failure is non-fatal: the machine still boots with
#    nouveau; the user is told to fix it before switching permanently.
DKMS_OK=0
if command -v dkms >/dev/null && dkms status 2>/dev/null | grep -q '^nvidia/'; then
    NVID="$(dkms status | sed -n 's|^\(nvidia/[^,]*\),.*|\1|p' | head -1)"
    if dkms install "$NVID" -k "$KREL"; then
        DKMS_OK=1
        echo "NVIDIA DKMS: OK for $KREL"
    else
        echo "WARNING: NVIDIA DKMS failed for $KREL; the new kernel will boot without the NVIDIA driver."
        echo "         Use the old kernel until this is fixed."
    fi
fi

# 5. initramfs + grub.
update-initramfs -u -k "$KREL"
update-grub

# 6. Keep the known-good kernel as the GRUB default boot entry.
sed -i 's/^GRUB_DEFAULT=.*/GRUB_DEFAULT=saved/' /etc/default/grub
sed -i 's/^GRUB_TIMEOUT_STYLE=.*/GRUB_TIMEOUT_STYLE=menu/' /etc/default/grub
sed -i 's/^GRUB_TIMEOUT=.*/GRUB_TIMEOUT=10/' /etc/default/grub
update-grub
OLD_TITLE="$(grep -oE "menuentry 'Ubuntu, with Linux ${OLD_RUNNING}[^']*'" /boot/grub/grub.cfg | head -1 | sed -E "s/menuentry '(.*)'/\1/")"
if [ -n "$OLD_TITLE" ]; then
    grub-set-default "Advanced options for Ubuntu>${OLD_TITLE}" || true
fi
grub-editenv list

echo
echo "done. Installed: $KREL"
if [ "$DKMS_OK" -eq 1 ]; then
    echo "NVIDIA: ready for $KREL"
else
    echo "NVIDIA: NOT ready for $KREL (old kernel remains the default)"
fi
echo "The running kernel ($OLD_RUNNING) is still the GRUB default."
echo "Reboot and choose '$KREL' under 'Advanced options for Ubuntu' to test it."
