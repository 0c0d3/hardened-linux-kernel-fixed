#!/usr/bin/env bash
#
# apply-alternatives.sh
#
# Aplica SOLO los cambios de configuración del conjunto seguro de
# hardening/kspp-alternatives/alternatives.md: los que conservan la
# funcionalidad del escritorio (NVIDIA/DKMS, 32 bits, hibernación, hotplug).
#
# Por defecto es un DRY-RUN: imprime los comandos y no toca ningún archivo.
#
# Uso:
#   ./apply-alternatives.sh                     # dry-run sobre el kernel actual
#   ./apply-alternatives.sh --apply             # aplica el conjunto seguro
#   ./apply-alternatives.sh --apply /ruta/linux-7.0.14
#
# Después de --apply:
#   make olddefconfig
#   diff -u .config.orig .config        # revisar el delta
#   make -j"$(nproc)"
#
# Las alternativas que necesitan rebuild de toolchain, firma de módulos o
# lock-down por boot param NO se aplican aquí: ver alternatives.md y
# policies/.
#
# Este script NO se ha ejecutado durante el análisis; solo se validó con
# bash -n.

set -euo pipefail

APPLY=0
KERNEL_DIR="."

for arg in "$@"; do
    case "$arg" in
        --apply)  APPLY=1 ;;
        -h|--help)
            sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        *)
            KERNEL_DIR="$arg"
            ;;
    esac
done

cd "$KERNEL_DIR"

if [[ ! -x scripts/config ]]; then
    echo "error: no se encontró scripts/config en $(pwd)" >&2
    echo "ejecuta este script desde el árbol fuente del kernel" >&2
    exit 1
fi

if [[ ! -f .config ]]; then
    echo "error: no hay .config en $(pwd)" >&2
    exit 1
fi

if (( APPLY )) && [[ ! -f .config.orig ]]; then
    cp .config .config.orig
    echo "copia de seguridad: .config.orig"
fi

run() {
    if (( APPLY )); then
        scripts/config "$@"
    else
        printf 'scripts/config'
        printf ' %q' "$@"
        printf '\n'
    fi
}

echo "== Alternativas seguras (mantienen la funcionalidad) =="

# 15. INET_DIAG: mantener el módulo y ss, pero quitar SOCK_DESTROY (ss -K).
#     Es la parte peligrosa: permite cerrar sockets ajenos con CAP_NET_ADMIN.
run --disable INET_DIAG_DESTROY

# 2. STATIC_USERMODEHELPER (nivel 1): el firmware se carga directo desde
#    /lib/firmware; el fallback sysfs y el uevent helper son rutas de
#    call_usermodehelper que no hacen falta en un escritorio systemd.
#    Si algún dispositivo raro depende del fallback, volver a activarlas.
run --disable FW_LOADER_USER_HELPER
run --disable UEVENT_HELPER

echo
if (( APPLY )); then
    echo "Cambios aplicados sobre .config."
    echo "Siguiente paso obligatorio: make olddefconfig && diff -u .config.orig .config"
else
    echo "Dry-run: no se modificó nada. Repetir con --apply para aplicar."
fi

cat <<'EOF'

== Opcionales: NO aplicados por este script ==

(32 bits, filas 17/18) Apagar la emulación 32-bit por defecto y encenderla
solo cuando se necesite:
    scripts/config --enable IA32_EMULATION_DEFAULT_DISABLED
  Equivalente sin recompilar: agregar ia32_emulation=0 al bootloader.
  Para usar Steam/Proton/Wine: arrancar con ia32_emulation=1.
  Contrapartida: las apps de 32 bits no funcionan hasta reiniciar.

(CFI, fila 11) Mejora parcial con GCC, sin cambiar de toolchain:
    scripts/config --enable X86_KERNEL_IBT
  Requiere toolchain con CET (-fcf-protection + endbr64) y probar en VM.
  CFI completo: ver alternatives.md (Clang + CFI=y, rebuild total).

(RANDSTRUCT, fila 6) Solo con GCC plugins instalados:
    scripts/config --enable GCC_PLUGINS
    scripts/config --enable GCC_PLUGIN_RANDSTRUCT
    scripts/config --enable RANDSTRUCT_FULL
  Rebuild completo; DKMS/NVIDIA necesita el plugin y el seed del árbol.

(MODULE_SIG_FORCE, fila 7) SOLO después de firmar TODOS los módulos,
incluidos los de DKMS (ver policies/dkms-signing.conf y
hardening/module-verify/module-baseline.md):
    scripts/config --enable MODULE_SIG_FORCE
  Equivalente reversible sin recompilar: module.sig_enforce=1 en el bootloader.

(MODULES, fila 20) Si se acepta perder hotplug y recarga de módulos:
    echo 1 > /proc/sys/kernel/modules_disabled
  Es de una sola vía hasta reiniciar. La línea base de módulos recomienda
  NO hacerlo por defecto en este equipo.

(LOCK_DOWN, fila 3) Lockdown por boot param (bloquea hibernación):
    lockdown=integrity        # o lockdown=confidentiality
  Complementos: policies/sysctl-lockdown-lite.conf

(HIBERNATION, fila 16) Para no usarla sin recompilar:
    nohibernate               # o hibernate=no

Políticas de userspace (no son cambios de config):
    policies/dkms-signing.conf
    policies/apparmor-binfmt-misc
    policies/systemd-seccomp-modify-ldt.conf
    policies/systemd-seccomp-32bit.conf
    policies/sysctl-lockdown-lite.conf
    policies/debug-kernel.fragment      # solo kernel de depuración en VM
EOF
