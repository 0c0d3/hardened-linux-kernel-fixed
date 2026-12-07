# Test Report - Linux 7.0.14-hardened

Date: 2026-12-07
Host: Linux Mint 22.3 (Zena), x86_64, 24 vCPUs, 62 GiB RAM, NVIDIA GTX 1080 Ti
Test kernel: 7.0.14-hardened (built 2026-12-07 11:30 -03)

## 1. Static configuration analysis

Tool: [kernel-hardening-checker](https://github.com/a13xp0p0v/kconfig-hardened-check)
(commit b2acfd4), against the final `.config`.

Result: **151 checks OK, 109 checks FAIL** (full output in
`kconfig-hardened-check-output.txt`).

The FAILs are dominated by the `grsecurity`, `CLIP OS` and `GrapheneOS`
profiles, which recommend disabling features this desktop needs:
user namespaces (browser/container sandboxes), io_uring, BPF, kprobes,
ftrace, kexec/crash-dump, 16-bit emulation (DOSBox/Wine), staging drivers
(wifi hardware), AIO, `/dev/mem`-adjacent tooling, and so on. Disabling them
would "harden" the kernel by breaking the machine, which contradicts the
requirement that the system keeps working exactly as before.

The KSPP-profile items that are compatible with a desktop were applied:
see the table in `README.md`.

## 2. Attack-surface classes and what was actually exercised

| Attack class | Exercised? | How / why not |
|---|---|---|
| Malformed system calls | **Yes** | trinity 2023.01, 4 children, 300 s, 32-bit and 64-bit ABIs |
| Resource exhaustion via syscalls | **Yes** | trinity allocates fds, shm, sockets, threads |
| Memory-corruption attempts | **Partially** | trinity + hardened allocator; no KASAN build, so silent corruption may go undetected |
| Privilege escalation via kernel API | **Partially** | static config review + unprivileged-syscall fuzzing |
| Speculative-execution side channels | **Verified mitigations** | `/sys/devices/system/cpu/vulnerabilities/*` inspected in the guest |
| Stack exhaustion / overflow | **Yes** | `SCHED_STACK_END_CHECK`, 8 KiB stacks, fuzzed deep call chains |
| Boot-time integrity | **Yes** | QEMU boot with `panic=-1 oops=panic`; clean poweroff |
| Physical / DMA / Evil Maid | **No** | out of scope (would need hardware, not a VM) |
| GPU / proprietary driver attacks | **No** | the VM has no NVIDIA GPU; DKMS build was verified separately |
| Network attacks against services | **No** | covered by the host firewall/pool audit, not by this kernel test |
| Supply chain | **Yes (source)** | tarball verified against kernel.org SHA-256 |
| **Zero-days** | **Impossible by definition** | an unknown vulnerability cannot be enumerated; fuzzing is the closest proxy |

## 3. QEMU boot test

Command shape:

```
qemu-system-x86_64 -kernel arch/x86/boot/bzImage -initrd initramfs.gz \
  -append "console=ttyS0 panic=-1 oops=panic" -nographic -m 4096 -smp 4 \
  -no-reboot -enable-kvm
```

Evidence from the guest console:

- `Linux version 7.0.14-hardened (e@e) (gcc ... 13.3.0) #3 SMP PREEMPT_DYNAMIC`
- Lockdown interface present: `[none] integrity confidentiality`
- CPU vulnerability report (guest):
  - meltdown: Mitigation: PTI
  - spectre_v1: Mitigation: usercopy/swapgs barriers and __user pointer sanitization
  - spectre_v2: Mitigation: Retpolines; STIBP: disabled; RSB filling; BHI: Retpoline
  - retbleed: Not affected
  - l1tf: Mitigation: PTE Inversion
  - mds: Vulnerable: Clear CPU buffers attempted, no microcode (host CPU microcode)
  - spec_store_bypass: Vulnerable (host CPU)
  - others: Not affected
- Clean `reboot: Power down` at the end.

## 4. Fuzzing with trinity

- Duration: 300 s (killed by the harness timeout at the end, exit 143 = SIGTERM, expected)
- Enabled syscalls at start: 442 (32-bit) and 361 (64-bit), 90 disabled by default,
  `reboot` excluded so the guest does not power off mid-run.
- 208 userspace `trap divide error` events: these are crashes **inside the
  trinity process itself** (its own generated test cases), not kernel faults.
  The kernel logged the traps and kept running.
- One benign kernel message: `WARNING: The mand mount option has been deprecated`.
- `Invalid ELF header magic` from the exec fuzzing: correctly rejected by the
  kernel.
- **No** `BUG:`, `Oops`, `kernel panic`, `general protection fault` or
  `WARNING:` from kernel code. No KASAN reports (KASAN is not enabled in a
  production config).

## 5. Integration verification on the host

- DKMS rebuilt NVIDIA 580.196.07 for the new kernel; 8 `nvidia*.ko` present
  in `/boot/initrd.img-7.0.14-hardened`.
- All pre-existing services (BCH/DGB pool stack, nginx, SSH tunnels) were
  active before and after installation.
- GRUB `saved_entry` still points to the stock 7.0.0-44-generic kernel:
  the new kernel is opt-in until the user confirms it works.

## 6. Residual risk and recommendations

1. Boot the hardened kernel once and run the desktop for a few days.
2. Re-run `trinity` with a different seed for longer sessions.
3. A KASAN build catches far more memory bugs; use it for fuzzing, not daily use.
4. Keep the stock kernel installed as a rescue entry.
5. No kernel can resist physical access or an attacker who already has root.

## 7. Publication note

The release name shown in this repository is the published identifier
`7.0.14-hardened` (`CONFIG_LOCALVERSION`). A local installation may carry a
different suffix. The captured console log was normalized to the published
name; no other content of the evidence was modified.
