# QEMU Attack-Surface Robustness Testing

## Purpose

This document describes a **defensive, VM-only** robustness campaign for the
`opencode-hardened` Linux kernel. The goal is to measure whether the kernel
remains stable when exposed to malformed and boundary-condition inputs from
userspace. This is **not** an exploitation guide and it intentionally omits
actionable attack procedures.

All tests run inside QEMU. No test is run against the host system.

## Scope (High-Level Stimulus Classes)

The campaign exercises kernel robustness using broad classes of invalid or
stressful userspace behavior, described only at a high level:

- **Malformed syscall inputs:** system calls invoked with unexpected argument
  combinations, invalid pointers/lengths, and nonsensical flag values.
- **Boundary and limit values:** zero/maximum-sized buffers, extreme numeric
  values, and edge-case resource identifiers.
- **Resource exhaustion pressure:** high-rate syscall activity and repeated
  allocation/lifetime churn to stress error-handling paths.
- **Memory-safety stress:** inputs that exercise kernel copy/validation paths
  and object lifetime handling under malformed requests.
- **Concurrency/race pressure:** multiple userspace workers issuing concurrent
  syscalls to widen scheduling/interleaving coverage.
- **Speculative-execution exposure surface (passive):** the kernel image is
  built with the configured CPU-mitigation options; this campaign does not
  attempt to weaponize side channels, but records mitigation configuration as
  part of the defensive posture.

Out of scope for this run: physical access attacks, GPU/firmware-specific
device abuse, network-facing remote exploit attempts, and hardware-specific
microarchitectural proof-of-concept evaluation.

## Test Harness

- **Hypervisor:** QEMU x86_64 (`qemu-system-x86_64`), using KVM acceleration
  when `/dev/kvm` is available, otherwise TCG.
- **Guest image:** a purpose-built initramfs containing a static busybox and
  the `trinity` syscall fuzzer (dynamic binary; required runtime loader/libc
  copied into the initramfs).
- **Boot contract:** the guest prints `=== KTEST START ===`, kernel version,
  and `/proc/cmdline`, then runs a bounded trinity session and prints
  `=== KTEST END ===` before powering off.
- **Kernel command line:** `console=ttyS0 panic=-1 oops=panic`.
- **Time bound:** host-side QEMU timeout (`TIMEOUT`, default 420s) and an
  in-guest trinity wall-clock timeout (300s). The trinity syscall count is
  bounded (`-N 1000000`).
- **Logs:** serial console captured to `logs/attack-<timestamp>.log`.

Artifacts:

- `mk-initramfs-fuzz.sh` - builds the fuzz initramfs.
- `run-attack-test.sh` - boots QEMU, captures logs, and evaluates pass/fail.

## Pass/Fail Criteria

A run is a **PASS** only when all of the following hold:

1. The serial log contains `=== KTEST START ===` (the guest userspace started).
2. The serial log does **not** contain kernel failure markers:
   `Kernel panic`, `Oops`, `BUG:`, or `general protection fault`.
3. The test harness exits with code 0.

A run is a **FAIL** when any failure marker is present, or when the test did
not start. A missing `=== KTEST END ===` is reported (it can indicate the VM
was killed by the host timeout) but is evaluated together with the failure
markers and the trinity exit status.

## Limitations

- **Fuzzing does not prove absence of vulnerabilities.** A passing run means no
  observed crash/corruption signature under this bounded workload, not that the
  kernel is free of zero-day defects.
- **No KASAN/KMSAN/UBSAN in this run.** Without kernel sanitizers, memory
  corruption may be silent and go undetected unless it causes an obvious crash.
- **Coverage is bounded.** The run is time- and syscall-count-limited, uses a
  minimal initramfs environment, and does not exercise every driver/subsystem.
- **No hardware-specific coverage.** GPU, physical peripherals, firmware/BIOS
  paths, and real network interfaces are not exercised by this VM-only test.
