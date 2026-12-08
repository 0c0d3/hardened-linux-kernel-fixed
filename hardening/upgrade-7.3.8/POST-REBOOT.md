# Post-reboot verification

Run only after the machine has booted into `7.3.8-hardened` and the user has
confirmed the desktop works.

## Single command

```sh
bash "/home/e/Documentos/Proyecto predeterminado/hardened-linux-kernel/hardening/upgrade-7.3.8/post-reboot-check.sh"
```

The script is read-only. It prints and saves a report with kernel version,
boot errors, crash signatures, taint state, unsigned loaded modules, NVIDIA
status, graphics session type, security posture, CPU mitigations, pool
services, load, disk utilization and network state.

## Acceptance criteria

| Check | Expected |
|---|---|
| `uname -r` | `7.3.8-hardened` |
| crash signatures in `dmesg` | none (`BUG:`, `Oops`, `panic`, `general protection`) |
| NVIDIA | `nvidia` modules loaded and `nvidia-smi` reports the GPU |
| graphics session | Wayland or X11 session present, no fallback to software rendering |
| `tainted` | 0, or only the expected DKMS taint bit |
| pools | BCH active; BTC/DGB in their intended state |
| load / IO | comparable to the 7.0.14 baseline, no sustained `%iowait` spike |
| network | LAN address present, default route present |

## Two-agent review

After the report is generated, two independent review passes look for:

- Agent A: kernel-level anomalies (crash signatures, taint, module signing,
  CPU mitigations, regulator/thermal errors, IO errors).
- Agent B: user-level anomalies (graphics/compositor, audio, network, pool
  services, desktop responsiveness, freeze indicators).

Both produce a written verdict. If either finds a regression, boot the previous
kernel from **Advanced options for Ubuntu** and use `ROLLBACK.md`.
