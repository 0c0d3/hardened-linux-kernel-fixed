# Alternative controls for the 20 KSPP "DO NOT APPLY" items

Follow-up to `hardening/kspp-subset/kspp-classification.md`: for each of the
20 KSPP recommendations classified as **DO NOT APPLY** (they would remove
desktop functionality), this directory looks for an **alternative control**
that pursues the same security goal without removing the feature.

Inputs: `kspp-classification.md`, `config/config-7.0.14-hardened`,
`hardening/module-verify/module-baseline.md` (there is no `module-signing/`
directory), and the 7.0.14 source tree to confirm the exact symbols and boot
parameters.

## Result

| Status | Count | Meaning |
|---|---|---|
| **YES** | **8** | A concrete alternative exists that keeps the functionality |
| **WITH COST** | **10** | Possible, but needs a second debug kernel, a custom dispatcher, on-demand lockdown, or a toolchain switch/full rebuild |
| **NO** | **2** | Dependent sub-option or technical contradiction |
| **Total** | **20** | |

The 8 with a direct alternative: `MODULE_SIG_FORCE`, `UBSAN_TRAP`,
`BINFMT_MISC`, `INET_DIAG`, `HIBERNATION`, `COMPAT`, `IA32_EMULATION`,
`MODIFY_LDT_SYSCALL`.

## Highlights

- **`MODULES`**: `MODULES=n` is the one hard contradiction with this desktop
  (NVIDIA/DKMS, Wi-Fi, USB, Docker). Alternative: keep modules but sign every
  module (including DKMS/NVIDIA) and use `module.sig_enforce=1` (reversible) or
  `MODULE_SIG_FORCE=y`; optionally `kernel.modules_disabled=1` late in boot if
  hotplug and module reload can be given up.
- **`MODULE_SIG_FORCE`**: sign everything with a persistent key or MOK. The
  module baseline shows 131/131 loaded modules unsigned today, so signing must
  be fixed first.
- **`MODULE_SIG_FORCE` / `MODULES`**: `hardening/module-verify/module-baseline.md`
  already documents the trade-offs of `modules_disabled`.
- **32-bit (`COMPAT`, `IA32_EMULATION`)**: the kernel has
  `IA32_EMULATION_DEFAULT_DISABLED` and the `ia32_emulation=` boot parameter;
  compile the support, keep it off by default, enable it when Steam/Proton/Wine
  is needed. Per-service `SystemCallArchitectures=native` narrows it further.
- **`MODIFY_LDT_SYSCALL`**: keep the syscall and deny it with seccomp by
  default, allowing it only for Wine/DOSBox.
- **`HIBERNATION`**: keep it with encrypted swap for the hibernation image, or
  use `nohibernate` at boot when not needed. Lockdown and hibernation remain
  mutually exclusive.
- **`LOCK_DOWN_KERNEL_FORCE_CONFIDENTIALITY`**: lockdown on demand via
  `lockdown=integrity|confidentiality` plus a set of sysctls; it is only truly
  enforced with Secure Boot and a signed kernel.
- **`STATIC_USERMODEHELPER`**: disable the firmware sysfs fallback and uevent
  helper without losing normal firmware loading; the full fix is a custom
  dispatcher.
- **`CFI_CLANG` / `RANDSTRUCT_FULL`**: with GCC the partial alternatives are
  `X86_KERNEL_IBT` (CET) and the existing heap hardening. Full kCFI needs
  Clang + a full rebuild + DKMS with the same toolchain; RANDSTRUCT needs GCC
  plugins (or Clang), a full rebuild, and DKMS with the same plugin + seed.
  Procedures and costs are documented, not executed.
- **`DEBUG_VIRTUAL`, `DEBUG_SG`, `DEBUG_NOTIFIERS`, `PAGE_TABLE_CHECK*`**:
  instrumentation, not production hardening. They belong in a separate debug
  kernel booted in the existing VM harness.
- **`UBSAN_TRAP`**: production keeps UBSAN in warn mode plus
  `BUG_ON_DATA_CORRUPTION` (already on); `panic_on_warn=1` only for test
  sessions.

## Files

- `alternatives.md` - full 20-row table (Spanish), per-block detail, exact
  toolchain procedures and costs.
- `apply-alternatives.sh` - `scripts/config` changes for the safe set only;
  dry-run by default, `--apply` to write. Not executed; validated with
  `bash -n`.
- `policies/dkms-signing.conf` - DKMS signing template.
- `policies/apparmor-binfmt-misc` - AppArmor rules to restrict binfmt
  registration.
- `policies/systemd-seccomp-modify-ldt.conf` - deny `modify_ldt` by default.
- `policies/systemd-seccomp-32bit.conf` - `SystemCallArchitectures=native`.
- `policies/sysctl-lockdown-lite.conf` - sysctls approximating lockdown.
- `policies/debug-kernel.fragment` - debug-kernel-only config.

## How to use

```bash
cd /path/to/linux-7.0.14
hardening/kspp-alternatives/apply-alternatives.sh          # dry run
hardening/kspp-alternatives/apply-alternatives.sh --apply  # safe changes only
make olddefconfig
diff -u .config.orig .config
make -j"$(nproc)"
```

Optional items (32-bit default off, IBT, RANDSTRUCT, MODULE_SIG_FORCE,
lockdown, hibernation) are printed by the script and documented in
`alternatives.md`; they are deliberately not applied.

Nothing here was compiled or executed against the real config. The script was
only syntax-checked with `bash -n`.

## Confidence

- **High** for alternatives backed by symbols that exist in this config and
  the 7.0.14 tree: `IA32_EMULATION_DEFAULT_DISABLED`, `ia32_emulation=`,
  `INET_DIAG_DESTROY`, `FW_LOADER_USER_HELPER`, `page_table_check=on`,
  `module.sig_enforce`, `lockdown=`, `nohibernate`.
- **Medium** for the DKMS/MOK signing chain (depends on the DKMS version,
  distro and kernel keyring; verify with `modinfo -F sig_id` and taint).
- **Medium** for CFI/RANDSTRUCT with an alternate toolchain: the procedure is
  correct, but NVIDIA is not guaranteed and the cost is a full rebuild.
