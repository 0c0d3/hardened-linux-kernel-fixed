# Línea base del estado de módulos y cadena de firmas

Fecha de la medición: 2026-12-08
Kernel en ejecución: `7.0.14-opencode-hardened` (`uname -r`)
Herramienta: `hardening/module-verify/verify-modules.sh` (solo lectura)

## 1. Resumen ejecutivo

- Hay **131 módulos cargados** y **ninguno está firmado** (`modinfo -F sig_id` y
  `modinfo -F sig_key` devuelven vacío en todos; el kernel les marca taint `E`).
- El kernel está tainted con **12289 (`0x3001`)**: bit 0 (módulo propietario),
  bit 12 (módulo out-of-tree) y bit 13 (módulo sin firmar).
- Los 4 módulos de NVIDIA (`nvidia`, `nvidia_modeset`, `nvidia_drm`, `nvidia_uvm`,
  versión 580.196.07, DKMS) tienen taint `POE`: propietario, out-of-tree y sin firma.
- `kernel.modules_disabled` está en **0**: hoy se pueden seguir cargando módulos.
- La configuración del repo pide firma de módulos (`CONFIG_MODULE_SIG=y`,
  `CONFIG_MODULE_SIG_ALL=y`, SHA-512), pero **los módulos instalados no tienen
  firma embebida**. `CONFIG_MODULE_SIG_FORCE` tampoco está activado (el chequeo
  de kconfig-hardened ya lo marcaba como FAIL).

## 2. Método y validación de la medición

Para cada módulo de `/proc/modules` el script consulta:

- `modinfo -F sig_id` y `modinfo -F sig_key` (firma PKCS#7 embebida y huella de
  la clave).
- `/sys/module/<módulo>/taint` (taint por módulo).
- `/proc/sys/kernel/tainted`, `/proc/sys/kernel/modules_disabled` y `uname -r`.

Validación cruzada del método: en los kernels de la distro instalados en el
mismo equipo (`6.14.0-37-generic`, `7.0.0-43-generic`, `7.0.0-44-generic`), el
mismo `modinfo -F sig_id` sobre `zram.ko.zst` devuelve `PKCS#7`, una `sig_key`
en hexadecimal y `sig_hashalgo: sha512`. Es decir, la herramienta sí detecta
firmas cuando existen; en el kernel hardened no hay ninguna.

Comprobación adicional: `readelf -S` sobre `zram.ko` del kernel hardened no
muestra sección `.module_sig` (en los kernels de distro la firma está en el
ELF). `modinfo -F signature nvidia` también devuelve vacío.

## 3. Salida del script (ejecución real)