- **No privilege-escalation proof.** The harness checks for kernel stability
  markers, not for stealthy logic bugs or policy bypasses that do not crash.
- **Configuration-dependent.** Results apply only to the tested kernel image and
  its configuration; different configs or hardware can behave differently.

## Mitigations Observed (General, Defensive)

The tested kernels are built from the `opencode-hardened` configuration. The
following hardening properties are expected/observed at a general level (see
the kernel config and boot logs for exact per-feature status):

- **Hardened memory allocator behavior:** slab hardening options (e.g., slab
  freelist hardening/redzoning-related protections as configured).
- **Usercopy bounds checking:** hardened usercopy configuration to detect
  out-of-bounds copies between kernel and userspace objects.
- **List/debug integrity checks:** kernel debug/list integrity options enabled
  to catch corrupted list operations.
- **Stack protections:** stack protector and related compiler-assisted
  defenses.
- **Write-xor-execute discipline:** kernel memory is expected to avoid writable
  and executable mappings (W^X), subject to architecture/config constraints.
- **KASLR:** kernel address space layout randomization enabled in config.
- **CPU speculative-execution mitigations:** PTI/retpoline/related mitigations
  as configured and reported by the kernel for the virtual CPU.
- **Lockdown / module/signing hardening:** lockdown and module signature
  settings present in the hardened config (exact runtime mode depends on boot
  policy).
- **IOMMU:** IOMMU support is enabled in config; actual DMA isolation in QEMU
  depends on the emulated platform and is not equivalent to physical IOMMU
  enforcement.

These are defensive controls; none should be read as a claim of complete
exploitation resistance.

## Results

### 7.0.14-opencode-hardened (QEMU x86_64)

- **Kernel:** `/home/e/Documentos/Proyecto predeterminado/hardened-linux-kernel/hardening/vm-boot-test/work/vmlinuz-7.0.14-opencode-hardened`
- **Log:** `logs/attack-20261208-165138.log`
- **Date:** 2026-12-08 16:51:38 local (run timestamp in log name)
- **Host duration:** 306 s (QEMU exit code 0)
- **Acceleration:** KVM (`-enable-kvm -cpu host`), 4 vCPUs, 1024 MiB RAM
- **Guest command:** `timeout 300 /bin/trinity -C 4 -N 1000000 -x reboot --dangerous -q`
- **Trinity:** ran to completion of the wall-clock bound (`TRINITY-EXIT:143`, i.e. terminated by the 300 s `timeout` as expected); 192738 iterations reported (`[F:146374 S:45488 HI:1281]`).
- **Markers (KTEST START/END):** both present.
- **Kernel failure markers (real, excluding command-line echoes and the harness marker line):**
  - `BUG:`: 0
  - `Oops`: 0
  - `Kernel panic`: 0
  - `general protection fault`: 0
  - `WARNING:`: 6 (all benign VFS messages triggered by trinity exercising legacy interfaces: "using old stat() call. Recompile your binary." and "The mand mount option has been deprecated"; no kernel `WARNING:` stack trace / WARN_ON signature)
- **Result:** **PASS** (no panic/oops/BUG/GPF markers detected).

Notes:
- The initramfs marker-printing line had a cosmetic formatting bug (`echo 0` fallback produced split lines). The marker values were confirmed by direct log scan; `mk-initramfs-fuzz.sh` was fixed for subsequent runs.
- The log contains expected audit/seccomp/trinity noise (e.g., `audit: type=1326` syscall denials, `Invalid ELF header magic` messages) consistent with malformed-input stress; these are not kernel failure markers.

### 7.3.8-opencode-hardened (QEMU x86_64)

- **Kernel:** `/tmp/opencode/ksrc3/linux-7.3.8/arch/x86/boot/bzImage` (when build completes)
- **Status:** pending (awaiting orchestrator signal that the 7.3.8 build is complete). The same harness (`run-attack-test.sh`) will be rerun with this kernel and results appended here.
