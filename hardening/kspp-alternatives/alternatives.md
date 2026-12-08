# Alternativas de control para las 20 recomendaciones KSPP "NO APLICAR"

Este documento parte de `hardening/kspp-subset/kspp-classification.md` (37
recomendaciones KSPP, de las cuales 20 quedaron **NO APLICAR**) y busca, para
cada una, un **control alternativo** que persiga el mismo objetivo de seguridad
sin eliminar la funcionalidad del escritorio (NVIDIA propietario por DKMS,
Chrome, Docker, discos montados, hibernación, hotplug y aplicaciones de 32 bits).

Fuentes leídas:

- `hardening/kspp-subset/kspp-classification.md`
- `config/config-7.0.14-hardened`
- `hardening/module-verify/module-baseline.md` (no existe
  `hardening/module-signing/`; este es el documento de firma de módulos que hay)
- Árbol fuente 7.0.14 para verificar los símbolos y los parámetros exactos:
  `arch/x86/Kconfig`, `security/Kconfig`, `security/Kconfig.hardening`,
  `security/lockdown/Kconfig`, `kernel/module/Kconfig`, `mm/Kconfig.debug`,
  `net/ipv4/Kconfig`, `fs/Kconfig.binfmt`, `kernel/power/Kconfig`,
  `Documentation/admin-guide/kernel-parameters.txt`,
  `Documentation/admin-guide/module-signing.rst`.

## Cómo leer la tabla

- **SI**: existe un control alternativo concreto que conserva la
  funcionalidad; puede requerir trabajo de política o de firma, pero no cambia
  el modelo de uso.
- **CON COSTO**: existe, pero exige un segundo kernel de depuración, un
  dispatcher propio, lock-down por boot param, u otro toolchain/rebuild
  completo. Se documenta el procedimiento y su precio.
- **NO**: no hay control alternativo independiente (subopción dependiente de
  otra que hoy no existe, o contradicción técnica).

## Resumen

| Resultado | Cantidad |
|---|---|
| SI | 8 |
| CON COSTO | 10 |
| NO | 2 |
| **Total** | **20** |

Los 8 con alternativa directa: `MODULE_SIG_FORCE`, `UBSAN_TRAP`,
`BINFMT_MISC`, `INET_DIAG`, `HIBERNATION`, `COMPAT`, `IA32_EMULATION` y
`MODIFY_LDT_SYSCALL`.

## Tabla de las 20

