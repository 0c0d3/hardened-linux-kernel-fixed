# Verificación runtime de autodefensa del kernel

Verificador **de solo lectura** que comprueba, sin privilegios, el estado en
caliente de las protecciones del kernel y emite `PASS`/`FAIL`/`SKIP` por check
más un resumen `N/M PASS`.

- **Script:** `hardening/runtime-verify/verify-runtime.sh` (POSIX `sh`, corre con
  bash, dash o busybox ash).
- **Kernel verificado:** 7.0.14-opencode-hardened, x86_64.
- **Ejecución del informe:** 2026-12-08 14:22:21 -03, host `e`, usuario `e`
  (uid 1000, sin sudo).
- **Garantía:** el script solo lee `/proc`, `/sys`, `/boot/config-*` y el log
  del kernel; no escribe, no monta, no cambia sysctls y no necesita root.

## Uso

```sh
# En la PC (autodetecta /boot/config-$(uname -r))
./verify-runtime.sh

# Con un config explícito (útil si /boot no está disponible)
KCONFIG=/ruta/config ./verify-runtime.sh --config /ruta/config
```

En un initramfs de VM conviene copiar junto al script el config del kernel y
ejecutar montando previamente `/proc` y `/sys` (el initramfs normalmente ya los
tiene montados):

```sh
cp verify-runtime.sh /ruta/initramfs/
KCONFIG=/ruta/config-7.0.14-hardened sh /ruta/initramfs/verify-runtime.sh
```

Código de salida: `0` si no hay ningún `FAIL`, `1` si hay al menos un `FAIL`,
`2` por error de uso. Los `SKIP` no afectan el código de salida.

## Cómo interpretar la salida

- `PASS`: la protección está activa o el valor es el endurecido esperado.
- `FAIL`: la protección está desactivada o el valor está por debajo del mínimo
  endurecido.
- `SKIP`: la interfaz no existe, no es legible sin privilegios o el kernel no
  emitió la evidencia necesaria; no se cuenta como aprobado ni como reprobado.
- `N/M PASS`: `N` checks aprobados sobre `M = PASS + FAIL` (checks evaluados).
  Los `SKIP` se informan aparte para no inflar el denominador.

## Checks

