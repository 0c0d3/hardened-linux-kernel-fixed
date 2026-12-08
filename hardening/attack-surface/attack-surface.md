# Superficie de ataque del kernel 7.0.14-hardened

Inventario estático de la configuración compilada (`config/config-7.0.14-hardened`),
contrastado con `tests/kconfig-hardened-check-output.txt`.

- **Kernel:** Linux 7.0.14-hardened, x86_64
- **Base:** configuración completa de distribuidora (`7.0.0-44-generic`), es decir,
  soporte de hardware y drivers "todo habilitado"
- **Fecha del inventario:** 2026-12-08
- **Alcance:** sólo lectura de la configuración. No se modificó ningún archivo
  fuera de `hardening/attack-surface/`.

> Este documento enumera superficie, no vulnerabilidades. Una opción habilitada
> no es un fallo: es una puerta más que hay que mantener cerrada. La lista
> priorizada del final propone qué puertas cerrar si no se usan.

---

## 1. Resumen ejecutivo

| Métrica | Valor |
|---|---|
| Líneas en la config | 13.278 |
| Símbolos `CONFIG` con valor | 10.253 |
| Opciones activadas (`=y` o `=m`) | 10.021 |
| **Módulos (`=m`)** | **6.698** |
| **Integradas en el kernel (`=y`)** | **3.323** |
| Opciones `is not set` | 850 |
| Entradas `*_FS` | 58 (48 filesystems reales + 10 pseudo-fs/debug) |
| Chequeos de `kernel-hardening-checker` | 260 |
| Resultado estático | **151 OK / 109 FAIL** |
| FAILs de "recortar superficie" (`cut_attack_surface`) | **79** |
| FAILs de auto-protección | 26 |
| FAILs de política de seguridad / userspace | 2 + 2 |

Lectura rápida: es un kernel de escritorio completo, con **~6.700 módulos**
compilados y una pila de red, sonido, USB, media y virtualización enorme.
El riesgo real no está en el kernel base, está en la suma de drivers y
subsistemas opcionales que se cargan sólo si el hardware o la app los piden.
El mayor recorte de superficie se logra **compilando sólo el hardware que se
tiene** y desactivando pilas que no se usan (test, hipervisores ajenos,
protocolos legacy, Bluetooth/Wi-Fi si no hay radio, NFS/SMB si no hay shares).

### Subsistemas con más opciones activadas

Cuenta de símbolos `CONFIG_<SUBSYS>*` en `=y` o `=m` (una opción puede ser
dependencia de otra, por eso suma más que los drivers finales):

| Subsistema | `=m` | `=y` |
|---|---:|---:|
| SND (sonido) | 696 | 63 |
| USB | 315 | 80 |
| SENSORS | 297 | 11 |
| NET | 244 | 135 |
| VIDEO / media | 226 | 19 |
| CRYPTO | 109 | 85 |
| DVB (TV digital) | 178 | 7 |
| HID | 133 | 12 |
| COMEDI | 137 | 2 |
| REGULATOR | 125 | 2 |
| FB (framebuffer) | 76 | 47 |
| MFD | 78 | 42 |
| DRM | 61 | 53 |
| TOUCHSCREEN | 85 | 25 |
| INPUT | 71 | 12 |
| SCSI | 66 | 21 |
| CAN | 55 | 4 |
| BT (Bluetooth) | 32 | 31 |
| MEDIA | 44 | 18 |

---

## 2. Filesystems habilitados

48 filesystems reales (más 10 entradas pseudo/debug). Prácticamente todos los
formatos de disco y red que soporta Linux.

### Locales / de bloque

| Filesystem | CONFIG | Valor |
|---|---|---|
| ext4 | `CONFIG_EXT4_FS` | y |
| FAT / VFAT | `CONFIG_FAT_FS` / `CONFIG_VFAT_FS` | y / y |
| Btrfs | `CONFIG_BTRFS_FS` | m |
| XFS | `CONFIG_XFS_FS` | m |
| F2FS | `CONFIG_F2FS_FS` | m |
| exFAT | `CONFIG_EXFAT_FS` | m |
| NTFS3 | `CONFIG_NTFS3_FS` | m |
| NTFS (legacy) | `CONFIG_NTFS_FS` | m |
| JFS | `CONFIG_JFS_FS` | m |
| ReiserFS | — | no presente |
| NILFS2 | `CONFIG_NILFS2_FS` | m |
| OCFS2 | `CONFIG_OCFS2_FS` | m |
| GFS2 | `CONFIG_GFS2_FS` | m |
| ZoneFS | `CONFIG_ZONEFS_FS` | m |
| EROFS | `CONFIG_EROFS_FS` | m |
| UBIFS | `CONFIG_UBIFS_FS` | m |
| JFFS2 | `CONFIG_JFFS2_FS` | m |
| UDF / ISO9660 | `CONFIG_UDF_FS` / `CONFIG_ISO9660_FS` | m / m |
| HFS / HFS+ | `CONFIG_HFS_FS` / `CONFIG_HFSPLUS_FS` | m / m |
| UFS | `CONFIG_UFS_FS` | m |
| Minix | `CONFIG_MINIX_FS` | m |
| BFS | `CONFIG_BFS_FS` | m |
| BEFS | `CONFIG_BEFS_FS` | m |
| AFFS | `CONFIG_AFFS_FS` | m |
| ADFS | `CONFIG_ADFS_FS` | m |
| EFS | `CONFIG_EFS_FS` | m |
| HPFS | `CONFIG_HPFS_FS` | m |
| QNX4 / QNX6 | `CONFIG_QNX4FS_FS` / `CONFIG_QNX6FS_FS` | m / m |
| OMFS | `CONFIG_OMFS_FS` | m |
| ROMFS | `CONFIG_ROMFS_FS` | m |
| VxFS | `CONFIG_VXFS_FS` | m |