| # | CONFIG (fila original) | Objetivo de seguridad | ¿Alternativa? | Alternativa concreta | Qué se gana / qué se pierde | Por qué no hay alternativa o por qué no es gratis |
|---|---|---|---|---|---|---|
| 1 | `DEBUG_VIRTUAL` (2) | Detectar conversiones `virt_to_phys`/`phys_to_virt` inválidas en drivers | CON COSTO | Kernel de depuración **aparte** (VM): `DEBUG_VIRTUAL=y`, `DEBUG_SG=y`, `DEBUG_NOTIFIERS=y`, `PAGE_TABLE_CHECK=y`, `PAGE_TABLE_CHECK_ENFORCED=y`, KASAN; arrancarlo con el harness `hardening/vm-boot-test` | Se conserva la detección para pruebas; producción no paga el overhead | No es un control de producción: es instrumentación. El costo es un segundo build y probar en VM, no en el hardware real |
| 2 | `STATIC_USERMODEHELPER` (3) | Impedir que un atacante redirija `call_usermodehelper` (p. ej. `modprobe_path`) a un binario propio | CON COSTO | Nivel 1: `FW_LOADER_USER_HELPER=n`, `UEVENT_HELPER=n` (el path ya está vacío) y `kernel.modprobe=/sbin/modprobe` fijo. Nivel 2: `STATIC_USERMODEHELPER=y` + `STATIC_USERMODEHELPER_PATH="/usr/local/sbin/usermode-helper"` con un dispatcher auditado que permita solo `modprobe` y `request-key` | Nivel 1 elimina las rutas de firmware/uevent sin perder autoload. Nivel 2 fija el path de todos los helpers | El dispatcher es código privilegiado nuevo que hay que escribir y auditar; una ruta olvidada rompe firmware o `request-key`. `STATIC_USERMODEHELPER_PATH=""` desactiva **todos** los helpers |
| 3 | `LOCK_DOWN_KERNEL_FORCE_CONFIDENTIALITY` (4) | Bloquear modificación/lectura del kernel desde userland (kexec, `/dev/mem`, MSR, perf, debugfs, BPF, kprobes) | CON COSTO | Mantener `LOCK_DOWN_KERNEL_FORCE_NONE` y activar `lockdown=integrity` o `lockdown=confidentiality` en el bootloader (o `/sys/kernel/security/lockdown`) solo cuando se necesite; sumar `kptr_restrict=2`, `perf_event_paranoid=3`, `kexec_load_disabled=1`, `DEVMEM=n` y `PROC_KCORE=n` (ya APLICAR) | Se conserva la capacidad, activable por equipo/sesión; no se pierde hibernación salvo mientras lockdown esté activo | No queda forzado: quien controle el bootloader lo desactiva. Solo es una protección real con Secure Boot y kernel firmado. `lockdown=integrity` también bloquea hibernación (`LOCKDOWN_HIBERNATION` está antes de `INTEGRITY_MAX`) |
| 4 | `DEBUG_SG` (5) | Detectar scatterlists mal inicializadas/corruptas | CON COSTO | Igual que el 1: kernel de depuración en VM con `DEBUG_SG=y` | Detección disponible en pruebas | Instrumentación con overhead de I/O; no protege en producción |
| 5 | `DEBUG_NOTIFIERS` (6) | Detectar cadenas de notificadores corruptas | CON COSTO | Igual que el 1: kernel de depuración en VM con `DEBUG_NOTIFIERS=y` | Detección disponible en pruebas | Instrumentación de desarrollo, no mitigación de producción |
| 6 | `RANDSTRUCT_FULL` (8) | Dificultar exploits que dependen de layouts de structs conocidos | CON COSTO | Parcial ya activo: `RANDOM_KMALLOC_CACHES=y`, `SLAB_BUCKETS=y`, `SLAB_FREELIST_RANDOM/HARDENED=y`, `INIT_ON_ALLOC/FREE=y`, `ZERO_CALL_USED_REGS=y`; sumar `SLAB_MERGE_DEFAULT=n` (APLICAR). Completo: `GCC_PLUGINS=y` + `GCC_PLUGIN_RANDSTRUCT=y` + `RANDSTRUCT_FULL=y` (o `RANDSTRUCT_PERFORMANCE=y`), rebuild total y DKMS con el mismo plugin+seed | Aleatorización real de layouts, manteniendo módulos si se recompilan con el mismo seed | Rebuild completo, impacto de rendimiento/memoria, herramientas forenses inservibles. DKMS necesita el plugin `.so` y `scripts/basic/randstruct.seed`; si los headers instalados no los traen, NVIDIA no compila |
| 7 | `MODULE_SIG_FORCE` (10) | Que solo se carguen módulos firmados por una clave confiable | SI | Firmar **todos** los módulos (incluidos NVIDIA/DKMS) con una clave persistente (`CONFIG_MODULE_SIG_KEY` propio) o MOK; después `module.sig_enforce=1` en el bootloader (equivalente reversible a `MODULE_SIG_FORCE=y`). `CONFIG_MODULE_SIG_ALL=y` ya está; la línea base muestra 131/131 sin firma, así que primero hay que arreglar la firma. `IMA_APPRAISE_MODSIG=y` permite exigirlo también por política IMA | Restricción real sin perder DKMS/NVIDIA | Hay que firmar en cada rebuild y custodiar la clave. Si la clave privada vive en la máquina, un root comprometido puede firmar igual. Si se pierde, los módulos no cargan |
| 8 | `UBSAN_TRAP` (12) | Convertir comportamiento indefinido en un fallo seguro (no explotable) | SI | Producción: mantener `UBSAN=y` (warn) + `BUG_ON_DATA_CORRUPTION=y` (ya está) y usar `panic_on_warn=1` solo en sesiones de prueba; `FORTIFY_SOURCE`, `HARDENED_USERCOPY`, `STACKPROTECTOR_STRONG` ya activos. Kernel de CI/VM con `UBSAN_TRAP=y` y `UBSAN_ENUM=n` | La mayor parte de la detección sin convertir un bug de driver en caída del escritorio | En producción un UB detectado solo se registra: no detiene el ataque |
| 9 | `PAGE_TABLE_CHECK` (16) | Detectar corrupción o doble mapeo de page tables | CON COSTO | Producción ya tiene `STRICT_KERNEL_RWX=y`, `STRICT_MODULE_RWX=y`, `DEBUG_WX=y`. Para detección: compilar `PAGE_TABLE_CHECK=y` con `PAGE_TABLE_CHECK_ENFORCED=n` y activar solo con `page_table_check=on` en pruebas, o mejor en el kernel de VM | La opción existe y se puede encender a demanda sin dejarla forzada | Consume memoria para `page_ext` y tiene overhead cuando se activa; es detección, no protección |
| 10 | `PAGE_TABLE_CHECK_ENFORCED` (17) | Forzar el chequeo anterior por defecto | CON COSTO | Dejar `PAGE_TABLE_CHECK_ENFORCED=n` y usar `page_table_check=on` manualmente en el kernel de prueba (o en VM) | Se evita el costo permanente y se conserva la capacidad | Dependiente del 9; sin `PAGE_TABLE_CHECK` no existe |
| 11 | `CFI_CLANG` (18) | CFI de forward-edge: limitar destinos de llamadas indirectas | CON COSTO | Hoy con GCC: `X86_KERNEL_IBT=y` (CET/ENDBR, requiere toolchain con `-fcf-protection` y objtool); `X86_USER_SHADOW_STACK=y` ya está; `RETPOLINE`, `STACKPROTECTOR_STRONG`, `FORTIFY_SOURCE`. Completo: `make LLVM=1`, `CFI=y`, `CFI_PERMISSIVE=n`, rebuild total y DKMS con clang/kCFI | IBT da integridad de flujo de control de hardware sin cambiar de compilador; kCFI completo con Clang | IBT es más débil que kCFI (no valida tipos). CFI con Clang implica otro toolchain, rebuild completo y NVIDIA no está garantizado |
| 12 | `CFI_PERMISSIVE` (19) | Si hay CFI, que una violación sea fatal y no un warning | NO | No aplica hoy: sin `CFI` el símbolo no existe. Si algún día se habilita CFI, el valor correcto es `n` | — | Subopción dependiente; no hay control independiente que aplicar. No debe ponerse en `y` |
| 13 | `CFI_AUTO_DEFAULT` (22) | Subopción de CFI dependiente del toolchain | NO | No aplica hoy: sin CFI no existe | — | Subopción dependiente; no hay nada que cambiar por separado |
| 14 | `BINFMT_MISC` (25) | Evitar el registro de intérpretes arbitrarios (persistencia, escapes de contenedor) | SI | Mantener `=m` y cargarlo solo cuando se use; registrar los intérpretes necesarios al arranque con `systemd-binfmt` (`/usr/lib/binfmt.d/*.conf`); restringir escrituras ad-hoc a `/proc/sys/fs/binfmt_misc/register` con AppArmor; no montar binfmt_misc en contenedores no confiables (o montarlo ro). Para Docker+qemu, pre-registrar en el host | Se conservan qemu-user, Wine, mono y Docker multiarquitectura | Si Docker necesita registrar un handler nuevo en caliente, la política lo bloquea; hay que pre-registrarlo |
| 15 | `INET_DIAG` (26) | Reducir fuga de información de sockets y la capacidad de destruirlos | SI | Mantener `INET_DIAG=m` y poner `INET_DIAG_DESTROY=n` (hoy `y`): `ss` sigue funcionando y `ss -K` deja de poder cerrar sockets. Opcional: restringir `ss`/netlink a admin con AppArmor o seccomp | Se conservan `ss`, netstat y monitorización | Se pierde `ss --kill` y herramientas que cierran conexiones ajenas |
| 16 | `HIBERNATION` (29) | Evitar que una imagen de hibernación legible o manipulada comprometa el sistema | SI | Mantener `HIBERNATION=y` y usar swap cifrada LUKS con `resume=` (`DM_CRYPT=m` ya está) para que la imagen se escriba cifrada; o `nohibernate`/`hibernate=no` por boot param cuando no se use (reversible); o s2idle en lugar de suspend-to-disk | Hibernación disponible y protegida en reposo | Sin swap cifrada la imagen queda en claro en el disco. Con lockdown activo, la hibernación no funciona de todas formas |
| 17 | `COMPAT` (30) | Reducir la superficie de la ABI de 32 bits | SI | `COMPAT` no se puede quitar mientras `IA32_EMULATION` esté (`def_bool y` condicionado a `IA32_EMULATION` o `X86_X32_ABI`). Usar `ia32_emulation=0` en el bootloader por defecto y `=1` cuando se necesite, o `IA32_EMULATION_DEFAULT_DISABLED=y`; para servicios que no necesitan 32 bits, `SystemCallArchitectures=native` en systemd | La superficie 32-bit queda apagada por defecto y disponible al reiniciar con el parámetro | Steam/Proton, Wine y apps de 32 bits no funcionan hasta reiniciar con `ia32_emulation=1` |
| 18 | `IA32_EMULATION` (31) | Poder ejecutar binarios x86-32 | SI | `IA32_EMULATION_DEFAULT_DISABLED=y` (se compila igual) + `ia32_emulation=1` cuando se necesiten apps de 32 bits; alternativa sin recompilar: `ia32_emulation=0` en el bootloader | Se conserva el soporte compilado y se apaga por defecto | Hay que reiniciar para alternar; no hay conmutación por proceso salvo seccomp (`SystemCallArchitectures=native`) |
| 19 | `MODIFY_LDT_SYSCALL` (32) | Quitar la superficie de `modify_ldt` (segmentos de 16 bits) | SI | Mantener `=y` y filtrar con seccomp: por defecto `SystemCallFilter=~modify_ldt` + `SystemCallErrorNumber=EPERM`; permitirlo solo en perfiles de Wine, DOSBox o dosemu. Para apps de escritorio, un wrapper `systemd-run --user -p 'SystemCallFilter=~modify_ldt' <app>` o un perfil bwrap | Wine/DOSBox siguen funcionando; el resto de procesos no puede usar la syscall | Apps que usan `modify_ldt` sin ser Wine/DOSBox fallan con `EPERM`; hay que mantener la lista de excepciones |
| 20 | `MODULES` (34) | Impedir la carga de módulos maliciosos | CON COSTO | No `MODULES=n` (contradice NVIDIA/DKMS). En su lugar: firmar todos los módulos + `module.sig_enforce=1`, y/o `kernel.modules_disabled=1` tarde en el arranque (después de udev y NVIDIA) si se acepta perder hotplug y recarga, más blacklist de módulos no usados y `modprobe` allowlist; `lockdown=integrity` como complemento | Se bloquea la carga no firmada sin perder el hardware ya soportado | Con `modules_disabled` se rompe hotplug USB/Bluetooth, impresoras, VPN nueva y la recarga de NVIDIA tras un reinicio de X; sin firmas, no hay control real |

