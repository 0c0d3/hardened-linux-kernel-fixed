# Rollback: return to the previous kernel

The installer keeps the running kernel installed and as the GRUB default, so
the normal rollback is simply selecting it at boot.

## At the GRUB menu

1. Reboot.
2. Choose **Advanced options for Ubuntu**.
3. Select the previous kernel (`7.0.14-opencode-hardened`).
4. The system boots exactly as before the upgrade.

## Make the old kernel the permanent default

As root:

```sh
grep -oE "menuentry 'Ubuntu, with Linux <old-release>[^']*'" /boot/grub/grub.cfg | head -1
grub-set-default "Advanced options for Ubuntu><title printed above>"
update-grub
```

## Full removal of the new kernel

As root:

```sh
KREL=7.3.8-hardened
rm -rf "/lib/modules/$KREL"
rm -f "/boot/vmlinuz-$KREL" "/boot/initrd.img-$KREL" \
      "/boot/System.map-$KREL" "/boot/config-$KREL"
update-grub
```

The installer also writes a timestamped backup under
`/var/backups/kernel-backup-<timestamp>/` containing `grub.cfg`,
`/etc/default/grub`, the previous `/lib/modules` tree and the module signing
key.

## If the new kernel cannot boot

The GRUB default is still the old kernel, so a plain reboot returns to a
working system. If GRUB itself is misconfigured, boot the old kernel from
**Advanced options**, then restore `grub.cfg` and `/etc/default/grub` from the
backup directory and run `update-grub`.

## Module signing

The new kernel signs its modules with the key generated during the build. The
installer copies that key to the backup directory as `signing_key.pem`. Without
it, NVIDIA/DKMS modules for `7.3.8-hardened` cannot be re-signed later.

Enforcement is off by default. If `module.sig_enforce=1` was added to the
kernel command line, remove it to return to permissive module loading.