### De red / distribuidos

| Filesystem | CONFIG | Valor |
|---|---|---|
| NFS cliente (v2/v3/v4) | `CONFIG_NFS_FS`, `CONFIG_NFS_V2/V3/V4` | m |
| NFS servidor | `CONFIG_NFSD` | m |
| SUNRPC | `CONFIG_SUNRPC` | m |
| CIFS/SMB cliente | `CONFIG_CIFS` | m |
| SMB servidor (ksmbd) | `CONFIG_SMB_SERVER` | m |
| 9P | `CONFIG_9P_FS` | m |
| AFS | `CONFIG_AFS_FS` | m |
| Ceph | `CONFIG_CEPH_FS` | m |
| OrangeFS | `CONFIG_ORANGEFS_FS` | m |
| Coda | `CONFIG_CODA_FS` | m |

### Apilables / virtuales

| Filesystem | CONFIG | Valor |
|---|---|---|
| FUSE | `CONFIG_FUSE_FS` | y |
| CUSE | `CONFIG_CUSE` | m |
| OverlayFS | `CONFIG_OVERLAY_FS` | m |
| eCryptfs | `CONFIG_ECRYPT_FS` | y |
| AutoFS | `CONFIG_AUTOFS_FS` | m |
| virtiofs | `CONFIG_VIRTIO_FS` | m |
| VirtualBox shared folders | `CONFIG_VBOXSF_FS` | m |

### Pseudo / debug

`CONFIG_PROC_FS=y`, `CONFIG_DEBUG_FS=y`, `CONFIG_CONFIGFS_FS=y`,
`CONFIG_EFIVAR_FS=y`, `CONFIG_RESCTRL_FS=y`, `CONFIG_BLK_DEBUG_FS=y`,
`CONFIG_SCSI_PROC_FS=y`, `CONFIG_SND_PROC_FS=y`, `CONFIG_F2FS_STAT_FS=y`,
`CONFIG_USB_F_FS=m`, `CONFIG_USB_CONFIGFS_F_FS=y`.

---

## 3. Protocolos de red habilitados

Más de 40 familias/pilas de red activas. La pila base (`INET`, `IPV6`, `UNIX`,
`PACKET`) es imprescindible; el resto es superficie opcional.

### Familias de protocolo

| Protocolo | CONFIG | Valor |
|---|---|---|
| IPv4 | `CONFIG_INET` | y |
| IPv6 | `CONFIG_IPV6` | y |
| UNIX sockets | `CONFIG_UNIX` | y |
| Packet sockets (raw) | `CONFIG_PACKET` | y |
| MPTCP | `CONFIG_MPTCP` | y |
| MPLS | `CONFIG_MPLS` | y |
| PPP | `CONFIG_PPP` | y |
| TUN/TAP | `CONFIG_TUN` | y |
| FDDI | `CONFIG_FDDI` | y |
| Fibre Channel | `CONFIG_NET_FC` | y |
| SCTP | `CONFIG_IP_SCTP` | m |
| TIPC | `CONFIG_TIPC` | m |
| RDS | `CONFIG_RDS` | m |
| RxRPC | `CONFIG_AF_RXRPC` | m |
| KCM | `CONFIG_AF_KCM` | m |
| CAN | `CONFIG_CAN` | m |
| Bluetooth | `CONFIG_BT` | m |
| NFC | `CONFIG_NFC` | m |
| IEEE 802.15.4 | `CONFIG_IEEE802154` | m |
| 6LoWPAN | `CONFIG_6LOWPAN` | m |
| X.25 | `CONFIG_X25` | m |
| AX.25 (radioafición) | `CONFIG_AX25` | m |
| NET/ROM | `CONFIG_NETROM` | m |
| ROSE | `CONFIG_ROSE` | m |
| ATM | `CONFIG_ATM` | m |
| Phonet | `CONFIG_PHONET` | m |
| vsock | `CONFIG_VSOCKETS` | m |
| kTLS | `CONFIG_TLS` | m |
| DCCP | — | no habilitado |

