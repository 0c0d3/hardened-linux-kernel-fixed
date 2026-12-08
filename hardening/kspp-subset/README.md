# KSPP subset for the hardened desktop kernel

Line-by-line triage of the **37 KSPP-profile recommendations** that
`kernel-hardening-checker` reports as `FAIL` for `config/config-7.0.14-hardened`
(kernel 7.0.14, x86_64, GCC 13.3). The goal is to keep the KSPP hardening that
does not break a Debian/Ubuntu desktop with proprietary NVIDIA (DKMS), Chrome,
Docker, disk mounting, hibernation, hotplug and 32-bit applications.

## Inputs

- `tests/kconfig-hardened-check-output.txt` - checker output (151 OK / 109 FAIL,
  37 of the FAILs are KSPP).
- `config/config-7.0.14-hardened` - the exact config that was analysed.

## Result

| Classification | Count | Meaning |
|---|---|---|
| **APPLY** | **10** | Real mitigation, no desktop functionality lost |
| **EVALUATE** | **7** | Safe to test, but costs performance or removes a capability the user must choose |
| **DO NOT APPLY** | **20** | Breaks desktop hardware/software, is debug-only instrumentation, or needs another toolchain |
| **Total** | **37** | |

### The 10 APPLY items

| CONFIG | Change | Why |
|---|---|---|
| `SLAB_MERGE_DEFAULT` | y -> n | Harder cross-cache heap attacks |
| `KFENCE_SAMPLE_INTERVAL` | 0 -> 100 | KFENCE is built but off; enable cheap sampling |
| `KSTACK_ERASE` | not present -> y | Erase kernel stack on return to userland |
| `KSTACK_ERASE_METRICS` | keep n | No debug metrics |
| `KSTACK_ERASE_RUNTIME_DISABLE` | keep n | Mitigation cannot be turned off at runtime |
| `SECURITY_SELINUX_BOOTPARAM` | y -> n | SELinux is not in the active LSM stack |
| `SECURITY_SELINUX_DEVELOP` | y -> n | Same; no runtime/permissive escape |
| `PROC_KCORE` | y -> n | Only root debuggers use it |
| `DEVMEM` | y -> n | `/dev/mem` removed entirely (strict devmem already on) |
| `X86_VSYSCALL_EMULATION` | y -> n | Only pre-2013 binaries use vsyscall |

## Expected impact

- **No loss of desktop functionality** in the APPLY set: NVIDIA/DKMS modules,
  Chrome sandboxes, Docker, 32-bit apps, hibernation and hotplug are untouched.
- **Memory**: a few MB for the KFENCE pool plus a small increase in slab caches
  from disabling slab merging.
- **Performance**: negligible for the APPLY set (KFENCE sampling and stack
  erasure are low-overhead by design).
- **Functionality edge cases**: `DEVMEM=n` breaks low-level root tools such as
  `flashrom` (BIOS flashing); `X86_VSYSCALL_EMULATION=n` breaks very old
  binaries; the SELinux options only matter if SELinux is enabled later.

## What the EVALUATE items are

- `IOMMU_DEFAULT_DMA_STRICT` / `IOMMU_DEFAULT_DMA_LAZY`: better DMA isolation vs.
  GPU/NVMe/USB throughput. Can be tested without rebuilding via `iommu.strict=1`.
- `KEXEC`: removes kexec/kdump (fast reboot, crash dumps) but reduces surface.
- `X86_MSR`: breaks turbostat/msr-tools/undervolting when the module is disabled.
- `PROC_MEM_NO_FORCE`: hardens `/proc/pid/mem` but breaks gdb/rr and similar
  tools that patch read-only memory.
- `EFI_DISABLE_PCI_DMA`: reduces firmware DMA window; test boot on the real
  hardware first.
- `GCC_PLUGIN_LATENT_ENTROPY`: needs GCC plugin support for a modest benefit.

## Why the other 20 are not applied (highlights)

- `MODULES=n` would break NVIDIA, DKMS and most drivers of the distro config.
- `COMPAT`, `IA32_EMULATION`, `MODIFY_LDT_SYSCALL` break 32-bit apps,
  Steam/Proton, Wine and DOSBox.
- `HIBERNATION`, `BINFMT_MISC`, `INET_DIAG` remove user-facing features or
  tooling (`ss`, qemu-user containers).
- `STATIC_USERMODEHELPER`, `MODULE_SIG_FORCE`, forced lockdown break firmware
  loading, unsigned DKMS modules, hibernation and GPU tooling.
- `DEBUG_VIRTUAL`, `DEBUG_SG`, `DEBUG_NOTIFIERS`, `UBSAN_TRAP`,
  `PAGE_TABLE_CHECK*` are debug instrumentation, not production hardening.
- `CFI_CLANG*`, `RANDSTRUCT_FULL`, `GCC_PLUGIN_LATENT_ENTROPY` need a different
  toolchain/plugin setup (this build is GCC without plugins).

## How to use

```bash
# From the kernel source tree (never against the running config directly):
hardening/kspp-subset/apply-kspp-subset.sh /path/to/linux-7.0.14
make olddefconfig
diff -u .config.orig .config
make -j"$(nproc)"
```

`apply-kspp-subset.sh` only writes to `.config` inside the kernel tree; it was
not executed during this analysis. `KSTACK_ERASE` does not currently appear in
the config even though `HAVE_ARCH_KSTACK_ERASE=y`, so verify it survives
`olddefconfig` after enabling it.

## Files

- `kspp-classification.md` - the full 37-row table with values and rationale (Spanish).
- `apply-kspp-subset.sh` - `scripts/config` commands for the 10 APPLY items only.
- `README.md` - this summary.

## Confidence

High for the NO APPLY items that break core desktop features (`MODULES`,
`COMPAT`, `IA32_EMULATION`, `HIBERNATION`, `STATIC_USERMODEHELPER`,
`MODULE_SIG_FORCE`) and for the debug-only items. Medium for the EVALUATE items
whose cost depends on hardware and workload (IOMMU strict, EFI PCI DMA,
`PROC_MEM_NO_FORCE`), and for `KSTACK_ERASE`, whose symbol is not currently
present in the config.