```text
== verify-modules.sh (solo lectura) ==
Kernel en ejecución : 7.0.14-opencode-hardened
Módulos cargados    : 131
modules_disabled    : 0
Tainted             : 12289 (0x3001)

== Taint del kernel (bits) ==
  bit 0  = módulo propietario (P)
  bit 12 = módulo out-of-tree (O)
  bit 13 = módulo sin firmar (E)

== Módulos cargados: firma y taint por módulo ==
MÓDULO                          FIRMA        SIG_ID   SIG_KEY  TAINT
bluetooth                        NO           -        -        E
ib_core                          NO           -        -        E
tcp_diag                         NO           -        -        E
udp_diag                         NO           -        -        E
inet_diag                        NO           -        -        E
snd_seq_dummy                    NO           -        -        E
snd_hrtimer                      NO           -        -        E
usblp                            NO           -        -        E
qrtr                             NO           -        -        E
overlay                          NO           -        -        E
zram                             NO           -        -        E
842_decompress                   NO           -        -        E
842_compress                     NO           -        -        E
lz4hc_compress                   NO           -        -        E
lz4_compress                     NO           -        -        E
ip6t_REJECT                      NO           -        -        E
nf_reject_ipv6                   NO           -        -        E
xt_hl                            NO           -        -        E
ip6t_rt                          NO           -        -        E
snd_hda_codec_alc662             NO           -        -        E
snd_hda_codec_realtek_lib        NO           -        -        E
snd_hda_codec_nvhdmi             NO           -        -        E
snd_hda_codec_generic            NO           -        -        E
snd_hda_codec_hdmi               NO           -        -        E
ipt_REJECT                       NO           -        -        E
nf_reject_ipv4                   NO           -        -        E
xt_LOG                           NO           -        -        E
nf_log_syslog                    NO           -        -        E
snd_hda_intel                    NO           -        -        E
intel_rapl_msr                   NO           -        -        E
intel_rapl_common                NO           -        -        E
xt_multiport                     NO           -        -        E
snd_hda_codec                    NO           -        -        E
intel_uncore_frequency           NO           -        -        E
intel_uncore_frequency_common    NO           -        -        E
snd_hda_core                     NO           -        -        E
sb_edac                          NO           -        -        E
snd_intel_dspcfg                 NO           -        -        E
nft_limit                        NO           -        -        E
snd_intel_sdw_acpi               NO           -        -        E
snd_hwdep                        NO           -        -        E
x86_pkg_temp_thermal             NO           -        -        E
intel_powerclamp                 NO           -        -        E
snd_pcm                          NO           -        -        E
snd_seq_midi                     NO           -        -        E
xt_limit                         NO           -        -        E
xt_addrtype                      NO           -        -        E
snd_seq_midi_event               NO           -        -        E
snd_rawmidi                      NO           -        -        E
xt_tcpudp                        NO           -        -        E
coretemp                         NO           -        -        E
xt_conntrack                     NO           -        -        E
snd_seq                          NO           -        -        E
nf_conntrack                     NO           -        -        E
nf_defrag_ipv6                   NO           -        -        E
snd_seq_device                   NO           -        -        E
nf_defrag_ipv4                   NO           -        -        E
snd_timer                        NO           -        -        E
i2c_i801                         NO           -        -        E
nft_compat                       NO           -        -        E
rapl                             NO           -        -        E
snd                              NO           -        -        E
kvm_intel                        NO           -        -        E
i2c_smbus                        NO           -        -        E
intel_cstate                     NO           -        -        E
serio_raw                        NO           -        -        E
mxm_wmi                          NO           -        -        E
i2c_mux                          NO           -        -        E
lpc_ich                          NO           -        -        E
soundcore                        NO           -        -        E
kvm                              NO           -        -        E
binfmt_misc                      NO           -        -        E
nf_tables                        NO           -        -        E
irqbypass                        NO           -        -        E
joydev                           NO           -        -        E
nls_iso8859_1                    NO           -        -        E
nvidia_uvm                       NO           -        -        POE
input_leds                       NO           -        -        E
mac_hid                          NO           -        -        E
sch_fq_codel                     NO           -        -        E
msr                              NO           -        -        E
parport_pc                       NO           -        -        E
ppdev                            NO           -        -        E
lp                               NO           -        -        E
parport                          NO           -        -        E
nvme_fabrics                     NO           -        -        E
efi_pstore                       NO           -        -        E
nfnetlink                        NO           -        -        E
dmi_sysfs                        NO           -        -        E
ip_tables                        NO           -        -        E
x_tables                         NO           -        -        E
autofs4                          NO           -        -        E
btrfs                            NO           -        -        E
libblake2b                       NO           -        -        E
raid10                           NO           -        -        E
raid456                          NO           -        -        E
async_raid6_recov                NO           -        -        E
async_memcpy                     NO           -        -        E
async_pq                         NO           -        -        E
async_xor                        NO           -        -        E
async_tx                         NO           -        -        E
xor                              NO           -        -        E
raid6_pq                         NO           -        -        E
raid1                            NO           -        -        E
raid0                            NO           -        -        E
linear                           NO           -        -        E
dm_mirror                        NO           -        -        E
dm_region_hash                   NO           -        -        E
dm_log                           NO           -        -        E
nvidia_drm                       NO           -        -        POE
nvidia_modeset                   NO           -        -        POE
nvidia                           NO           -        -        POE
r8169                            NO           -        -        E
video                            NO           -        -        E
nvme                             NO           -        -        E
ahci                             NO           -        -        E
psmouse                          NO           -        -        E
drm_ttm_helper                   NO           -        -        E
realtek                          NO           -        -        E
ghash_clmulni_intel              NO           -        -        E
libahci                          NO           -        -        E
nvme_core                        NO           -        -        E
nvme_keyring                     NO           -        -        E
ttm                              NO           -        -        E
nvme_auth                        NO           -        -        E
hkdf                             NO           -        -        E
wmi                              NO           -        -        E
hid_generic                      NO           -        -        E
usbhid                           NO           -        -        E
hid                              NO           -        -        E
aesni_intel                      NO           -        -        E

== Resumen ==
Firmados               : 0
No firmados            : 131
No verificables        : 0
Con taint E (no firma) : 131

== Módulos NO firmados (131) ==
bluetooth ib_core tcp_diag udp_diag inet_diag snd_seq_dummy snd_hrtimer usblp qrtr overlay zram 
842_decompress 842_compress lz4hc_compress lz4_compress ip6t_REJECT nf_reject_ipv6 xt_hl ip6t_rt 
snd_hda_codec_alc662 snd_hda_codec_realtek_lib snd_hda_codec_nvhdmi snd_hda_codec_generic 
snd_hda_codec_hdmi ipt_REJECT nf_reject_ipv4 xt_LOG nf_log_syslog snd_hda_intel intel_rapl_msr 
intel_rapl_common xt_multiport snd_hda_codec intel_uncore_frequency intel_uncore_frequency_common 
snd_hda_core sb_edac snd_intel_dspcfg nft_limit snd_intel_sdw_acpi snd_hwdep x86_pkg_temp_thermal 
intel_powerclamp snd_pcm snd_seq_midi xt_limit xt_addrtype snd_seq_midi_event snd_rawmidi xt_tcpudp 
coretemp xt_conntrack snd_seq nf_conntrack nf_defrag_ipv6 snd_seq_device nf_defrag_ipv4 snd_timer 
i2c_i801 nft_compat rapl snd kvm_intel i2c_smbus intel_cstate serio_raw mxm_wmi i2c_mux lpc_ich 
soundcore kvm binfmt_misc nf_tables irqbypass joydev nls_iso8859_1 nvidia_uvm input_leds mac_hid 
sch_fq_codel msr parport_pc ppdev lp parport nvme_fabrics efi_pstore nfnetlink dmi_sysfs ip_tables 
x_tables autofs4 btrfs libblake2b raid10 raid456 async_raid6_recov async_memcpy async_pq async_xor 
async_tx xor raid6_pq raid1 raid0 linear dm_mirror dm_region_hash dm_log nvidia_drm nvidia_modeset 
nvidia r8169 video nvme ahci psmouse drm_ttm_helper realtek ghash_clmulni_intel libahci nvme_core 
nvme_keyring ttm nvme_auth hkdf wmi hid_generic usbhid hid aesni_intel

RESULTADO: FALLO - hay módulos sin firma y/o taint por módulo no firmado.
  (el kernel además está tainted por módulo propietario y/o out-of-tree;
   eso no lo limpia la firma de módulos, solo descargar esos módulos)
```