### Túneles, bridges, netfilter y VPN

`CONFIG_BRIDGE=m`, `CONFIG_VLAN_8021Q=m`, `CONFIG_VXLAN=m`,
`CONFIG_GENEVE=m`, `CONFIG_L2TP=m`, `CONFIG_PPPOE=m`, `CONFIG_WIREGUARD=m`,
`CONFIG_OPENVSWITCH=m`, `CONFIG_HSR=m`, `CONFIG_NET_DSA=m`,
`CONFIG_IP_VS=m`, `CONFIG_NF_TABLES=m`, `CONFIG_NF_CONNTRACK=m`,
`CONFIG_IP_NF_IPTABLES=m`, `CONFIG_IP6_NF_IPTABLES=m`,
`CONFIG_NETFILTER_XTABLES=m`, `CONFIG_BRIDGE_NETFILTER=m`.

### Wi-Fi y Bluetooth

`CONFIG_WLAN=y`, `CONFIG_CFG80211=m`, `CONFIG_MAC80211=m` y decenas de
drivers (`CONFIG_BT=m` con 32 módulos de transporte/protocolo; la sección
Wi-Fi cubre Realtek, Intel, MediaTek, Atheros, Broadcom, Ralink, Marvell,
Intersil, ST, Silabs, PureLifi, Microchip).

### Filesystems de red

`CONFIG_NFS_FS=m`, `CONFIG_NFSD=m`, `CONFIG_SUNRPC=m`, `CONFIG_CIFS=m`,
`CONFIG_SMB_SERVER=m`, `CONFIG_9P_FS=m`, `CONFIG_NET_9P=m`.

---

## 4. Drivers de virtualización e hipervisores

Esta config soporta **ser huésped de casi todos los hipervisores** y también
**ser host** (KVM, Xen dom0). Si la máquina no corre alguna de esas pilas, sus
drivers son superficie pura.

| Plataforma | Configuración clave | Valor | Notas |
|---|---|---|---|
| KVM (host) | `CONFIG_KVM=m`, `CONFIG_KVM_INTEL=m`, `CONFIG_KVM_AMD=m` | m | Con `KVM_XEN=y`, `KVM_HYPERV=y`, `KVM_SMM=y`, `KVM_SW_PROTECTED_VM=y` |
| Xen | `CONFIG_XEN=y`, `CONFIG_XEN_DOM0=y` | y | 35 opciones `=y` + 15 `=m`: backends de block/net/scsi/pcidev, `XENFS=m`, `XEN_GNTDEV=m`, `XEN_PRIVCMD=m` |
| Hyper-V | `CONFIG_HYPERV=y`, `CONFIG_HYPERV_VMBUS=m` | y/m | 11 opciones: `HYPERV_NET`, `HYPERV_STORAGE`, `HYPERV_KEYBOARD`, `HYPERV_VSOCKETS`, `HYPERV_UTILS`, `HYPERV_BALLOON` |
| VMware | `CONFIG_VMWARE_BALLOON=m`, `CONFIG_VMWARE_PVSCSI=m`, `CONFIG_VMWARE_VMCI=m`, `CONFIG_VMWARE_VMCI_VSOCKETS=m` | m | Invitado VMware |
| VirtualBox | `CONFIG_VBOXGUEST=m`, `CONFIG_VBOXSF_FS=m` | m | Invitado VirtualBox |
| ACRN | `CONFIG_ACRN_GUEST=y`, `CONFIG_ACRN_HSM=m` | y/m | Hipervisor embebido |
| virtio | `CONFIG_VIRTIO=y`, `VIRTIO_PCI=y`, `VIRTIO_BLK=y`, `VIRTIO_NET=y`, `VIRTIO_CONSOLE=y`, `VIRTIO_BALLOON=y`, `VIRTIO_IOMMU=y`, `VIRTIO_MMIO=y` | y | Más `VIRTIO_FS`, `VIRTIO_INPUT`, `VIRTIO_MEM`, `VIRTIO_PMEM`, `VIRTIO_VDPA`, `VIRTIO_VSOCKETS`, `VIRTIO_RTC` en `=m` |
| Intel TDX / SEV / SGX | `CONFIG_INTEL_TDX_GUEST=y`, `CONFIG_INTEL_TDX_HOST=y`, `CONFIG_TDX_GUEST_DRIVER=m`, `CONFIG_SEV_GUEST=m`, `CONFIG_X86_SGX=y`, `CONFIG_X86_SGX_KVM=y` | y/m | Sólo útiles con ese hardware |
| USB gadget | `CONFIG_USB_GADGET=m` | m | Rol de periférico USB: gadgetfs, raw-gadget, f_fs, f_uvc, f_mass_storage, etc. |