| # | Check | Fuente sin privilegios | Criterio PASS | Qué significa |
|---|-------|------------------------|---------------|----------------|
| 1 | `kaslr` | `/proc/cmdline`, log del kernel (`Kernel Offset`) | Sin `nokaslr` y offset de relocación distinto de `0x0` | El kernel se cargó en una dirección aleatoria, dificultando exploits que necesitan direcciones fijas. |
| 2 | `nx` | log del kernel (`NX (Execute Disable) protection: active`) o `/proc/cpuinfo` (`nx`) | Mensaje de NX activo o flag `nx` | Páginas de datos no ejecutables; bloquea ejecución de shellcode en stack/heap. |
| 3 | `smep` | `/proc/cpuinfo` (`smep`) | Flag presente | El CPU impide ejecutar código de usuario en modo supervisor (Supervisor Mode Execution Prevention). |
| 4 | `smap` | `/proc/cpuinfo` (`smap`) | Flag presente | El CPU impide que el kernel acceda directamente a memoria de usuario (Supervisor Mode Access Prevention). |
| 5 | `stack-protector` | `/boot/config-$(uname -r)` | `CONFIG_STACKPROTECTOR_STRONG=y` o `CONFIG_STACKPROTECTOR=y` | Canarios en el stack para detectar desbordes al retornar funciones (evidencia estática, ver limitaciones). |
| 6 | `aslr` | `/proc/sys/kernel/randomize_va_space` | `= 2` | Aleatorización completa de mmap, stack, heap y VDSO para procesos de usuario. |
| 7 | `dmesg-restrict` | `/proc/sys/kernel/dmesg_restrict` | `= 1` | Solo procesos con `CAP_SYSLOG` pueden leer el buffer del kernel; evita filtrar direcciones/estado. |
| 8 | `kptr-restrict` | `/proc/sys/kernel/kptr_restrict` | `= 1` o `= 2` | Oculta punteros del kernel en `/proc` y `/sys` a usuarios sin privilegios (2 = siempre). |
| 9 | `ptrace-scope` | `/proc/sys/kernel/yama/ptrace_scope` | `>= 1` | Restringe `ptrace` a procesos descendientes; reduce inyección de código entre procesos. |
| 10 | `bpf-unpriv` | `/proc/sys/kernel/unprivileged_bpf_disabled` | `= 1` o `= 2` | Deshabilita eBPF para usuarios sin privilegios (2 = permanente hasta reboot); reduce superficie de ataque. |
| 11 | `lockdown` | `/sys/kernel/security/lockdown` | Modo `integrity` o `confidentiality` | El LSM Lockdown restringe kexec, módulos no firmados, acceso a `/dev/mem`, etc. |
| 12 | `cpu-mitigations` | `/sys/devices/system/cpu/vulnerabilities/*` | Todos los archivos dicen `Not affected` o contienen `Mitigation` | Estado de las mitigaciones de CPU (Spectre, Meltdown, MDS, Retbleed, etc.). |
| 13 | `wx` | log del kernel (`DEBUG_WX`: `Checked W+X mappings`) | `no W+X pages found` | Ninguna página del kernel es a la vez escribible y ejecutable (W^X / STRICT_RWX efectivo). |
| 14 | `module-policy` | `/proc/sys/kernel/modules_disabled`, `/sys/module/module/parameters/sig_enforce`, lockdown | `modules_disabled=1` **o** `sig_enforce=Y` **o** lockdown activo | Política de carga de módulos: si no hay ninguna restricción, se pueden cargar módulos sin firma. |

## Salida completa de la ejecución

