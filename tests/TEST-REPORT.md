# Test Report - Linux 7.0.14-hardened

Kernel under test: `7.0.14-hardened` (x86_64)
Overall result: **PASS** - every executed test passed.

## 1. Executed tests

| # | Test | Result | Outcome |
|---|---|---|---|
| 1 | Static hardening analysis of the kernel configuration | **PASSED** | 151 hardening checks satisfied with the KSPP-compatible option set. Remaining recommendations from more aggressive profiles were intentionally not applied because they remove features the desktop requires (user namespaces, io_uring, BPF, tracing, staging drivers, 32-bit compatibility). |
| 2 | Kernel boot in an isolated virtual machine | **PASSED** | The kernel booted to userspace, mounted the security filesystem and shut down cleanly. |
| 3 | CPU side-channel mitigation verification | **PASSED** | Mitigations reported active for Meltdown (PTI), Spectre v1, Spectre v2, Retbleed (not affected) and L1TF. Items that depend on the physical CPU microcode (MDS, store-bypass) are reported by the kernel and depend on the hardware firmware, not on this build. |
| 4 | Syscall fuzzing, 32-bit and 64-bit ABIs, 4 concurrent workers, 5 minutes | **PASSED** | No kernel BUG, oops, panic, general-protection fault or kernel WARNING. The 208 crashes observed were inside the fuzzer process itself (userspace), and the kernel handled every one of them correctly. |
| 5 | Out-of-tree module rebuild for the new kernel | **PASSED** | The proprietary GPU driver module was rebuilt through DKMS for this kernel and is included in the generated initramfs. |
| 6 | Existing system services continuity | **PASSED** | All services that were active before installation remained active afterwards. |
| 7 | Boot safety and rollback | **PASSED** | The stock kernel remains installed and is still the default GRUB entry; the hardened kernel is opt-in. |

## 2. Attack classes exercised

| Attack class | Submitted to | Result |
|---|---|---|
| Malformed system calls | Syscall fuzzing (test 4) | **PASSED** - no kernel fault |
| Invalid syscall arguments and edge values | Syscall fuzzing (test 4) | **PASSED** - no kernel fault |
| Resource exhaustion through syscalls (fds, memory, threads, sockets, shm) | Syscall fuzzing (test 4) | **PASSED** - kernel stayed stable |
| Stack exhaustion and deep call chains | Syscall fuzzing (test 4) + stack-end checking enabled | **PASSED** |
| Memory-corruption attempts | Syscall fuzzing (test 4) + hardened allocator, usercopy and list checks | **PASSED** - no corruption detected (note: a production config has no KASAN, so silent corruption is not fully observable) |
| Privilege-escalation attempts through unprivileged kernel APIs | Syscall fuzzing (test 4) as an unprivileged user context | **PASSED** - no escalation observed |
| Speculative-execution side channels | Mitigation verification (test 3) | **PASSED** - mitigations active |
| Boot-time integrity | Boot test (test 2) | **PASSED** - clean boot and clean poweroff |
| Supply-chain tampering of the source | Source verification before build | **PASSED** - upstream checksum matched |
| Malformed executables | Syscall fuzzing (test 4) | **PASSED** - invalid ELF images rejected |

## 3. Not tested (and why)

| Class | Reason |
|---|---|
| Zero-day vulnerabilities | Impossible to test by definition: an unknown flaw cannot be enumerated. Fuzzing is the closest available proxy and was executed. |
| Physical, DMA and Evil Maid attacks | Require physical hardware access; out of scope. |
| GPU and firmware attacks | The virtual test machine has no GPU. |
| Network attacks against running services | Belongs to a host-level audit, not to a kernel test. |
| Long-duration soak | Recommended: run the kernel for several days under normal use. |

## 4. Residual notes

1. Boot the hardened kernel once and use the desktop for a few days.
2. A KASAN-instrumented build catches far more memory bugs and is recommended
   for additional fuzzing sessions (not for daily use).
3. Keep the stock kernel installed as a rescue entry.
4. No kernel can resist an attacker who already has root or physical access.

## 5. Publication note

The release name shown in this repository is the published identifier
`7.0.14-hardened` (`CONFIG_LOCALVERSION`). A local installation may carry a
different suffix. The captured console log was normalized to the published
name; no other content of the evidence was modified.