---

## 5. Drivers de test, debug y fault-injection habilitados

| Driver / feature | CONFIG | Valor | Para qué sirve |
|---|---|---|---|
| Video virtual de test | `CONFIG_VIDEO_VIVID` | m | Dispositivo V4L2 falso para probar media |
| Video test varios | `CONFIG_VIDEO_VIM2M`, `CONFIG_VIDEO_VIMC`, `CONFIG_VIDEO_VISL`, `CONFIG_VIDEO_VICODEC` | m | Drivers virtuales de media |
| Test de runtime EFI | `CONFIG_EFI_TEST` | m | `/dev/efi_test`, invoca servicios EFI desde userspace |
| Block driver en userspace | `CONFIG_BLK_DEV_UBLK` | m | Implementar dispositivos de bloque desde userspace |
| Servidor SMB | `CONFIG_SMB_SERVER` | m | ksmbd: exportar shares SMB |
| Test de BPF | `CONFIG_TEST_BPF` | m | Módulo de selftest |
| Test de power supply | `CONFIG_TEST_POWER` | m | Driver falso de batería |
| Fault injection | `CONFIG_NOTIFIER_ERROR_INJECTION` | m | Inyectar errores en notifiers |
| Inyección de memoria mala | `CONFIG_HWPOISON_INJECT` | m | Simular páginas con fallo |
| KFENCE | `CONFIG_KFENCE` | y | Detector de errores de memoria por muestreo (coste de rendimiento) |
| UBSAN | `CONFIG_UBSAN` | y | Comprobaciones de comportamiento indefinido en runtime |
| raw-gadget | `CONFIG_USB_RAW_GADGET` | m | Emular un dispositivo USB desde userspace |
| gadgetfs | `CONFIG_USB_GADGETFS` | m | USB gadget desde userspace |
| USB f_fs | `CONFIG_USB_F_FS` | m | FunctionFS para gadget |
| ALSA loopback/dummy | `CONFIG_SND_ALOOP`, `CONFIG_SND_DUMMY`, `CONFIG_SND_VIRMIDI`, `CONFIG_SND_SEQ_DUMMY`, `CONFIG_SND_SEQ_VIRMIDI` | m | Dispositivos de audio falsos |

Ninguno de estos hace falta para un escritorio de producción, salvo
`BLK_DEV_UBLK` si se usa almacenamiento basado en ublk o `SMB_SERVER` si se
comparten carpetas por SMB.

---

## 6. Features exóticos con historial de CVEs

Historial cualitativo: son áreas que acumularon CVEs de elevación de
privilegios o de memoria en los últimos años. Verificar contra NVD/CVE antes
de decidir.

| Feature | CONFIG | Valor | Superficie que expone | Recomendación |
|---|---|---|---|---|
| kexec | `CONFIG_KEXEC`, `CONFIG_KEXEC_FILE`, `CONFIG_KEXEC_JUMP`, `CONFIG_KEXEC_HANDOVER` | **y** | Cargar y saltar a otro kernel desde root; también kdump. `KEXEC_SIG=y` valida imágenes firmadas | Desactivar si no se usa kdump ni fast-reboot |
| io_uring | `CONFIG_IO_URING` | **y** | Interfaz de I/O asíncrona con mucha lógica nueva; varias CVEs de UAF | Desactivar si ninguna app lo usa (verificar con `lsof`/`strace`) |
| User namespaces | `CONFIG_USER_NS` | **y** | Crear namespaces sin privilegios; base de rootless containers, Flatpak, sandboxes de navegador y también de numerosas escaladas | **No desactivar en escritorio** sin plan (rompe Flatpak, bubblewrap, Chrome/Firefox sandbox, podman rootless) |
| BPF | `CONFIG_BPF_SYSCALL`, `CONFIG_BPF_JIT`, `CONFIG_BPF_JIT_ALWAYS_ON`, `CONFIG_BPF_LSM`, `CONFIG_CGROUP_BPF` | **y** | Progamas BPF cargables; `CONFIG_BPF_UNPRIV_DEFAULT_OFF=y` ya bloquea BPF no privilegiado | Mantener (systemd, firewall, tracing); verificar `kernel.unprivileged_bpf_disabled=2` |
| FUSE / CUSE | `CONFIG_FUSE_FS` / `CONFIG_CUSE` | **y** / m | Filesystem en userspace; lo usan AppImage, gvfs, ntfs-3g, flatpak | Desactivar sólo si no se usa ninguno de esos |
| NFS | `CONFIG_NFS_FS`, `CONFIG_NFSD`, `CONFIG_SUNRPC`, `CONFIG_NFS_V2/V3/V4` | m | Cliente y servidor NFS/RPC | Desactivar si no hay NFS en la red |
| SMB | `CONFIG_CIFS`, `CONFIG_SMB_SERVER` | m | Cliente SMB y servidor ksmbd | Desactivar si no hay shares SMB |
| TIPC | `CONFIG_TIPC` | m | IPC de cluster (Telecom) | Casi siempre desactivable |
| SCTP | `CONFIG_IP_SCTP` | m | Protocolo de transporte de telefonía/telecom | Desactivable en escritorio |
| CAN | `CONFIG_CAN` + 55 drivers | m | Bus industrial/automotriz | Desactivar si no hay hardware CAN |
| Bluetooth | `CONFIG_BT` + 32 módulos | m | Stack completo BR/EDR/LE, HID, RFCOMM, 6LoWPAN | Desactivar si no hay Bluetooth |
| Wi-Fi | `CONFIG_CFG80211`, `CONFIG_MAC80211`, `CONFIG_WLAN` + drivers | m/y | Stack 802.11 y drivers de radio | Desactivar si sólo hay Ethernet |