```text
== Verificador runtime de hardening del kernel v1.0 ==
Kernel : 7.0.14-opencode-hardened (x86_64)
Fecha  : mar 08 dic 2026 14:22:21 -03
Host   : e
Config : /boot/config-7.0.14-opencode-hardened
Log    : journalctl -k -b + /var/log/dmesg
Cmdline: BOOT_IMAGE=/boot/vmlinuz-7.0.14-opencode-hardened root=UUID=b0ed3da7-fe49-4a73-895b-19ac15ddf8fa ro quiet splash nvidia-drm.modeset=1

[SKIP] kaslr             sin 'Kernel Offset' en el log; no verificable sin privilegios (CONFIG_RANDOMIZE_BASE=y)
[PASS] nx                activo segun el log del kernel (journalctl -k -b + /var/log/dmesg)
[PASS] smep              flag 'smep' presente en /proc/cpuinfo
[PASS] smap              flag 'smap' presente en /proc/cpuinfo
[PASS] stack-protector   STACKPROTECTOR_STRONG=y STACKPROTECTOR=y (config estatica)
[PASS] aslr              randomize_va_space=2 (ASLR completo)
[PASS] dmesg-restrict    dmesg_restrict=1 (dmesg solo con privilegios)
[PASS] kptr-restrict     kptr_restrict=1 (ocultos sin CAP_SYSLOG)
[PASS] ptrace-scope      yama/ptrace_scope=1
[PASS] bpf-unpriv        unprivileged_bpf_disabled=2 (deshabilitado permanente)
[FAIL] lockdown          modo none (lockdown desactivado)
[PASS] cpu-mitigations   19 archivos: 10 no afectados, 9 mitigados, 0 vulnerables
[PASS] wx                [   10.672026] kernel: x86/mm: Checked W+X mappings: passed, no W+X pages found.
[FAIL] module-policy     modules_disabled=0 sig_enforce=N lockdown=none

== Informacion adicional (no puntuada) ==
LSMs: lockdown,capability,landlock,yama,apparmor,bpf,ima,evm
perf_event_paranoid: 2
Seccomp (este proceso): 0 | CONFIG_SECCOMP=y CONFIG_SECCOMP_FILTER=y
Slab: FREELIST_HARDENED=y FREELIST_RANDOM=y HARDENED_USERCOPY=y INIT_ON_ALLOC=y INIT_ON_FREE=y
SLUB debug (kmalloc-8): atributos poison/red_zone/sanity_checks presentes pero solo root (0400)
Modulos: sig_enforce=N modules_disabled=0 CONFIG_MODULE_SIG_FORCE=
Mitigaciones (detalle):
  gather_data_sampling:        Not affected
  ghostwrite:                  Not affected
  indirect_target_selection:   Not affected
  itlb_multihit:               KVM: Mitigation: Split huge pages
  l1tf:                        Mitigation: PTE Inversion; VMX: conditional cache flushes, SMT disabled
  mds:                         Mitigation: Clear CPU buffers; SMT disabled
  meltdown:                    Mitigation: PTI
  mmio_stale_data:             Mitigation: Clear CPU buffers; SMT disabled
  old_microcode:               Not affected
  reg_file_data_sampling:      Not affected
  retbleed:                    Not affected
  spec_rstack_overflow:        Not affected
  spec_store_bypass:           Mitigation: Speculative Store Bypass disabled via prctl
  spectre_v1:                  Mitigation: usercopy/swapgs barriers and __user pointer sanitization
  spectre_v2:                  Mitigation: Retpolines; IBPB: conditional; IBRS_FW; STIBP: disabled; RSB filling; PBRSB-eIBRS: Not affected; BHI: Not affected
  srbds:                       Not affected
  tsa:                         Not affected
  tsx_async_abort:             Mitigation: Clear CPU buffers; SMT disabled
  vmscape:                     Mitigation: IBPB before exit to userspace

Resumen: 11/13 PASS (SKIP: 1) (FAIL: 2) -- 14 checks
FAIL: lockdown module-policy
SKIP: kaslr
```

## Resultado

**11/13 PASS** (14 checks: 11 PASS, 2 FAIL, 1 SKIP).

- **FAIL `lockdown`:** `lockdown=none`. En un escritorio es lo habitual porque
  `integrity`/`confidentiality` rompen hibernación, kexec y algunos drivers
  (por ejemplo propietarios). En un servidor o equipo hardened convendría
  `lockdown=integrity` (o `confidentiality`).
- **FAIL `module-policy`:** `modules_disabled=0`, `sig_enforce=N` y lockdown
  inactivo: se pueden cargar módulos sin firma (el kernel queda tainted). Es el
  comportamiento normal en un escritorio con drivers de terceros, pero no es
  una política endurecida.
- **SKIP `kaslr`:** el log del boot actual accesible no contiene la línea
  `Kernel Offset`, `/proc/kallsyms` devuelve direcciones en cero por
  `kptr_restrict=1` y no hay otra interfaz sin privilegios que revele la base
  del kernel. `CONFIG_RANDOMIZE_BASE=y` solo prueba que la opción está
  compilada, no que se haya aplicado en este boot.

## Limitaciones

- **Evidencia estática vs. runtime.** `stack-protector` sale del config
  compilado: no demuestra qué funciones quedaron protegidas ni que el canario
  esté activo. Lo mismo vale para los flags de slab y módulos que se muestran
  como información adicional.
- **Flags de CPU vs. bits CR4.** `smep`/`smap`/`nx` en `/proc/cpuinfo` prueban que
  el CPU los soporta. El kernel x86_64 los habilita si están presentes, pero sin
  privilegios no se puede leer `CR4` para confirmarlo; solo NX tiene confirmación
  runtime en el log (`NX (Execute Disable) protection: active`).
