# Kernel upgrade 7.3.8-hardened

Upgrade of the hardened kernel base from 7.0.14 (end-of-life) to 7.3.8,
the latest stable release. The upgrade fixes the 26 CVEs identified between
7.0.14 and 7.3.8 in the stable changelogs, plus the wider set catalogued from
NVD for the 7.3.8 base.

## Why 7.3.8

- 7.0.14 was the last release of the 7.0.x series; the series no longer
  receives fixes.
- Stable changelogs from 7.1 to 7.3.8 contain 26 unique CVE fixes, 23 of them
  in subsystems enabled in this configuration.
- Patching individual CVEs on top of 7.0.14 is more fragile than moving to the
  release that already contains every stable fix.

## Components

| File | Purpose |
|---|---|
| `install-7.3.8.sh` | Installs the new kernel next to the running one, keeps the running kernel as the GRUB default, preserves the module signing key, does not strip module signatures |
| `triple-verify-7.3.8.sh` | Boots the new kernel three times in QEMU and fails on any kernel crash signature |
| `logs/` | Serial logs from the verification runs |
| `ROLLBACK.md` | How to return to the previous kernel |

## Source and configuration

- Source: `linux-7.3.8.tar.xz` from kernel.org.
  SHA-256 `92e118f37ec9971bb20f91144cc5907fac4af7899f60109681ce2462e0e22eec`.
- Configuration: `config/config-7.0.14-hardened` migrated with
  `make olddefconfig` (241 option changes), then the 10 safe KSPP options from
  `hardening/kspp-subset/` applied.
- Module signing: `CONFIG_MODULE_SIG=y`, `CONFIG_MODULE_SIG_ALL=y`,
  SHA-512. Enforcement (`MODULE_SIG_FORCE`) stays off in the built image;
  it can be enabled at boot with `module.sig_enforce=1` once every module,
  including NVIDIA/DKMS, is signed with the build key.

## Verification status

Filled in after the build and VM runs:

- [ ] build completed without errors
- [ ] boot 1/3 passed
- [ ] boot 2/3 passed
- [ ] boot 3/3 passed
- [ ] syscall fuzzing run without kernel crash signatures
- [ ] NVIDIA DKMS compiles against 7.3.8

## Installation

The user runs a single root session and then reboots manually. The installer
never reboots the machine.

```sh
sudo su
cd /tmp/opencode/ksrc3/linux-7.3.8
bash "/home/e/Documentos/Proyecto predeterminado/hardened-linux-kernel/hardening/upgrade-7.3.8/install-7.3.8.sh"
reboot
```

The old kernel remains the GRUB default after installation; the new kernel is
selected manually under **Advanced options for Ubuntu** for the first boot.