---

## 7. Otras superficies relevantes (además del pedido)

| CONFIG | Valor | Por qué importa |
|---|---|---|
| `CONFIG_KGDB` | y | Depurador remoto del kernel integrado |
| `CONFIG_KPROBES`, `CONFIG_UPROBES` | y | Instrumentación dinámica |
| `CONFIG_FTRACE` + `CONFIG_FUNCTION_TRACER` + `CONFIG_DYNAMIC_FTRACE` | y | Tracing del kernel |
| `CONFIG_KALLSYMS_ALL` | y | Expone todos los símbolos |
| `CONFIG_PROC_KCORE` | y | Acceso a la memoria del kernel vía `/proc/kcore` |
| `CONFIG_DEVMEM`, `CONFIG_DEVPORT` | y | `/dev/mem` y `/dev/port` (mitigados por `STRICT_DEVMEM=y` e `IO_STRICT_DEVMEM=y`) |
| `CONFIG_MAGIC_SYSRQ` | y | SysRq (puede reiniciar, volcar, matar) |
| `CONFIG_X86_MSR`, `CONFIG_X86_CPUID` | m | Acceso directo a MSR y CPUID |
| `CONFIG_DEBUG_FS` + `CONFIG_DEBUG_FS_ALLOW_ALL` | y | debugfs montable por root |
| `CONFIG_DEBUG_INFO`, `CONFIG_GDB_SCRIPTS` | y | Símbolos de depuración (kernel más grande, más info expuesta) |
| `CONFIG_IA32_EMULATION`, `CONFIG_COMPAT`, `CONFIG_COMPAT_32` | y | Soporte de binarios 32-bit |
| `CONFIG_MODIFY_LDT_SYSCALL` | y | modificar_ldt (lo usa Wine y apps viejas) |
| `CONFIG_HIBERNATION` | y | Hibernar/guardar imagen en swap |
| `CONFIG_KSM`, `CONFIG_MEM_SOFT_DIRTY`, `CONFIG_USERFAULTFD`, `CONFIG_AIO`, `CONFIG_CHECKPOINT_RESTORE` | y | Funciones de memoria/IO avanzadas |
| `CONFIG_PROC_VMCORE`, `CONFIG_CRASH_DUMP` | y | Volcado de crash |
| `CONFIG_BINFMT_MISC` | m | Ejecutar binarios arbitrarios por "magic" |
| `CONFIG_N_GSM` | m | Line discipline GSM |
| `CONFIG_X86_IOPL_IOPERM` | y | ioperm/iopl |
| `CONFIG_STAGING`, `CONFIG_STAGING_MEDIA` | y | Drivers fuera del árbol principal |
| `CONFIG_FW_LOADER_USER_HELPER` | y | Fallback de firmware por userspace |
| `CONFIG_MODULE_SIG` | y | Firma de módulos activa, pero **`MODULE_SIG_FORCE` no está seteado**: se pueden cargar módulos sin firmar |
| `CONFIG_X86_16BIT`, `CONFIG_X86_VSYSCALL_EMULATION` | y | Compatibilidad legacy de 16-bit y vsyscall |

---

## 8. Lista priorizada: desactivar si no se usa

Prioridad **P0** = coste funcional nulo o casi nulo; **P4** = sólo con
evaluación explícita porque rompe funciones de escritorio. Los CONFIG son
exactos y el valor actual está tomado de la config.

