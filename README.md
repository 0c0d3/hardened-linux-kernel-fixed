# Hardened Linux Kernel 7.0.14

A hardened Linux kernel built from verified upstream source (kernel.org,
`linux-7.0.14.tar.xz`) on a Debian/Ubuntu-based Linux desktop, installed **alongside** the stock
kernel so the system keeps booting the known-good kernel until the hardened
one is explicitly selected.

- **Kernel release:** `7.0.14-hardened`
- **Built for:** x86_64
- **Base config:** the distribution config of `7.0.0-44-generic`
  (`/boot/config-7.0.0-44-generic`), i.e. full hardware and driver support.
- **bzImage SHA-256:** `d122db71c8013e2ba09e1f54183eab76f4f8928545b536826e31b2110cf9864c`
- **MIT License** for this repository's scripts and documentation (the Linux
  kernel source itself is GPL-2.0; see `NOTICE`).

## Licensing and third-party components

This repository contains only the project's own scripts, configuration and
documentation, released under the MIT License. It does **not** redistribute
the Linux kernel source (GPL-2.0, fetched from kernel.org) or any proprietary
driver.

The host uses the proprietary **NVIDIA** driver for daily work. That driver is
closed source, governed by NVIDIA's license, and is **not included or
redistributed** in this repository. It is installed separately from NVIDIA or
distribution packages and remains under NVIDIA's terms. Each third-party
component keeps its own license; nothing here relicenses it.

Security handling for that driver is version-based: when a declared CVE
affects the installed driver, the remediation is to update to the driver
version that contains the fix. The repository records the required versions
and the CVE evidence, never the proprietary driver code or binaries.

## Honest scope: what "impenetrable" means here

No kernel is impenetrable. A claim of zero-day resistance cannot be tested:
by definition a zero-day is a vulnerability nobody knows about yet, so no
test suite can enumerate it. What this project does instead is:

1. Reduce the attack surface and enable defence-in-depth mitigations.
2. Verify the result with static configuration analysis.
3. Boot the kernel in an isolated VM and fuzz it with a syscall fuzzer.
4. Document exactly what was tested and what was not.

The kernel is hardened, not magic.

## Hardening applied on top of the distribution config

| Option | Value | Purpose |
|---|---|---|
| `CONFIG_INIT_ON_ALLOC_DEFAULT_ON` | y | Zero heap on allocation (blocks uninitialised-memory leaks) |
| `CONFIG_INIT_ON_FREE_DEFAULT_ON` | y | Zero heap on free |
| `CONFIG_RANDOMIZE_KSTACK_OFFSET_DEFAULT` | y | Random per-syscall kernel stack offset |
| `CONFIG_SLAB_FREELIST_RANDOM` | y | Random freelist order |
| `CONFIG_SLAB_FREELIST_HARDENED` | y | Freelist pointer obfuscation |
| `CONFIG_HARDENED_USERCOPY` | y | Bounds-check copy_to/from_user |
| `CONFIG_FORTIFY_SOURCE` | y | Compile-time/runtime bounds checks |
| `CONFIG_STACKPROTECTOR_STRONG` | y | Stack canaries everywhere |
| `CONFIG_STRICT_KERNEL_RWX` / `STRICT_MODULE_RWX` | y | W^X for kernel and modules |
| `CONFIG_DEBUG_LIST` | y | Detect linked-list corruption |
| `CONFIG_LIST_HARDENED` | y | List pointer integrity checks |
| `CONFIG_BUG_ON_DATA_CORRUPTION` | y | Panic (fail closed) on corrupted data structures |
| `CONFIG_ZERO_CALL_USED_REGS` | y | Clear registers on function return (gadget reduction) |
| `CONFIG_SHUFFLE_PAGE_ALLOCATOR` | y | Randomise page allocator order |
| `CONFIG_IO_STRICT_DEVMEM` | y | Restrict `/dev/mem` to driver-requested regions |
| `CONFIG_SECURITY_LOCKDOWN_LSM` | y | Lockdown LSM available (`[none] integrity confidentiality`) |
| `CONFIG_SECURITY_DMESG_RESTRICT` | y | `dmesg` restricted to privileged users |
| `CONFIG_SECURITY_YAMA` | y | ptrace scope restrictions |
| `CONFIG_SECURITY_LANDLOCK` | y | Landlock unprivileged sandboxing |
| `CONFIG_SCHED_STACK_END_CHECK` | y | Detect kernel stack overflow |
| `CONFIG_DEBUG_WX` | y | Report W+X mappings at boot |
| `CONFIG_RANDOMIZE_BASE` / `RANDOMIZE_MEMORY` | y | KASLR for kernel text and memory regions |

The full, exact configuration used is `config/config-7.0.14-hardened`.

## Integration verification

- Out-of-tree kernel modules (the locally installed proprietary GPU driver,
  not redistributed here) were rebuilt with DKMS against this kernel and are
  present in the generated initramfs.
- Pre-existing system services were checked before and after installation and
  all remained active.
- **Rollback is trivial**: the stock kernel stays installed and remains the
  GRUB default (`saved_entry` points to it) until you decide otherwise.

## Repository layout

```
config/   exact .config used for the build
scripts/  reproducible fetch, hardening, build, test and install scripts
tests/    static-analysis output and the QEMU boot + fuzzing session log
```

## Build

```bash
# fetch and verify the source (kernel.org sha256)
./scripts/01-fetch-source.sh

# apply the hardening delta over your current running config
./scripts/02-apply-hardening.sh

# compile with all cores (took about an hour with the full distro config)
./scripts/03-build.sh

# boot in QEMU and fuzz syscalls for 5 minutes
./scripts/04-test-qemu.sh

# install next to the stock kernel (requires root)
sudo ./scripts/05-install.sh
```

## Test results

See `tests/TEST-REPORT.md`. Summary:

- Static analysis (`kernel-hardening-checker`): **151 OK / 109 FAIL** against
  the most aggressive profiles (grsecurity, CLIP OS, GrapheneOS). Most FAILs
  are deliberate: those profiles disable user namespaces, io_uring, BPF, etc.,
  which would break browsers, containers and tooling on a desktop.
- QEMU boot of the new kernel: **successful**, including CPU mitigation
  reporting.
- 5-minute `trinity` syscall fuzzing inside the VM: **no kernel BUG, oops,
  panic, warning or general-protection fault**. The only warnings were a
  userspace divide-by-zero inside trinity itself and the kernel's benign
  "mand mount option deprecated" message.

## What was not tested

- Real zero-days (impossible by definition).
- Hardware-specific attacks (GPU, firmware) - the test VM has no GPU.
- Physical attacks, DMA attacks, Evil Maid - out of scope here.
- Network penetration against running services - covered separately by a
  host audit, not by this kernel test.
- Long-running soak tests - run it for a few days under your normal workload.

## Boot selection

After installation, reboot and pick
`Advanced options for Ubuntu > Ubuntu, with Linux 7.0.14-hardened`
in the GRUB menu. The stock kernel remains the default. If the hardened
kernel does not work for you, simply do not select it, or remove it with
`sudo apt remove`-style manual cleanup of `/boot/*7.0.14-hardened*`
and `/lib/modules/7.0.14-hardened`, then `sudo update-grub`.