Código de salida observado: **1** (`RESULTADO: FALLO`).

## 4. Qué debería mostrar después de aplicar firmas

Si todos los módulos se firman con una clave **que el kernel confía** (la del
propio build, `CONFIG_MODULE_SIG_KEY=certs/signing_key.pem`, o una clave en el
keyring del kernel):

- Tabla por módulo: `FIRMA = SÍ`, `SIG_ID = PKCS#7`, `SIG_KEY = <huella hex>`
  (59 caracteres con dos puntos, p. ej. `1E:D4:...`), `TAINT = -` en los módulos
  in-tree.
- Los módulos de NVIDIA seguirían con taint `PO` (propietario y out-of-tree),
  pero ya sin `E`.
- Resumen: `Firmados = 131`, `No firmados = 0`, `Con taint E = 0`.
- Taint global: `4097 (0x1001)` mientras NVIDIA esté cargado (bits 0 y 12);
  `0` si no hay módulos propietarios/out-of-tree cargados.
- Código de salida: **0**.

Advertencias importantes sobre esa expectativa:

- **Firma presente ≠ firma confiable.** Si se firma con una clave que el kernel
  no tiene en su keyring, `modinfo` mostrará `PKCS#7` pero el kernel seguirá
  marcando `E` al cargar el módulo. El script lo detectará (FIRMA `SÍ` pero
  TAINT `E` → exit 1). Sin root no se puede consultar el keyring directamente;
  el taint es la señal observable.