### P0 - Test, fault injection y drivers virtuales de prueba

| CONFIG | Actual | Qué se pierde al desactivar |
|---|---|---|
| `CONFIG_VIDEO_VIVID` | m | Driver de video virtual de test (sólo pruebas) |
| `CONFIG_VIDEO_VIM2M` | m | Codec de test en memoria |
| `CONFIG_VIDEO_VIMC` | m | Controlador de media virtual |
| `CONFIG_VIDEO_VISL` | m | Driver virtual de test |
| `CONFIG_VIDEO_VICODEC` | m | Codec virtual de test |
| `CONFIG_EFI_TEST` | m | `/dev/efi_test`, test de servicios EFI |
| `CONFIG_BLK_DEV_UBLK` | m | ublk (sólo si no se usa almacenamiento ublk) |
| `CONFIG_SMB_SERVER` | m | Servidor SMB ksmbd (sólo si no se comparten carpetas) |
| `CONFIG_TEST_BPF` | m | Módulo de selftest de BPF |
| `CONFIG_TEST_POWER` | m | Driver falso de power supply |
| `CONFIG_NOTIFIER_ERROR_INJECTION` | m | Inyección de fallos en notifiers |
| `CONFIG_HWPOISON_INJECT` | m | Inyección de páginas con fallo |
| `CONFIG_USB_RAW_GADGET` | m | Emular USB gadget desde userspace |
| `CONFIG_USB_GADGETFS` | m | USB gadget desde userspace |
| `CONFIG_SND_ALOOP` | m | ALSA loopback virtual |
| `CONFIG_SND_DUMMY` | m | Tarjeta de sonido falsa |
| `CONFIG_SND_VIRMIDI` | m | MIDI virtual |
| `CONFIG_SND_SEQ_DUMMY` | m | Secuenciador dummy |
| `CONFIG_SND_SEQ_VIRMIDI` | m | Secuenciador MIDI virtual |
| `CONFIG_KFENCE` | y | Detector de errores de memoria por muestreo (también ahorra rendimiento) |
| `CONFIG_UBSAN` | y | Chequeos UBSAN en runtime (también ahorra rendimiento) |

### P1 - Protocolos legacy o de nicho

| CONFIG | Actual | Qué se pierde al desactivar |
|---|---|---|
| `CONFIG_TIPC` | m | Sockets TIPC (clusters de telecom) |
| `CONFIG_IP_SCTP` | m | Aplicaciones SCTP |
| `CONFIG_RDS` | m | Sockets RDS (Oracle) |
| `CONFIG_AF_RXRPC` | m | RxRPC (lo usa AFS) |
| `CONFIG_AF_KCM` | m | Kernel Connection Multiplexor |
| `CONFIG_X25` | m | Redes X.25 |
| `CONFIG_AX25` | m | Radioafición AX.25 |
| `CONFIG_NETROM` | m | NET/ROM |
| `CONFIG_ROSE` | m | ROSE |
| `CONFIG_ATM` | m | Redes ATM (DSL clásico) |
| `CONFIG_PHONET` | m | Módems/celulares Nokia |
| `CONFIG_6LOWPAN` | m | IoT 6LoWPAN |
| `CONFIG_IEEE802154` | m | IoT 802.15.4 |
| `CONFIG_NFC` | m | Near Field Communication |
| `CONFIG_HSR` | m | Redes redundantes HSR/PRP |
| `CONFIG_NET_DSA` | m | Switches Ethernet con DSA |
| `CONFIG_MPLS` | y | Etiquetas MPLS (ISP) |
| `CONFIG_MPTCP` | y | Multipath TCP |
| `CONFIG_TLS` | m | kTLS |
| `CONFIG_OPENVSWITCH` | m | Open vSwitch |
| `CONFIG_VXLAN` | m | Túneles VXLAN |
| `CONFIG_GENEVE` | m | Túneles Geneve |
| `CONFIG_L2TP` | m | VPN L2TP |
| `CONFIG_PPPOE` | m | PPPoE (DSL) |
| `CONFIG_WIREGUARD` | m | VPN WireGuard (sólo si no se usa) |

### P2 - Stacks de hardware y red que quizá no tengas