## Detalle por bloques

### A. Módulos y cadena de firmas (`MODULES`, `MODULE_SIG_FORCE`)

La recomendación `MODULES=n` es la única que es una **contradicción técnica**
directa con este escritorio: sin módulos no hay `nvidia.ko` (DKMS), ni Wi-Fi,
Bluetooth, audio, USB, filesystems o Docker. `MODULES=y` no es negociable; lo
que sí se puede hacer es cerrar la cadena de carga:

1. Elegir una clave persistente (no la autogenerada de `certs/signing_key.pem`
   de cada árbol):

   ```bash
   # una sola vez, fuera de la máquina si es posible
   openssl req -new -nodes -utf8 -sha512 -days 3650 -batch -x509 \
     -config certs/x509.genkey -outform PEM \
     -out kernel-signing.pem -keyout kernel-signing.pem
   ```

   Y en la config del kernel:

   ```text
   CONFIG_MODULE_SIG_KEY="/ruta/a/kernel-signing.pem"
   CONFIG_MODULE_SIG_ALL=y
   CONFIG_MODULE_SIG_SHA512=y
   ```

2. Instalar el kernel y verificar que los módulos in-tree salen firmados:

   ```bash
   modinfo -F sig_id /lib/modules/$(uname -r)/kernel/.../foo.ko   # debe dar PKCS#7
   ```

   La línea base actual (`hardening/module-verify/module-baseline.md`) muestra
   131/131 módulos cargados sin firma y taint `E`, aunque `MODULE_SIG_ALL=y`
   está en la config. Eso hay que corregirlo antes de exigir firmas.