- `CONFIG_MODULE_SIG_FORCE` está **desactivado**: con firma pero sin *force*, un
  módulo sin firmar igual se carga (solo deja taint). La firma es informativa
  hasta activar `force`.
- NVIDIA es DKMS/out-of-tree: si no se firma también `nvidia.ko`,
  `nvidia_drm.ko`, `nvidia_modeset.ko` y `nvidia_uvm.ko`, el resumen nunca dará
  `No firmados = 0`.

## 5. Riesgo de `kernel.modules_disabled=1` después del arranque

`/proc/sys/kernel/modules_disabled` es **de una sola vía**: una vez puesto en 1
no se puede volver a 0 hasta reiniciar. Bloquea toda carga de módulos nueva.

En este equipo rompería, entre otras cosas:

- **Hotplug USB**: webcam (`uvcvideo`), adaptadores serie, mandos, sintonizadores,
  lectores de tarjetas, dock/Thunderbolt. Cada dispositivo nuevo que necesite un
  driver que no esté ya cargado deja de funcionar.
- **Impresoras**: `usblp` está cargado ahora, pero otros drivers de impresora o
  de red se cargan bajo demanda.
- **WiFi/Bluetooth**: adaptadores nuevos o drivers que se cargan al conectar el
  dispositivo. (`bluetooth` está cargado; un adaptador distinto puede necesitar
  otro módulo.)
- **Audio/video**: cámaras, placas de sonido USB, HDMI.
- **NVIDIA/DKMS**: si el módulo se descarga (reinicio de X, actualización del
  driver), no se puede volver a cargar. Una actualización de kernel/módulos exige
  reiniciar.
- **VPN, sistemas de archivos, virtualización** (`vboxdrv`, nuevos FS, etc.).

Beneficio de seguridad: impide que un atacante que ya obtuvo root cargue un
rootkit como módulo después de ese punto. Es una mitigación de *post-explotación*
razonable para un servidor/kiosco de hardware fijo, pero no impide ataques con
módulos ya cargados ni otras vías de persistencia (eBPF, `/dev/mem`, kexec,
livepatch, etc.).

**Recomendación: no activarlo por defecto en este equipo de escritorio.** Tiene
NVIDIA propietario, DKMS y hardware hotplug; el costo de usabilidad es alto y el
beneficio es acotado. La alternativa que da un beneficio parecido sin romper
hotplug es:

1. Firmar **todos** los módulos (incluidos los de NVIDIA) con la clave del
   kernel o una clave confiada.
2. Activar `CONFIG_MODULE_SIG_FORCE=y` en el próximo build.

Si igual se quiere el candado, hacerlo tarde en el arranque (unidad systemd
después de udev/multi-user), aceptando que el hotplug quedará roto hasta
reiniciar, y documentar el reinicio como única salida.

## 6. Limitaciones y confianza

- **Alta** para los hechos medidos: 131/131 sin firma, taint `0x3001`, taint `E`
  por módulo y `POE` en NVIDIA. Se midió directamente y el método se validó
  contra los kernels de la distro (que sí muestran `PKCS#7`).
- **Media** para la causa de por qué los módulos del kernel hardened quedaron
  sin firmar pese a `CONFIG_MODULE_SIG_ALL=y`: no se pudo inspeccionar el árbol
  de build (ya no está en `/tmp/opencode/ksrc`). Causas plausibles: el paso de
  firma no se ejecutó al instalar, o las firmas se perdieron al copiar los
  módulos; los de NVIDIA (DKMS) directamente no se firman.
- **Media** para el estado "después de firmar": depende de qué clave se use y de
  si el kernel la confía; el script lo verifica por taint, no por keyring.
- El script solo inspecciona **módulos cargados**, no los `.ko` en disco, y no
  puede probar que una clave sea confiable sin root. Un módulo firmado con clave
  no confiada que no esté cargado no se detecta hasta que se cargue.

## 7. Reproducir

```bash
cd hardening/module-verify
./verify-modules.sh; echo "exit=$?"
```