| CONFIG | Actual | Qué se pierde al desactivar |
|---|---|---|
| `CONFIG_BT` (+ `CONFIG_BT_*`) | m | Todo Bluetooth (audio, mouse, teclado, LE) |
| `CONFIG_CFG80211`, `CONFIG_MAC80211`, `CONFIG_WLAN` (+ drivers) | m/m/y | Wi-Fi |
| `CONFIG_CAN` (+ `CONFIG_CAN_*`) | m | CAN bus y hardware automotriz/industrial |
| `CONFIG_NFS_FS`, `CONFIG_NFSD`, `CONFIG_SUNRPC` | m | Cliente/servidor NFS |
| `CONFIG_CIFS` | m | Cliente SMB/CIFS |
| `CONFIG_9P_FS`, `CONFIG_NET_9P` | m | 9P (virtio-9p, WSL) |
| `CONFIG_FUSE_FS`, `CONFIG_CUSE` | y/m | FUSE (AppImage, gvfs, ntfs-3g, Flatpak) - evaluar antes |
| `CONFIG_COMEDI` (+ drivers) | m | Hardware de laboratorio (137 módulos) |
| `CONFIG_DVB_CORE` (+ 178 módulos) | m | Sintonizadores de TV |
| `CONFIG_SND` (696 módulos) | m | Audio - recortar a la placa real, no desactivar entero |
| `CONFIG_USB_*` (315 módulos) | m | USB - recortar a dispositivos reales |
| `CONFIG_MEDIA_*` (226) | m | Webcams, cámaras, sintonizadores |
| `CONFIG_SENSORS_*` (297) | m | Sensores de hardware |
| `CONFIG_TOUCHSCREEN_*` (85) | m | Pantallas táctiles |

> Nota: no existe un único CONFIG para "todos los drivers de sonido". El
> recorte correcto es por hardware (por ejemplo desactivar sólo los codecs y
> placas que no están en `lspci`/`lsusb`). El script `disable-unused.sh` no
> desactiva SND/USB/media enteros por eso.

### P3 - Hipervisores/virtualización que no usás

| CONFIG | Actual | Qué se pierde al desactivar |
|---|---|---|
| `CONFIG_XEN` (+ `CONFIG_XEN_DOM0`, backends) | y | Correr como invitado/dom0 de Xen |
| `CONFIG_HYPERV` (+ `CONFIG_HYPERV_*`) | y | Invitado Hyper-V (WSL2, Azure, Windows) |
| `CONFIG_VMWARE_BALLOON`, `CONFIG_VMWARE_PVSCSI`, `CONFIG_VMWARE_VMCI`, `CONFIG_VMWARE_VMCI_VSOCKETS` | m | Invitado VMware |
| `CONFIG_VBOXGUEST`, `CONFIG_VBOXSF_FS` | m | Invitado VirtualBox |
| `CONFIG_ACRN_GUEST`, `CONFIG_ACRN_HSM` | y/m | ACRN |
| `CONFIG_KVM`, `CONFIG_KVM_INTEL`, `CONFIG_KVM_AMD`, `CONFIG_KVM_XEN`, `CONFIG_KVM_HYPERV` | m | Correr máquinas virtuales (host KVM) |
| `CONFIG_SEV_GUEST`, `CONFIG_TDX_GUEST_DRIVER`, `CONFIG_X86_SGX`, `CONFIG_INTEL_TDX_HOST` | m/y | SEV/TDX/SGX (sólo con ese hardware) |
| `CONFIG_USB_GADGET` (+ funciones) | m | Actuar como periférico USB |

> `CONFIG_VIRTIO_*` no está en esta tabla: es necesario si el kernel corre
> como invitado de QEMU/KVM. Desactivarlo sólo en hardware físico.

### P4 - Alto historial de CVE pero con coste funcional

| CONFIG | Actual | Qué se pierde al desactivar |
|---|---|---|
| `CONFIG_KEXEC`, `CONFIG_KEXEC_FILE`, `CONFIG_KEXEC_JUMP`, `CONFIG_KEXEC_HANDOVER` | y | kdump, kexec, fast reboot |
| `CONFIG_IO_URING` | y | I/O asíncrona de apps que la usan |
| `CONFIG_USER_NS` | y | Flatpak, bubblewrap, sandbox de navegadores, containers rootless |
| `CONFIG_BPF_SYSCALL` (+ `CONFIG_BPF_JIT`) | y | systemd, bpftrace, firewall, monitoring (BPF no privilegiado ya está off) |
| `CONFIG_N_GSM` | m | Line discipline GSM |
| `CONFIG_HIBERNATION` | y | Hibernar |
| `CONFIG_IA32_EMULATION`, `CONFIG_COMPAT` | y | Binarios de 32-bit (juegos, Wine, apps viejas) |
| `CONFIG_MODIFY_LDT_SYSCALL` | y | `modify_ldt` (Wine, dosemu, apps legacy) |
| `CONFIG_USERFAULTFD` | y | userfaultfd (algunos gestores de memoria) |
| `CONFIG_CHECKPOINT_RESTORE` | y | CRIU y checkpoint/restore |
| `CONFIG_KSM` | y | Kernel Samepage Merging (máquinas virtuales) |
| `CONFIG_MEM_SOFT_DIRTY` | y | Soft-dirty (CRIU) |
| `CONFIG_AIO` | y | AIO legacy |
| `CONFIG_PROC_KCORE` | y | `/proc/kcore` |
| `CONFIG_DEVMEM`, `CONFIG_DEVPORT` | y | `/dev/mem`, `/dev/port` |
| `CONFIG_MAGIC_SYSRQ` | y | SysRq |
| `CONFIG_X86_MSR`, `CONFIG_X86_CPUID` | m | Acceso MSR/CPUID desde userspace |
| `CONFIG_KGDB` | y | Depurador remoto del kernel |
| `CONFIG_KPROBES`, `CONFIG_UPROBES` | y | Instrumentación dinámica |
| `CONFIG_FTRACE` (+ tracers) | y | Tracing |
| `CONFIG_KALLSYMS_ALL` | y | Todos los símbolos |
| `CONFIG_DEBUG_FS` | y | debugfs |
| `CONFIG_DEBUG_INFO`, `CONFIG_GDB_SCRIPTS` | y | Info de depuración |
| `CONFIG_STAGING`, `CONFIG_STAGING_MEDIA` | y | Drivers staging |
| `CONFIG_BINFMT_MISC` | m | Ejecutar binarios por magic |
| `CONFIG_X86_IOPL_IOPERM` | y | `ioperm`/`iopl` |