3. Firmar los módulos de DKMS (NVIDIA, VirtualBox...) con la misma clave.
   Plantilla en `policies/dkms-signing.conf`.

4. Exigir firmas de forma **reversible** primero:

   ```text
   module.sig_enforce=1        # bootloader; equivale a MODULE_SIG_FORCE=y
   ```

   Y pasar a `CONFIG_MODULE_SIG_FORCE=y` solo cuando todo el ecosistema esté
   firmado y probado. `MODULE_SIG_FORCE` y el parámetro de arranque hacen lo
   mismo: el parámetro permite volver atrás sin recompilar.

5. Alternativa (o complemento) para equipos de hardware fijo:
   `kernel.modules_disabled=1` en una unidad systemd tardía. La propia línea
   base recomienda **no** hacerlo por defecto en este equipo por hotplug y
   NVIDIA; es un candado de una sola vía hasta reiniciar.

### B. 32 bits (`COMPAT`, `IA32_EMULATION`, `MODIFY_LDT_SYSCALL`)

El kernel 7.0.14 trae `IA32_EMULATION_DEFAULT_DISABLED` y el parámetro
`ia32_emulation=<bool>` (documentado en
`Documentation/admin-guide/kernel-parameters.txt`): la funcionalidad se compila
pero queda apagada por defecto, y se enciende al arrancar. `COMPAT` se
selecciona automáticamente con `IA32_EMULATION`, así que no se puede quitar
`COMPAT` y dejar `IA32_EMULATION`.

