# Clasificación del subconjunto KSPP

Análisis de las **37 recomendaciones del perfil KSPP** marcadas como `FAIL` por
`kernel-hardening-checker` sobre `config/config-7.0.14-hardened`
(fuente: `tests/kconfig-hardened-check-output.txt`, kernel 7.0.14, x86_64, GCC 13.3).

Contexto de uso: **escritorio Debian/Ubuntu** con GPU NVIDIA propietaria (DKMS),
Chrome, Docker, montaje de discos, hibernación, hotplug y apps de 32 bits.

## Criterio de clasificación

- **APLICAR**: mitigación real, sin pérdida de funcionalidad del escritorio.
- **EVALUAR**: no rompe por sí sola, pero tiene un coste de rendimiento o elimina
  una capacidad que el usuario debe decidir; conviene probarla antes de fijarla.
- **NO APLICAR**: rompe hardware/software del escritorio, es instrumentación de
  depuración (no protección de producción) o requiere otro toolchain.

## Resumen

| Clasificación | Cantidad |
|---|---|
| APLICAR | 10 |
| EVALUAR | 7 |
| NO APLICAR | 20 |
| **Total** | **37** |

## Tabla detallada

| # | CONFIG | Actual | KSPP | Clasificación | Justificación técnica |
|---|---|---|---|---|---|
| 1 | `CONFIG_SLAB_MERGE_DEFAULT` | y | n | **APLICAR** | Evita fusionar cachés slab de tamaño/flags parecidos, lo que dificulta ataques *cross-cache* (un objeto liberado no se reutiliza como otro tipo). Coste: más cachés y algo más de memoria. No afecta a NVIDIA, Chrome ni Docker; `SLAB_BUCKETS=y` ya mitiga parcialmente y esto lo complementa. |
| 2 | `CONFIG_DEBUG_VIRTUAL` | not set | y | **NO APLICAR** | Opción de depuración: valida cada conversión `virt_to_phys`/`phys_to_virt`. Añade sobrecosto en rutas calientes y puede disparar warnings con firmware/drivers que usan direcciones no estándar. No protege contra ataques; es para desarrolladores del kernel. |
| 3 | `CONFIG_STATIC_USERMODEHELPER` | not set | y | **NO APLICAR** | Con `STATIC_USERMODEHELPER_PATH=""` desactiva *todos* los `call_usermodehelper`: carga de firmware (Wi-Fi, Bluetooth, GPU), autoload de módulos (`modprobe`), hotplug y helpers de drivers. Rompe NVIDIA, Wi-Fi y periféricos. Solo tendría sentido con un dispatcher propio auditado, lo que es otro proyecto. |
| 4 | `CONFIG_LOCK_DOWN_KERNEL_FORCE_CONFIDENTIALITY` | not set | y | **NO APLICAR** | Fuerza lockdown en cada arranque sin poder desactivarlo: bloquea kexec, `/dev/mem`, `/dev/port`, configuración PCI por sysfs, perf sobre el kernel y debugfs, y el LSM prohíbe la hibernación. Rompe suspensión a disco, herramientas de GPU/overclocking y depuración. El LSM ya está compilado: puede activarse con `lockdown=confidentiality` cuando se quiera. |
| 5 | `CONFIG_DEBUG_SG` | not set | y | **NO APLICAR** | Depuración de scatterlists (verifica las listas `sg`). Sobrecosto en I/O de bloque/red y solo valor para quien desarrolla drivers; no es una mitigación de seguridad. |
| 6 | `CONFIG_DEBUG_NOTIFIERS` | not set | y | **NO APLICAR** | Valida las cadenas de notificadores. Es instrumentación de depuración con sobrecosto en rutas de eventos, pensada para desarrollo, no para un kernel de producción. |
| 7 | `CONFIG_KFENCE_SAMPLE_INTERVAL` | 0 | 100 | **APLICAR** | KFENCE ya está compilado (`=y`) pero desactivado con 0. Con 100 ms muestrea asignaciones y detecta use-after-free/desbordes de heap con sobrecosto bajo (está diseñado para producción). Usa un pool de unos pocos MB y puede desactivarse en runtime con `kfence.sample_interval=0`. |
| 8 | `CONFIG_RANDSTRUCT_FULL` | no existe (`RANDSTRUCT_NONE=y`) | y | **NO APLICAR** | Requiere `CONFIG_RANDSTRUCT` y plugins de GCC/Clang; aleatoriza los layouts de structs de todo el kernel. Los módulos fuera del árbol (NVIDIA por DKMS) tendrían que recompilarse con el mismo plugin y semilla: un desajuste de layout provoca corrupción de memoria. Además tiene sobrecosto de rendimiento y este build es GCC sin plugins. |
| 9 | `CONFIG_GCC_PLUGIN_LATENT_ENTROPY` | no existe | y | **EVALUAR** | Aporta entropía en el arranque desde cálculos que inserta el compilador. No rompe nada, pero exige habilitar `GCC_PLUGINS` (hoy no está) y complica el build; el beneficio es modesto. Evaluar solo si se decide adoptar plugins GCC. |
| 10 | `CONFIG_MODULE_SIG_FORCE` | not set | y | **NO APLICAR** | Exige firma válida con la clave de este kernel para todos los módulos. Los módulos DKMS de NVIDIA (y VirtualBox, VMware, etc.) no están firmados con esa clave: no cargarían, y la clave cambia en cada compilación. Rompe el escritorio con GPU propietaria salvo que se firme todo el ecosistema de módulos y MOK. |
| 11 | `CONFIG_EFI_DISABLE_PCI_DMA` | not set | y | **EVALUAR** | Hace que el stub EFI desactive el DMA PCI en el handover, reduciendo la ventana en la que el firmware puede hacer DMA antes de que el kernel/IOMMU tome el control. En algunas placas puede afectar a la salida de vídeo o a dispositivos configurados por firmware; hay que probar el arranque en el hardware real antes de fijarlo. |
| 12 | `CONFIG_UBSAN_TRAP` | not set | y | **NO APLICAR** | Convierte en trap/panic cualquier comportamiento indefinido detectado. En un escritorio, un bug de un driver se transforma en caída del sistema; además el check exige `UBSAN_ENUM=n` (hoy `=y`) y añade tamaño/overhead. Es una herramienta de fuzzing/CI, no del kernel de uso diario. |
| 13 | `CONFIG_KSTACK_ERASE` | no existe (`HAVE_ARCH_KSTACK_ERASE=y`) | y | **APLICAR** | Borra la pila del kernel al volver a userland, limitando fugas de datos entre llamadas. La arquitectura lo soporta; el símbolo no aparece en la config actual, así que tras activarlo hay que ejecutar `make olddefconfig` para resolver dependencias. Impacto de rendimiento bajo y no rompe drivers. |
| 14 | `CONFIG_KSTACK_ERASE_METRICS` | not set | n | **APLICAR** | (Dependiente de 13) Métricas de depuración de KSTACK_ERASE; deben quedar desactivadas en producción. El FAIL actual es solo porque el padre no está activo. |
| 15 | `CONFIG_KSTACK_ERASE_RUNTIME_DISABLE` | not set | n | **APLICAR** | (Dependiente de 13) Mantener `n` impide desactivar la mitigación en runtime, de modo que no pueda eludirse desde el arranque. |
| 16 | `CONFIG_PAGE_TABLE_CHECK` | not set | y | **NO APLICAR** | Comprueba transiciones de page tables. Es una opción de depuración con sobrecosto apreciable en gestión de memoria; no aporta protección real en un escritorio y puede generar warnings/panics con drivers que manipulan mapeos. |
| 17 | `CONFIG_PAGE_TABLE_CHECK_ENFORCED` | no existe | y | **NO APLICAR** | (Dependiente de 16) Fuerza el chequeo y convierte la corrupción detectada en fallo. Mismo razonamiento: instrumentación de depuración, no producción de escritorio. |
| 18 | `CONFIG_CFI_CLANG` | no existe | y | **NO APLICAR** | CFI exige compilar con Clang + LTO; este kernel es GCC (`CONFIG_CC_IS_GCC=y`). Habría que cambiar de toolchain, y además los módulos fuera del árbol (NVIDIA) no están instrumentados con CFI: incompatibilidad o caídas. No es aplicable a este build. |
| 19 | `CONFIG_CFI_PERMISSIVE` | no existe | n | **NO APLICAR** | Dependiente de `CFI_CLANG`; sin CFI no existe. Si algún día se habilita CFI, debe ir en modo estricto, pero hoy no aplica. |
| 20 | `CONFIG_IOMMU_DEFAULT_DMA_STRICT` | not set | y | **EVALUAR** | Modo estricto de IOMMU: invalida/flushea en cada map/unmap, minimizando la ventana de DMA malicioso pero con pérdida de rendimiento en GPU, NVMe y USB. No rompe el escritorio; se puede probar sin recompilar con `iommu.strict=1` y medir. |
| 21 | `CONFIG_IOMMU_DEFAULT_DMA_LAZY` | y | n | **EVALUAR** | Cara opuesta de la fila 20: `lazy` agrupa invalidaciones (mejor rendimiento, ventana DMA mayor). Cambiar a estricto implica desactivarla; misma decisión de coste/beneficio, a validar en el hardware. |
| 22 | `CONFIG_CFI_AUTO_DEFAULT` | no existe | n | **NO APLICAR** | Solo existe cuando CFI está disponible (Clang). Ausente en este build GCC; no hay nada que cambiar. |
| 23 | `CONFIG_SECURITY_SELINUX_BOOTPARAM` | y | n | **APLICAR** | Permite desactivar SELinux con `selinux=0`. En Ubuntu el LSM activo es AppArmor (`CONFIG_LSM` no incluye `selinux`), así que quitarlo no rompe nada y evita que se desactive la política desde el arranque. Caveat: si algún día se activa SELinux se pierde la vía de escape. |
| 24 | `CONFIG_SECURITY_SELINUX_DEVELOP` | y | n | **APLICAR** | Permite desactivar SELinux en runtime y arrancar en permissive si falla la política. Mismo contexto: SELinux no está activo en este escritorio; `n` elimina una vía para saltarse la política. Caveat de recuperación si se habilita SELinux. |
| 25 | `CONFIG_BINFMT_MISC` | m | n | **NO APLICAR** | Es el registro de intérpretes: qemu-user para contenedores multiarquitectura, systemd-binfmt, Wine/mono, etc. Rompe Docker con imágenes arm64/armv7 vía qemu y asociaciones de ejecutables. Al ser módulo solo se carga si se usa, así que su superficie real ya es baja. |
| 26 | `CONFIG_INET_DIAG` | m | n | **NO APLICAR** | Proporciona los datos de `ss`/sock_diag (sockets TCP/UDP/unix). Rompe `ss`, el `netstat` moderno y herramientas de monitorización/contenedores. Al ser módulo solo se carga cuando una herramienta lo pide. |
| 27 | `CONFIG_KEXEC` | y | n | **EVALUAR** | Deshabilitarlo impide cargar otro kernel desde el kernel en ejecución (kexec, kdump, reinicio rápido). No afecta al uso normal del escritorio, pero elimina kdump para depurar crashes y el arranque rápido. Si no se usan, aplicarlo reduce superficie; es decisión del usuario. |
| 28 | `CONFIG_PROC_KCORE` | y | n | **APLICAR** | `/proc/kcore` expone toda la memoria del kernel a root; solo lo usan depuradores (crash, gdb, drgn, makedumpfile). No lo necesita NVIDIA, Chrome ni Docker. Desactivarlo reduce la exposición de secretos y estructuras del kernel sin afectar al escritorio. |
| 29 | `CONFIG_HIBERNATION` | y | n | **NO APLICAR** | Rompe la hibernación (suspend-to-disk), usada en portátiles y escritorios. Es funcionalidad de usuario, no solo un vector de ataque: sin ella se pierde el estado al apagar. |
| 30 | `CONFIG_COMPAT` | y | n | **NO APLICAR** | Elimina la capa de compatibilidad 32-bit: Steam/Proton, Wine, apps antiguas y runtimes Flatpak/Snap de 32 bits. Rompe el escritorio de forma clara. |
| 31 | `CONFIG_IA32_EMULATION` | y | n | **NO APLICAR** | Permite ejecutar binarios x86-32; sin ello, Steam/Proton (32-bit), Wine y muchas apps dejan de funcionar aunque exista `CONFIG_COMPAT`. Rompe el escritorio. |
| 32 | `CONFIG_MODIFY_LDT_SYSCALL` | y | n | **NO APLICAR** | Wine, DOSBox y emuladores de apps Windows usan `modify_ldt` para segmentos de 16/32 bits; sin la syscall esas aplicaciones fallan. Rompe ocio y trabajo con software Windows. |
| 33 | `CONFIG_X86_MSR` | m | n | **EVALUAR** | `/dev/cpu/*/msr` (solo root) lo usan turbostat, msr-tools, undervolting y monitorización de energía. Al ser módulo se carga solo si se usa. Si no se usan esas herramientas, desactivarlo reduce superficie; si se hace tuning, se rompen. |
| 34 | `CONFIG_MODULES` | y | n | **NO APLICAR** | Rompería NVIDIA, todos los drivers en módulo de la config de la distro (Wi-Fi, Bluetooth, USB, audio...), DKMS e initramfs. Es inviable en este escritorio: sin módulos no hay GPU propietaria ni hardware moderno. |
| 35 | `CONFIG_DEVMEM` | y | n | **APLICAR** | `/dev/mem` permite a root acceder a memoria física; ya están `STRICT_DEVMEM` e `IO_STRICT_DEVMEM`, pero desactivarlo elimina el vector por completo. El escritorio no lo necesita; solo pierden funcionalidad herramientas root de bajo nivel (flashrom, dmidecode en casos antiguos). Si se flashea BIOS, mantenerlo. |
| 36 | `CONFIG_X86_VSYSCALL_EMULATION` | y | n | **APLICAR** | La página vsyscall solo la usan binarios antiguos (glibc previo a ~2.13) para `gettimeofday`/`time`/`getcpu`; glibc moderno usa vDSO. Desactivarla cierra una superficie conocida de ROP/ret2vsyscall. Riesgo: binarios o juegos nativos muy antiguos pueden fallar. |
| 37 | `CONFIG_PROC_MEM_NO_FORCE` | not set | y | **EVALUAR** | Impide que las escrituras en `/proc/pid/mem` usen `FOLL_FORCE` (escribir en páginas no escribibles). Es hardening real contra manipulación de procesos, pero rompe gdb, rr, pwndbg/radare2, algunos anti-cheats y parches en caliente. En una máquina de desarrollo conviene evaluarlo; en un escritorio de uso final puede aplicarse. |

## Notas

- Las filas 14, 15, 17, 19 y 22 son dependientes: su estado cambia automáticamente
  al fijar el símbolo padre. El FAIL que reporta el checker no es independiente.
- `CONFIG_KSTACK_ERASE` no está presente en la config aunque la arquitectura lo
  soporte (`HAVE_ARCH_KSTACK_ERASE=y`); tras activarlo hay que resolver
  dependencias con `make olddefconfig` y comprobar que el símbolo sobrevive.
- `CONFIG_CFI_CLANG`, `CONFIG_RANDSTRUCT_FULL`, `CONFIG_GCC_PLUGIN_LATENT_ENTROPY`
  y `CONFIG_PAGE_TABLE_CHECK_ENFORCED` no existen en este build por dependencias
  de toolchain u opciones padre; no son "FAIL" accionables tal cual.