### Recomendaciones que no son "desactivar"

- `CONFIG_MODULE_SIG=y` pero `CONFIG_MODULE_SIG_FORCE` no está seteado:
  evaluar activarlo si todos los módulos cargados están firmados. **Ojo:** el
  driver GPU propietario por DKMS tendría que estar firmado o no cargaría.
- Verificar `kernel.unprivileged_bpf_disabled=2` y
  `kernel.unprivileged_userns_clone` en runtime, además de la config.
- `CONFIG_KFENCE_SAMPLE_INTERVAL=0` con `CONFIG_KFENCE=y`: si se mantiene
  KFENCE, revisar qué muestreo efectivo queda.
- Montar `debugfs` sólo cuando se necesite (está compilado con
  `DEBUG_FS_ALLOW_ALL`).
- Si se usa hibernación, `CONFIG_HIBERNATION` debe quedar; si no, es una
  superficie grande.

---

## 9. Qué NO desactivar sin entender el costo

1. **`CONFIG_USER_NS`**: rompe Flatpak, bubblewrap, sandbox de Chrome/Firefox
   y containers rootless. Es una decisión de producto, no un ajuste suelto.
2. **`CONFIG_BPF_SYSCALL`**: systemd y muchas herramientas modernas dependen de
   BPF. La mitigación correcta es impedir BPF no privilegiado.
3. **`CONFIG_FUSE_FS`**: AppImage, gvfs y ntfs-3g lo usan; desactivarlo puede
   romper el montaje de discos NTFS y apps empaquetadas.
4. **`CONFIG_INET`, `CONFIG_IPV6`, `CONFIG_UNIX`, `CONFIG_PACKET`**: pila base.
5. **`CONFIG_VIRTIO_*`**: obligatorio si el kernel corre como invitado de VM.
6. **`CONFIG_NF_TABLES` / netfilter**: si hay firewall o containers.
7. **`CONFIG_EXT4_FS`, `CONFIG_VFAT_FS`, `CONFIG_DRM`**: disco de arranque,
   EFI y pantalla.
8. **`CONFIG_KVM_*`**: si se usan máquinas virtuales o contenedores que corren
   VMs (por ejemplo, Docker Desktop/Colima).

---

## 10. Metodología, límites y confianza

- **Método:** conteo y clasificación estática sobre
  `config/config-7.0.14-hardened` (13.278 líneas) con `grep`/agregación por
  prefijo, más el cruce con los 260 chequeos de
  `tests/kconfig-hardened-check-output.txt` (151 OK / 109 FAIL).
- **No se ejecutó** el kernel ni `disable-unused.sh`; no hubo prueba dinámica
  de esta superficie en este documento.
- **No se consultó** una base CVE por opción: la columna "historial de CVEs"
  es una clasificación cualitativa de áreas conocidas por haber tenido CVEs y
  debe revalidarse contra NVD antes de tomar decisiones.
- **Los conteos son exactos** (derivados de la config), salvo la separación
  "filesystem real vs pseudo" que es una clasificación de nombres.
- **Dependencias:** desactivar una opción y correr `make olddefconfig` puede
  volver a activarla si otro driver la `select`ea. Verificar el resultado con
  `diff` después de aplicar cambios.
- **Confianza:** alta en las cifras y en los valores CONFIG; media-alta en la
  clasificación de features; media en las recomendaciones, porque dependen del
  hardware y del uso real de cada máquina.