Para `modify_ldt` no hay parámetro de arranque ni sysctl: la única alternativa
real es seccomp por proceso (systemd o un sandbox tipo bwrap), dejando la
excepción para Wine/DOSBox.

### C. Hibernación y lockdown (`HIBERNATION`, `LOCK_DOWN_KERNEL_FORCE_CONFIDENTIALITY`)

- `nohibernate` (o `hibernate=no`) desactiva la hibernación en runtime sin
  recompilar. Es la forma de reducir la superficie cuando no se usa.
- Si se usa, la imagen se escribe en swap: **swap cifrada con LUKS** es la
  mitigación real (confidencialidad e integridad frente a manipulación
  offline). `CONFIG_DM_CRYPT=m` ya está.
- Lockdown y hibernación son incompatibles: `hibernation_available()` llama a
  `security_locked_down(LOCKDOWN_HIBERNATION)`, y ese motivo está en el rango
  de integridad. `lockdown=integrity` y `lockdown=confidentiality` bloquean
  ambas la hibernación.
- El lockdown por boot param no queda forzado. Para que sea una protección y
  no una comodidad, el bootloader y el kernel deben estar firmados (Secure
  Boot), si no un atacante con acceso físico lo quita.

### D. User-mode helper (`STATIC_USERMODEHELPER`)

En esta config el firmware ya se carga directo desde `/lib/firmware`
(`FW_LOADER_USER_HELPER_FALLBACK` no está), `UEVENT_HELPER_PATH` está vacío y
`FW_LOADER_USER_HELPER` sigue activo solo como fallback de sysfs. Por eso:

- Desactivar `FW_LOADER_USER_HELPER` y `UEVENT_HELPER` es barato y elimina dos
  rutas de `call_usermodehelper` sin tocar la carga normal de firmware.
- El resto de helpers (autoload de módulos, `request-key`) siguen. Para
  cubrirlos hace falta `STATIC_USERMODEHELPER=y` con un dispatcher propio
  (la alternativa que el propio Kconfig describe) o desactivar el autoload.

