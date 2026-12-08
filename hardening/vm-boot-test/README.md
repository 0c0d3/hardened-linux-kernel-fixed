# VM boot test harness

Minimal QEMU harness to check that a Linux kernel image actually boots to
userspace before you install or rely on it. It boots the kernel with a tiny
initramfs (static busybox, no modules, no root filesystem) and looks for a
success marker on the serial console.

This is a **boot smoke test**, not a driver or hardware test.

## Files

```
mk-initramfs.sh   build the minimal initramfs (busybox + /init)
run-vm-test.sh    build the initramfs, boot QEMU, check the serial log
work/             generated initramfs and staging tree (git-ignored)
logs/             generated serial logs (git-ignored)
```

## Requirements

- `qemu-system-x86_64`
- `cpio`, `gzip`
- a **static** busybox (on Ubuntu/Debian: `busybox-static`, usually
  `/usr/bin/busybox`)
- optional: `/dev/kvm` for hardware acceleration (falls back to TCG)

## Usage

```bash
cd hardening/vm-boot-test

# boot-test a kernel image
./run-vm-test.sh /path/to/vmlinuz
```

The script exits `0` only if the serial log contains `VM-BOOT-OK`. The log
path is printed and kept under `logs/` by default.

### /boot images are often root-only

Kernel images in `/boot` are commonly mode `0600` owned by `root`. These
scripts **never call `sudo`**. Copy the image somewhere readable first, as
root, or run the harness as root:

```bash
# as root (or with read access to /boot):
install -m 0644 /boot/vmlinuz-7.0.14-opencode-hardened /tmp/vmlinuz-test
./run-vm-test.sh /tmp/vmlinuz-test
```

If the image is not readable the script stops with an explanatory error.

### Environment variables

| Variable  | Default                                  | Meaning                          |
|-----------|------------------------------------------|----------------------------------|
| `TIMEOUT` | `120`                                    | seconds before QEMU is killed    |
| `MEM`     | `512`                                    | guest RAM in MiB                 |
| `CPUS`    | `2`                                      | guest vCPUs                     |
| `KVM`     | `auto`                                   | `auto`, `1` (require) or `0` (off) |
| `LOG`     | `logs/vm-boot-<timestamp>.log`            | serial log path                 |
| `WORKDIR` | `work`                                   | initramfs build directory       |

Example with TCG (no KVM), a 3 minute timeout and an explicit log:

```bash
KVM=0 TIMEOUT=180 LOG=logs/tcg-boot.log ./run-vm-test.sh /tmp/vmlinuz-test
```

## What the guest does

`/init` (PID 1) mounts `devtmpfs`, `/proc` and `/sys`, prints

```
VM-BOOT-OK Linux ... x86_64 ...
```

then dumps `/proc/cmdline`, a line from `/proc/cpuinfo`, the CPU mitigation
status from `/sys/devices/system/cpu/vulnerabilities/*` and the tail of
`dmesg`, and finally powers the VM off. The kernel is booted with
`console=ttyS0 panic=-1 oops=panic` and QEMU runs with `-no-reboot`, so a
panic makes QEMU exit instead of hanging.

## Exit codes

| Code | Meaning                                                        |
|------|----------------------------------------------------------------|
| `0`  | boot reached userspace (`VM-BOOT-OK` in the log)               |
| `1`  | no marker: panic, hang or timeout (log tail is printed)         |
| `2`  | usage/environment error (unreadable kernel, no QEMU, bad KVM)  |

## What this tests and what it does not

It **does** verify that the kernel:

- decompresses and boots under QEMU x86_64,
- initializes enough core subsystems to reach userspace,
- can mount `devtmpfs`, `/proc` and `/sys`,
- runs a userspace init and powers off cleanly.

It does **not** test:

- drivers, GPU, networking, storage or any real hardware,
- kernel modules or the installed initramfs/root filesystem,
- the full boot (systemd, services, login),
- syscall fuzzing or security robustness (for that see
  `scripts/04-test-qemu.sh` in the repository root),
- performance or long-running stability.

A kernel can pass this test and still fail on real hardware, and a kernel
with a broken optional driver can still pass. Treat it as a first gate: "the
image is not obviously unbootable".
