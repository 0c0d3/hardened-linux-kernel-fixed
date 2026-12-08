# Verificación repetida (3×) del arranque en VM

- **Fecha:** 2026-12-08, 14:57–14:58 (UTC−3)
- **Kernel probado:** `/boot/vmlinuz-7.0.14-opencode-hardened` (`7.0.14-opencode-hardened #3 SMP PREEMPT_DYNAMIC`)
- **Arnés:** `hardening/vm-boot-test/run-vm-test.sh` + `mk-initramfs.sh` (initramfs busybox estático)
- **Aceleración:** KVM (`-enable-kvm -cpu host`; `/dev/kvm` accesible por ACL) en las 3 corridas
- **Verificador runtime:** `hardening/runtime-verify/verify-runtime.sh` con `KCONFIG=/boot/config-7.0.14-opencode-hardened`

## Permisos del kernel

`/boot/vmlinuz-7.0.14-opencode-hardened` es `-rw-r--r-- root:root`, es decir **legible** por el usuario sin privilegios. No hizo falta copiarlo ni usar `sudo` (no se ejecutó el comando `install -m 0644`).

## Metodología

Para no escribir fuera de `repeat3/`, cada corrida usó:

```sh
TIMEOUT=120 KVM=auto \
WORKDIR=".../vm-boot-test/repeat3/work" \
LOG=".../vm-boot-test/repeat3/runN-vm.log" \
  hardening/vm-boot-test/run-vm-test.sh /boot/vmlinuz-7.0.14-opencode-hardened
```

y al finalizar cada una:

```sh
KCONFIG=/boot/config-7.0.14-opencode-hardened \
  hardening/runtime-verify/verify-runtime.sh   # solo lectura
```

## Resultados de las 3 corridas

| Corrida | Resultado | Duración | Log serial | Marcador |
|---|---|---|---|---|
| 1 | **PASS** | 2,8 s | `run1-vm.log` | `VM-BOOT-OK Linux (none) 7.0.14-opencode-hardened ... x86_64 GNU/Linux` |
| 2 | **PASS** | 2,6 s | `run2-vm.log` | idem |
| 3 | **PASS** | 2,6 s | `run3-vm.log` | idem |

`run-vm-test.sh` devolvió código 0 en las 3 corridas: el kernel llegó a userspace, imprimió `VM-BOOT-OK`, ejecutó sus chequeos, imprimió `VM-BOOT-DONE` y apagó la VM limpiamente (`reboot: Power down`).

## Errores y warnings en los logs

Búsqueda en los 3 logs de `BUG:`, `Oops`, `WARNING:`, `panic`, `Call Trace`:

- **Sin `BUG:`, `Oops`, `WARNING:` ni `Call Trace`** en ninguna corrida.
- Las únicas coincidencias de `panic`/`oops` son la línea de cmdline que el propio arnés pasa al kernel a propósito: `... panic=-1 oops=panic`. No son errores del kernel.
- Sin líneas `Tainted:` (el kernel no quedó marcado).
- Sin otros errores visibles en el log serial.

## verify-runtime.sh (tras cada corrida)

Resultado idéntico en las 3 corridas (solo cambia la línea de fecha):

```
Resumen: 11/13 PASS (SKIP: 1) (FAIL: 2) -- 14 checks
FAIL: lockdown module-policy
SKIP: kaslr
```

- `[SKIP] kaslr`: sin `Kernel Offset` en el log; no verificable sin privilegios (`CONFIG_RANDOMIZE_BASE=y`).
- `[FAIL] lockdown`: `modo none (lockdown desactivado)`.
- `[FAIL] module-policy`: `modules_disabled=0 sig_enforce=N lockdown=none`.

Notas: el script terminó con código 1 en las 3 (por esos 2 FAIL), es de solo lectura y verifica el runtime del **host** (que corre el mismo kernel 7.0.14-opencode-hardened), no el initramfs interno de la VM, que se apaga tras el boot. Estos FAIL describen el estado de políticas runtime del host y **no afectan el resultado del arranque**.

## Conclusión

**Sí: las 3 corridas pasaron sin errores.** 3/3 PASS con KVM, 2,6–2,8 s cada una, sin `BUG:`, `Oops`, `WARNING:`, `Call Trace`, panic real ni taint en ningún log. El arranque del kernel es reproducible y limpio. Los únicos hallazgos son los 2 FAIL de `verify-runtime` (lockdown y política de módulos), constantes en las 3 corridas y ajenos al proceso de arranque.