### E. Binfmt e INET_DIAG (`BINFMT_MISC`, `INET_DIAG`)

- `binfmt_misc` es un módulo: si no se carga, no hay superficie. El riesgo real
  aparece cuando se registra un intérprete: registro ad-hoc como root o una
  instancia montada en un user namespace. Alternativas: pre-registrar con
  `systemd-binfmt`, restringir `/proc/sys/fs/binfmt_misc/register` con
  AppArmor y no montarlo en contenedores no confiables.
- `INET_DIAG` alimenta `ss`. La parte peligrosa es `INET_DIAG_DESTROY`
  (`SOCK_DESTROY`, `ss -K`): desactivarla conserva la herramienta y quita la
  capacidad de cerrar sockets ajenos. El módulo se carga solo cuando `ss` lo
  usa.

### F. UBSAN y opciones de depuración (`UBSAN_TRAP`, `DEBUG_*`, `PAGE_TABLE_CHECK*`)

`UBSAN_TRAP` convierte un aviso en un trap/panic. En producción se cambia por
`BUG_ON_DATA_CORRUPTION` (ya activo) y `panic_on_warn=1` solo durante pruebas.
El kernel de depuración es el lugar para `UBSAN_TRAP`, `DEBUG_VIRTUAL`,
`DEBUG_SG`, `DEBUG_NOTIFIERS` y `PAGE_TABLE_CHECK` (ver
`policies/debug-kernel.fragment`).

### G. Toolchain (`CFI_CLANG`, `CFI_PERMISSIVE`, `CFI_AUTO_DEFAULT`, `RANDSTRUCT_FULL`)

En 7.0.14 el símbolo nuevo es `CONFIG_CFI` (kCFI genérico); `CFI_CLANG` quedó
como opción transicional. `CONFIG_CFI` depende de `ARCH_SUPPORTS_CFI` y de que
el compilador acepte `-fsanitize=kcfi`. Con GCC 13.3 no está disponible; con
Clang sí. `CFI_PERMISSIVE` y `CFI_AUTO_DEFAULT` son subopciones: no hay nada que
aplicar si no hay CFI, y si se habilita, `CFI_PERMISSIVE=n`.

`RANDSTRUCT_FULL` se puede con GCC vía plugin (`GCC_PLUGIN_RANDSTRUCT`) o con
Clang (`CC_HAS_RANDSTRUCT`). `RANDSTRUCT_PERFORMANCE` solo existe con el plugin
GCC. El seed se guarda en `scripts/basic/randstruct.seed` (el Makefile usa
`randstruct.seed`; el texto de Kconfig lo llama `randomize.seed`) y **no debe
borrarse**: los módulos externos lo necesitan.

## Procedimientos de toolchain (documentados, NO ejecutados)

### RANDSTRUCT con plugin GCC

```bash
# Requisitos: misma versión de GCC que el kernel (13.3) + plugin headers.
# Debian/Ubuntu: sudo apt install gcc-13-plugin-dev
cd /ruta/linux-7.0.14

scripts/config --enable  GCC_PLUGINS
scripts/config --enable  GCC_PLUGIN_RANDSTRUCT
scripts/config --disable RANDSTRUCT_NONE
scripts/config --enable  RANDSTRUCT_FULL          # o RANDSTRUCT_PERFORMANCE
make olddefconfig

# Verificar que el plugin se construyó y que hay seed:
ls scripts/gcc-plugins/randomize_layout_plugin.so
cat scripts/basic/randstruct.seed

make -j"$(nproc)"
make modules_install
make install

# DKMS/NVIDIA: el árbol instalado debe incluir el plugin .so y el seed, y DKMS
# debe compilar con el mismo CC y flags. Si el paquete de headers no los trae,
# hay que copiarlos o compilar NVIDIA a mano contra el árbol completo.
sudo dkms autoinstall
modinfo -F vermagic nvidia   # comprobar que coincide con el kernel
```