- **KASLR y W^X dependen del log del kernel.** Con `dmesg_restrict=1` el script
  usa `journalctl -k -b` y `/var/log/dmesg`, este último solo si su mtime es
  posterior al `btime` de `/proc/stat` y contiene la misma versión de kernel
  (evita atribuir mensajes de boots viejos). En esta PC journald arrancó tarde y
  no tiene mensajes del boot, pero `/var/log/dmesg` sí corresponde al boot
  actual (mtime 21 s después de `btime`). Si ambos faltan, ambos checks dan
  `SKIP`. En una VM/initramfs con `dmesg_restrict=0` y `dmesg` legible, ambos se
  resuelven.
- **Sysctls del namespace actual.** En un contenedor, `/proc/sys/kernel/*`
  puede reflejar el namespace y no el host; correr el verificador en el host o
  en el initramfs de la VM para medir la máquina real.
- **Mitigaciones de CPU.** Los archivos de
  `/sys/devices/system/cpu/vulnerabilities/` resumen el estado por CPU. Un
  `Mitigation:` no garantiza rendimiento ni cobertura total frente a nuevas
  variantes; `Not affected` depende del modelo de CPU y microcódigo.
- **Slab.** Los flags de debug por caché (`poison`, `red_zone`,
  `sanity_checks`, `store_user`, `usersize`) existen en `/sys/kernel/slab/<cache>/`
  pero son `0400 root`: sin sudo solo se puede constatar que SLUB_DEBUG está
  compilado, no sus valores. `SLAB_FREELIST_HARDENED`, `SLAB_FREELIST_RANDOM`,
  `HARDENED_USERCOPY` e `INIT_ON_ALLOC/FREE` se informan desde el config.
- **Seccomp.** `/proc/self/status` muestra el estado del proceso que ejecuta el
  script (aquí `Seccomp: 0`), no una política global del kernel; por eso no se
  puntúa. Que `CONFIG_SECCOMP_FILTER=y` significa que la API está disponible.
- **Lockdown y módulos son decisiones de política.** El `FAIL` indica que no
  hay restricción activa, no que haya un bug. El script no intenta cargar
  módulos ni cambia nada para comprobarlo: es totalmente read-only.

## Interfaces investigadas

| Interfaz | Legible sin sudo | Uso en el verificador |
|----------|------------------|------------------------|
| `/sys/kernel/security/lockdown` | sí | modo de lockdown (`[none] integrity confidentiality`) |
| `/sys/kernel/security/lsm` | sí | lista de LSMs activos (AppArmor, Yama, IMA, EVM, BPF...) |
| `/sys/module/module/parameters/sig_enforce` | sí | política de firma de módulos |
| `/sys/module/*/parameters/*` | sí en general | `sig_enforce`; el resto es informativo |
| `/sys/kernel/slab/*/` | atributos de debug con `0400 root` | solo se constata su presencia; flags de hardening vía config |
| `/proc/sys/kernel/*` | sí | ASLR, dmesg_restrict, kptr_restrict, ptrace_scope, bpf |
| `/proc/cmdline` | sí | detecta `nokaslr` |
| `/sys/devices/system/cpu/vulnerabilities/*` | sí | mitigaciones de CPU |
| `/proc/self/status` | sí | estado de Seccomp del proceso (informativo) |
| `/proc/cpuinfo` | sí | flags `nx`, `smep`, `smap` |
| `dmesg` | **no** (`dmesg_restrict=1`) | se usa `journalctl -k -b` y `/var/log/dmesg` |
| `/var/log/dmesg`, `/var/log/kern.log` | sí (grupo `adm`) | evidencia de NX y W^X del boot actual |

`dmesg` está restringido en esta máquina (falla con `Operación no permitida`),
por eso el verificador nunca depende de él: usa `journalctl` si está disponible
y cae a `/var/log/dmesg` solo con atribución de boot. `kptr_restrict=1` oculta
las direcciones de `/proc/kallsyms`, que por eso tampoco sirven para verificar
KASLR.
