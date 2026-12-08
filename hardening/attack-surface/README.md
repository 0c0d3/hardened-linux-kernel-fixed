# Attack Surface Inventory - Linux 7.0.14-hardened

Static inventory of the attack surface exposed by the compiled kernel
configuration in `config/config-7.0.14-hardened`, cross-checked against
`tests/kconfig-hardened-check-output.txt`.

This directory is documentation only: it does not change the kernel
configuration and it is not part of the build.

## Files

| File | Language | Purpose |
|---|---|---|
| `attack-surface.md` | Spanish | Full inventory with tables and a prioritized "disable if unused" list |
| `disable-unused.sh` | sh | Commented-out `scripts/config --disable` candidates; running it does nothing until you uncomment lines |
| `README.md` | English | This overview |

## Key figures

| Metric | Value |
|---|---|
| `CONFIG` symbols with a value | 10,253 |
| Enabled options (`=y` or `=m`) | 10,021 |
| Modules (`=m`) | **6,698** |
| Built into the kernel (`=y`) | **3,323** |
| Options `is not set` | 850 |
| `*_FS` entries | 58 (48 real filesystems + 10 pseudo/debug) |
| `kernel-hardening-checker` checks | 260: **151 OK / 109 FAIL** |
| FAILs in `cut_attack_surface` | **79** |

## Top findings

1. **This is a full desktop distro config, not a minimal one.** It has ~6,700
   modules: 758 SND symbols, 387 USB, 308 SENSORS, 266 NET, 236 VIDEO, 193
   CRYPTO, 185 DVB, 143 HID, 138 COMEDI, 126 REGULATOR, 121 FB, 120 MFD, 113
   DRM. Attack surface scales with the number of reachable drivers.
2. **Test and debug drivers are built in a production config:**
   `CONFIG_VIDEO_VIVID=m`, `CONFIG_EFI_TEST=m`, `CONFIG_BLK_DEV_UBLK=m`,
   `CONFIG_SMB_SERVER=m`, `CONFIG_TEST_BPF=m`, `CONFIG_TEST_POWER=m`,
   `CONFIG_NOTIFIER_ERROR_INJECTION=m`, `CONFIG_HWPOISON_INJECT=m`, plus
   `CONFIG_KFENCE=y` and `CONFIG_UBSAN=y`.
3. **Every major hypervisor guest stack is enabled:** Xen (`CONFIG_XEN=y`,
   `CONFIG_XEN_DOM0=y`), Hyper-V, VMware, VirtualBox, ACRN, virtio, plus KVM
   as host. Only the one you actually use is justified.
4. **High-CVE-history features are on:** `CONFIG_KEXEC=y`,
   `CONFIG_IO_URING=y`, `CONFIG_USER_NS=y`, `CONFIG_BPF_SYSCALL=y`,
   `CONFIG_FUSE_FS=y`; the network side adds NFS, CIFS/SMB server, TIPC,
   SCTP, CAN, Bluetooth and Wi-Fi.
5. **Debug and legacy interfaces are compiled in:** `CONFIG_KGDB=y`,
   `CONFIG_KPROBES=y`, `CONFIG_FTRACE=y`, `CONFIG_KALLSYMS_ALL=y`,
   `CONFIG_PROC_KCORE=y`, `CONFIG_DEVMEM=y`, `CONFIG_DEVPORT=y`,
   `CONFIG_MAGIC_SYSRQ=y`, `CONFIG_IA32_EMULATION=y`,
   `CONFIG_MODIFY_LDT_SYSCALL=y`.
6. **Module signature checking is on but not enforced.**
   `CONFIG_MODULE_SIG=y` with `CONFIG_MODULE_SIG_FORCE` not set, so unsigned
   modules can still be loaded.

## How to use `disable-unused.sh`

Run from the root of a kernel source tree:

```sh
# 1. Review attack-surface.md section 8.
# 2. Uncomment only the lines you are sure about.
sh disable-unused.sh
make olddefconfig
diff -u .config.original .config    # confirm what actually changed
```

Every line in the script is commented out on purpose, so executing it as-is
is a no-op. Priorities: **P0** test/debug (no functional cost), **P1** legacy
protocols, **P2** hardware/network stacks you do not own, **P3**
hypervisors you do not use, **P4** high-CVE features with real functional
cost (Flatpak, browser sandboxes, 32-bit apps, hibernation, kdump...).

## What NOT to disable blindly

- `CONFIG_USER_NS`: breaks Flatpak, bubblewrap, browser sandboxes and
  rootless containers.
- `CONFIG_BPF_SYSCALL`: systemd and many modern tools depend on BPF;
  unprivileged BPF is already disabled by `CONFIG_BPF_UNPRIV_DEFAULT_OFF=y`.
- `CONFIG_FUSE_FS`: used by AppImage, gvfs, ntfs-3g and Flatpak.
- `CONFIG_VIRTIO_*`: required when the kernel runs as a QEMU/KVM guest.
- Core networking (`INET`, `IPV6`, `UNIX`, `PACKET`), `ext4`/`VFAT`, and DRM.

## Methodology and confidence

- Counts and CONFIG values come mechanically from the shipped config file;
  they are exact.
- The CVE-history column is a qualitative classification of well-known
  vulnerable areas, not a per-option CVE lookup. Re-verify against NVD
  before acting.
- No dynamic testing was done for this inventory, and `disable-unused.sh`
  was not executed.
- Confidence: high for figures, medium-high for feature classification,
  medium for the recommendations, which depend on the actual hardware and
  desktop usage of each machine.