**Costo**: rebuild completo (el plugin añade tiempo de compilación), más
memoria y algo de rendimiento en runtime, herramientas forenses inservibles, y
NVIDIA solo funciona si DKMS ve el plugin y el seed. Si se borra el árbol o se
hace `make mrproper`, el seed cambia y los módulos viejos dejan de ser
compatibles.

### CFI con Clang

```bash
# Requisitos: clang/lld recientes con soporte -fsanitize=kcfi, llvm,
# y los headers de módulos. Verificar: clang --version && clang -fsanitize=kcfi -x c /dev/null
cd /ruta/linux-7.0.14

scripts/config --enable  CFI
scripts/config --disable CFI_PERMISSIVE
# Opcional si hay Rust o módulos con enteros: CFI_ICALL_NORMALIZE_INTEGERS
make LLVM=1 olddefconfig
make LLVM=1 -j"$(nproc)"
make LLVM=1 modules_install
make LLVM=1 install

# NVIDIA/DKMS debe compilarse con LLVM=1 y kCFI. No está garantizado:
# los módulos propietarios no están instrumentados como el kernel y las
# llamadas indirectas entre módulo y kernel pueden fallar.
sudo dkms autoinstall
```

**Costo**: toolchain completo Clang/LLD, rebuild total, y alta probabilidad de
que NVIDIA no cargue o falle. Probar siempre en la VM
(`hardening/vm-boot-test/`) antes de tocar el kernel de uso diario. Con GCC se
puede obtener una mejora parcial con `X86_KERNEL_IBT=y` (hardware CET), que no
es CFI pero endurece el forward-edge sin cambiar de compilador.

## Archivos de política

- `policies/dkms-signing.conf`: plantilla de firma de módulos DKMS.
- `policies/apparmor-binfmt-misc`: reglas AppArmor para restringir el registro
  de intérpretes binfmt.
- `policies/systemd-seccomp-modify-ldt.conf`: drop-in systemd para denegar
  `modify_ldt` por defecto.
- `policies/systemd-seccomp-32bit.conf`: drop-in `SystemCallArchitectures=native`.
- `policies/sysctl-lockdown-lite.conf`: sysctls que aproximan lockdown sin
  forzarlo.
- `policies/debug-kernel.fragment`: config SOLO para el kernel de depuración en
  VM.
- `apply-alternatives.sh`: cambios `scripts/config` del conjunto seguro
  (dry-run por defecto).

## Contradicciones técnicas que no se pueden resolver

- `MODULES=n` vs. cargar `nvidia.ko` (DKMS) y drivers de la distro: sin
  módulos no hay GPU propietaria ni hardware moderno. La alternativa es firmar
  y restringir, no eliminar.
- `COMPAT=n` vs. `IA32_EMULATION=y`: `COMPAT` es `def_bool y` si hay emulación
  32-bit. Se puede apagar la emulación por defecto (`ia32_emulation=0`), no
  tener `COMPAT` sin perder IA32.
- `STATIC_USERMODEHELPER_PATH=""` vs. firmware/autoload: con path vacío **todos**
  los helpers fallan. Si se quiere el pinning sin romperlo, hace falta un
  dispatcher.
- `LOCK_DOWN_KERNEL_FORCE_CONFIDENTIALITY` vs. `HIBERNATION`: el motivo de
  lockdown de hibernación está en el rango de integridad, así que cualquier
  lockdown la bloquea.

## Confianza

- **Alta** para las alternativas respaldadas por símbolos que existen en esta
  config y en el árbol 7.0.14: `IA32_EMULATION_DEFAULT_DISABLED`,
  `ia32_emulation=`, `INET_DIAG_DESTROY`, `FW_LOADER_USER_HELPER`,
  `page_table_check=on`, `module.sig_enforce`, `lockdown=`, `nohibernate`.
- **Media** para la cadena de firma con DKMS/MOK: depende de la versión de DKMS,
  de la distro y de que el keyring del kernel acepte la clave; hay que
  verificarlo con `modinfo -F sig_id` y el taint.
- **Media** para CFI/RANDSTRUCT con toolchain alternativo: el procedimiento es
  correcto pero NVIDIA no está garantizado y el costo es un rebuild completo.
