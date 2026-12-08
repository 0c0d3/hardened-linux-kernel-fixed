#!/usr/bin/env bash
#
# apply-kspp-subset.sh
#
# Aplica SOLO las recomendaciones KSPP clasificadas como APLICAR en
# kspp-classification.md (10 de 37). No toca las EVALUAR ni las NO APLICAR.
#
# Uso (desde el árbol fuente del kernel o pasando su ruta):
#   ./apply-kspp-subset.sh /ruta/al/linux-7.0.14
#
# Después de ejecutarlo:
#   make olddefconfig
#   diff -u .config.orig .config        # revisar el delta
#   make -j"$(nproc)"
#
# Este script NO se ha ejecutado durante el análisis.

set -euo pipefail

KERNEL_DIR="${1:-.}"
cd "$KERNEL_DIR"

if [[ ! -x scripts/config ]]; then
    echo "error: no se encontró scripts/config en $(pwd)" >&2
    echo "ejecuta este script desde el árbol fuente del kernel" >&2
    exit 1
fi

# Guarda una copia de la config original (opcional, pero útil para el diff).
if [[ -f .config && ! -f .config.orig ]]; then
    cp .config .config.orig
fi

# --- APLICAR -----------------------------------------------------------------

# 1. No fusionar cachés slab: dificulta ataques cross-cache.
scripts/config --disable SLAB_MERGE_DEFAULT

# 7. KFENCE ya está compilado; activar el muestreo cada 100 ms.
#    Es una opción entera, por eso se usa --set-val en lugar de --enable.
scripts/config --set-val KFENCE_SAMPLE_INTERVAL 100

# 13. Borrado de la pila del kernel al volver a userland.
#     Si el símbolo no existe en esta versión, olddefconfig lo descartará;
#     comprobar el resultado después.
scripts/config --enable KSTACK_ERASE

# 14. Sin métricas de depuración de KSTACK_ERASE.
scripts/config --disable KSTACK_ERASE_METRICS

# 15. Que KSTACK_ERASE no se pueda desactivar en runtime.
scripts/config --disable KSTACK_ERASE_RUNTIME_DISABLE

# 23. SELinux no está en el LSM activo (AppArmor): quitar el bootparam.
scripts/config --disable SECURITY_SELINUX_BOOTPARAM

# 24. Quitar el modo "develop" (desactivación/permissive en runtime).
scripts/config --disable SECURITY_SELINUX_DEVELOP

# 28. No exponer toda la memoria del kernel en /proc/kcore (solo la usan
#     depuradores root como crash/gdb/drgn/makedumpfile).
scripts/config --disable PROC_KCORE

# 35. Eliminar /dev/mem (STRICT_DEVMEM e IO_STRICT_DEVMEM ya están activos).
#     Mantenerlo si se flashea la BIOS con flashrom o se usan herramientas
#     root de hardware que dependan de /dev/mem.
scripts/config --disable DEVMEM

# 36. Desactivar la emulación vsyscall (solo binarios muy antiguos la usan;
#     glibc moderno usa vDSO).
scripts/config --disable X86_VSYSCALL_EMULATION

# -----------------------------------------------------------------------------

echo
echo "Subconjunto KSPP aplicado sobre .config."
echo "Siguiente paso obligatorio: make olddefconfig && diff -u .config.orig .config"
echo "Evalúa también (no aplicado): IOMMU_DEFAULT_DMA_STRICT/LAZY, KEXEC,"
echo "X86_MSR, PROC_MEM_NO_FORCE, EFI_DISABLE_PCI_DMA, GCC_PLUGIN_LATENT_ENTROPY."
