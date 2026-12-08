# Module signing for the hardened kernel

Keep `CONFIG_MODULES=y` and still get the security property the checker wants
(`CONFIG_MODULES=n` in `tests/kconfig-hardened-check-output.txt:155`): with
`CONFIG_MODULE_SIG_FORCE=y` the kernel refuses to load any module that is not
signed by a key it trusts. NVIDIA, DKMS and the rest of the system keep
working, but only signed module code can enter the kernel.

The full design (in Spanish), including Kconfig lines, key generation,
risks and rollback, is in [`module-signing-plan.md`](module-signing-plan.md).

## Files

| File | Purpose |
|---|---|
| `module-signing-plan.md` | Complete plan: current config, target Kconfig, key handling, DKMS/NVIDIA, Secure Boot, risks, rollback |
| `sign-modules.sh` | Idempotent signer/verifier for every `*.ko[.gz/.xz/.zst]` under `/lib/modules/<release>` |
| `dkms-sign-hook.sh` | DKMS `POST_BUILD` hook that signs the NVIDIA modules after every rebuild |
| `.gitignore` | Keeps `keys/` (private key) out of git |

## Current state (config/config-7.0.14-hardened)

- `CONFIG_MODULES=y` (`:1058`), `CONFIG_MODULE_SIG=y` (`:1071`),
  `CONFIG_MODULE_SIG_ALL=y` (`:1073`), SHA-512 (`:1076`, `:1080`).
- `CONFIG_MODULE_SIG_FORCE` is **not set** (`:1072`) - the checker's only FAIL
  for module signing (`tests/kconfig-hardened-check-output.txt:90`).
- `CONFIG_MODULE_SIG_KEY="certs/signing_key.pem"` (`:12575`) is the
  auto-generated default; `CONFIG_SYSTEM_TRUSTED_KEYS=""` (`:12579`).

Two findings that matter more than the config itself:

1. **Installed modules are currently unsigned.** `modinfo -F signature` is
   empty for in-tree and DKMS modules because `scripts/05-install.sh:21` runs
   `strip --strip-debug` after `modules_install`, and `strip` drops the appended
   PKCS#7 signature (verified on this machine). Enabling `FORCE=y` without
   re-signing would make the kernel unable to load *any* module.
2. **The private key of the installed kernel is gone.** Its build tree
   (`/tmp/opencode/ksrc/linux-7.0.14`) no longer exists and no
   `signing_key.pem` was found. Enabling enforcement requires a rebuild with a
   project-owned key.

## Quick start

```bash
# 1. create the project key (see the plan, section 3)
cd hardening/module-signing
mkdir -p keys && chmod 700 keys
openssl req -new -x509 -newkey rsa:4096 -sha512 -days 36500 -nodes \
    -subj "/CN=hardened-linux-kernel module signing key" \
    -keyout keys/module-signing.key -out keys/module-signing.crt
chmod 600 keys/module-signing.key
cat keys/module-signing.key keys/module-signing.crt > keys/module-signing.pem

# 2. before building: copy the PEM into the kernel tree and set
#    CONFIG_MODULE_SIG_FORCE=y, CONFIG_MODULE_SIG_KEY="certs/module-signing.pem"
#    (spaces in this repo's path break Kbuild, so do not point at the repo)

# 3. after installing a kernel (05-install.sh strips modules!), re-sign
#    everything for that release and regenerate the initramfs
sudo ./sign-modules.sh -k 7.0.14-opencode-hardened -i

# 4. install the DKMS hook once per NVIDIA version
sudo install -m 755 dkms-sign-hook.sh /usr/src/nvidia-580.196.07/dkms-sign-hook.sh
echo 'POST_BUILD="dkms-sign-hook.sh $kernelver"' | sudo tee /etc/dkms/nvidia.conf
```

## Risks (short version)

- `CONFIG_MODULE_SIG_FORCE=y` rejects unsigned modules. If NVIDIA is not
  re-signed, there are no graphics; if the initramfs modules are not signed,
  the system does not boot.
- Losing the private key means rebuilding the kernel before any module can be
  signed again.
- Secure Boot is disabled on this machine (`mokutil --sb-state`), so no MOK
  enrollment is needed. The kernel's built-in module key is what it trusts.
- `module.sig_enforce=0` does **not** disable enforcement when the config is on.
  Rollback is booting the stock kernel or rebuilding with `FORCE=n`.

Verify with `modinfo -F signer` / `modinfo -F signature`, and test the new
kernel in QEMU (`scripts/04-test-qemu.sh`) before relying on it.
