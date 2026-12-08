#!/bin/sh
# verify-runtime.sh -- Verificador runtime (SOLO LECTURA) del hardening del kernel.
#
# Uso:
#   ./verify-runtime.sh                    # autodetecta el config del kernel
#   KCONFIG=/ruta/config ./verify-runtime.sh
#   ./verify-runtime.sh --config /ruta/config
#
# No escribe nada: solo lee /proc, /sys, /boot/config-* y el log del kernel.
# Pensado para correr como usuario sin privilegios, en la PC o en un initramfs
# de VM (POSIX sh, sin dependencias fuera de las de busybox/coreutils).
#
# Salida: una linea [PASS|FAIL|SKIP] por check + resumen N/M PASS.
# Codigo de salida: 0 sin FAIL, 1 si hay al menos un FAIL, 2 error de uso.

set -u

VERSION="1.0"
KERNEL="$(uname -r 2>/dev/null || echo desconocido)"
ARCH="$(uname -m 2>/dev/null || echo desconocido)"

KCONFIG_ARG="${KCONFIG:-}"
while [ $# -gt 0 ]; do
    case "$1" in
        --config)
            if [ $# -lt 2 ]; then
                echo "error: --config requiere una ruta" >&2
                exit 2
            fi
            KCONFIG_ARG="$2"
            shift 2
            ;;
        -h|--help)
            sed -n '2,20p' "$0" 2>/dev/null | sed -n 's/^# \{0,1\}//p'
            exit 0
            ;;
        *)
            echo "error: opcion desconocida: $1" >&2
            exit 2
            ;;
    esac
done

# ---------------------------------------------------------------- contadores
TOTAL=0
PASS_N=0
FAIL_N=0
SKIP_N=0
FAIL_NAMES=""
SKIP_NAMES=""
RES=""
DET=""

report() { # report NOMBRE
    TOTAL=$((TOTAL + 1))
    case "$RES" in
        PASS) PASS_N=$((PASS_N + 1)) ;;
        FAIL) FAIL_N=$((FAIL_N + 1)); FAIL_NAMES="$FAIL_NAMES $1" ;;
        *)    SKIP_N=$((SKIP_N + 1)); SKIP_NAMES="$SKIP_NAMES $1" ;;
    esac
    printf '[%-4s] %-17s %s\n' "$RES" "$1" "$DET"
}

# ------------------------------------------------------------- config kernel
KCONF=""
for c in "$KCONFIG_ARG" "/boot/config-$KERNEL" "/proc/config.gz" "/lib/modules/$KERNEL/build/.config"; do
    [ -n "$c" ] || continue
    if [ -r "$c" ]; then
        KCONF="$c"
        break
    fi
done

config_stream() {
    [ -n "$KCONF" ] || return 1
    case "$KCONF" in
        *.gz)
            command -v zcat >/dev/null 2>&1 || return 1
            zcat "$KCONF"
            ;;
        *) cat "$KCONF" ;;
    esac
}

cfg() { # cfg CONFIG_FOO -> valor (y/m/n/...)
    config_stream 2>/dev/null | sed -n "s/^$1=//p" | head -n 1
}

# ---------------------------------------------------------------- log kernel
# Fuentes, en orden: dmesg (boot actual), journalctl -k -b (boot actual) y
# /var/log/dmesg solo si pertenece al boot actual (mtime >= btime y misma
# version de kernel). Asi no se usan mensajes de boots viejos.
BTIME="$(sed -n 's/^btime //p' /proc/stat 2>/dev/null | head -n 1)"
DMESG_MTIME="$(stat -c %Y /var/log/dmesg 2>/dev/null || true)"
DMESG_CURRENT=0
if [ -r /var/log/dmesg ] && [ -n "$DMESG_MTIME" ] && [ -n "$BTIME" ]; then
    if [ "$DMESG_MTIME" -ge $((BTIME - 5)) ] 2>/dev/null \
       && grep -q "Linux version $KERNEL" /var/log/dmesg 2>/dev/null; then
        DMESG_CURRENT=1
    fi
fi

KLOG=""
KLOG_SRC="ninguno"
if command -v dmesg >/dev/null 2>&1 && dmesg >/dev/null 2>&1; then
    KLOG="$(dmesg 2>/dev/null)"
    KLOG_SRC="dmesg"
else
    if command -v journalctl >/dev/null 2>&1 && journalctl -k -b --no-pager >/dev/null 2>&1; then
        KLOG="$(journalctl -k -b --no-pager 2>/dev/null)"
        KLOG_SRC="journalctl -k -b"
    fi
    if [ "$DMESG_CURRENT" = 1 ]; then
        if [ -n "$KLOG" ]; then
            KLOG="$KLOG
$(cat /var/log/dmesg 2>/dev/null)"
            KLOG_SRC="$KLOG_SRC + /var/log/dmesg"
        else
            KLOG="$(cat /var/log/dmesg 2>/dev/null)"
            KLOG_SRC="/var/log/dmesg"
        fi
    fi
fi

# ---------------------------------------------------------------- flags CPU
CPU_FLAGS="$(sed -n 's/^flags[[:space:]]*: //p' /proc/cpuinfo 2>/dev/null | head -n 1)"
has_flag() {
    case " $CPU_FLAGS " in
        *" $1 "*) return 0 ;;
        *) return 1 ;;
    esac
}

# ---------------------------------------------------------------- cabecera
CMDLINE="$(cat /proc/cmdline 2>/dev/null || echo '?')"
printf '== Verificador runtime de hardening del kernel v%s ==\n' "$VERSION"
printf 'Kernel : %s (%s)\n' "$KERNEL" "$ARCH"
printf 'Fecha  : %s\n' "$(date 2>/dev/null || echo '?')"
printf 'Host   : %s\n' "$(uname -n 2>/dev/null || echo '?')"
printf 'Config : %s\n' "${KCONF:-no accesible (use KCONFIG=...)}"
printf 'Log    : %s\n' "$KLOG_SRC"
printf 'Cmdline: %s\n' "$CMDLINE"
printf '\n'

# ================================================================== 1. KASLR
RES=SKIP
DET=""
case " $CMDLINE " in
    *" nokaslr "*)
        RES=FAIL
        DET="nokaslr presente en /proc/cmdline"
        ;;
    *)
        if [ -n "$KLOG" ]; then
            KLINE="$(printf '%s\n' "$KLOG" | grep -E 'Kernel Offset' | head -n 1)"
            if [ -n "$KLINE" ]; then
                KOFF="$(printf '%s\n' "$KLINE" | sed -n 's/.*Kernel Offset: \(0x[0-9a-fA-F]*\).*/\1/p')"
                if [ -n "$KOFF" ] && [ "$KOFF" != "0x0" ] && [ "$KOFF" != "0x00000000" ]; then
                    RES=PASS
                    DET="offset $KOFF ($KLOG_SRC)"
                else
                    RES=FAIL
                    DET="$KLINE"
                fi
            fi
        fi
        if [ "$RES" = SKIP ]; then
            RB="$(cfg CONFIG_RANDOMIZE_BASE)"; [ -n "$RB" ] || RB="?"
            DET="sin 'Kernel Offset' en el log; no verificable sin privilegios (CONFIG_RANDOMIZE_BASE=$RB)"
        fi
        ;;
esac
report kaslr

# ===================================================================== 2. NX
NXLOG="$(printf '%s\n' "$KLOG" | grep -i 'NX (Execute Disable) protection: active' | head -n 1)"
if [ -n "$NXLOG" ]; then
    RES=PASS; DET="activo segun el log del kernel ($KLOG_SRC)"
elif has_flag nx; then
    RES=PASS; DET="flag 'nx' presente en /proc/cpuinfo"
else
    RES=FAIL; DET="falta flag 'nx' en /proc/cpuinfo"
fi
report nx

# =================================================================== 3. SMEP
if has_flag smep; then
    RES=PASS; DET="flag 'smep' presente en /proc/cpuinfo"
else
    RES=FAIL; DET="falta flag 'smep' (CPU sin SMEP o no expuesto)"
fi
report smep

# =================================================================== 4. SMAP
if has_flag smap; then
    RES=PASS; DET="flag 'smap' presente en /proc/cpuinfo"
else
    RES=FAIL; DET="falta flag 'smap' (CPU sin SMAP o no expuesto)"
fi
report smap

# ====================================================== 5. Stack protector
if [ -z "$KCONF" ]; then
    RES=SKIP; DET="config del kernel no accesible (exporte KCONFIG=/ruta/config)"
else
    SP="$(cfg CONFIG_STACKPROTECTOR)"
    SPS="$(cfg CONFIG_STACKPROTECTOR_STRONG)"
    case "${SPS:-n}:${SP:-n}" in
        y:*|*:y)
            RES=PASS
            DET="STACKPROTECTOR_STRONG=${SPS:-n} STACKPROTECTOR=${SP:-n} (config estatica)"
            ;;
        *)
            RES=FAIL
            DET="STACKPROTECTOR_STRONG=${SPS:-n} STACKPROTECTOR=${SP:-n}"
            ;;
    esac
fi
report stack-protector

# =================================================================== 6. ASLR
V="$(cat /proc/sys/kernel/randomize_va_space 2>/dev/null)"
case "${V:-}" in
    2) RES=PASS; DET="randomize_va_space=2 (ASLR completo)" ;;
    1) RES=FAIL; DET="randomize_va_space=1 (ASLR parcial)" ;;
    0) RES=FAIL; DET="randomize_va_space=0 (ASLR deshabilitado)" ;;
    *) RES=SKIP; DET="no legible" ;;
esac
report aslr

# ========================================================== 7. dmesg_restrict
V="$(cat /proc/sys/kernel/dmesg_restrict 2>/dev/null)"
case "${V:-}" in
    1) RES=PASS; DET="dmesg_restrict=1 (dmesg solo con privilegios)" ;;
    0) RES=FAIL; DET="dmesg_restrict=0 (cualquiera lee el buffer del kernel)" ;;
    *) RES=SKIP; DET="no legible" ;;
esac
report dmesg-restrict

# =========================================================== 8. kptr_restrict
V="$(cat /proc/sys/kernel/kptr_restrict 2>/dev/null)"
case "${V:-}" in
    2) RES=PASS; DET="kptr_restrict=2 (punteros siempre ocultos)" ;;
    1) RES=PASS; DET="kptr_restrict=1 (ocultos sin CAP_SYSLOG)" ;;
    0) RES=FAIL; DET="kptr_restrict=0 (punteros visibles)" ;;
    *) RES=SKIP; DET="no legible" ;;
esac
report kptr-restrict

# ============================================================= 9. ptrace_scope
V="$(cat /proc/sys/kernel/yama/ptrace_scope 2>/dev/null)"
case "${V:-}" in
    0) RES=FAIL; DET="yama/ptrace_scope=0 (ptrace libre entre procesos)" ;;
    1|2|3) RES=PASS; DET="yama/ptrace_scope=$V" ;;
    *) RES=SKIP; DET="no legible (Yama no presente?)" ;;
esac
report ptrace-scope

# ================================================= 10. unprivileged_bpf_disabled
V="$(cat /proc/sys/kernel/unprivileged_bpf_disabled 2>/dev/null)"
case "${V:-}" in
    2) RES=PASS; DET="unprivileged_bpf_disabled=2 (deshabilitado permanente)" ;;
    1) RES=PASS; DET="unprivileged_bpf_disabled=1 (deshabilitado)" ;;
    0) RES=FAIL; DET="unprivileged_bpf_disabled=0 (BPF sin privilegios permitido)" ;;
    *) RES=SKIP; DET="no legible" ;;
esac
report bpf-unpriv

# ================================================================ 11. Lockdown
LOCKDOWN_RAW="$(cat /sys/kernel/security/lockdown 2>/dev/null || true)"
LOCKDOWN_ACTIVE="$(printf '%s\n' "$LOCKDOWN_RAW" | sed -n 's/.*\[\([^]]*\)\].*/\1/p')"
[ -n "$LOCKDOWN_ACTIVE" ] || LOCKDOWN_ACTIVE="?"
case "$LOCKDOWN_ACTIVE" in
    integrity|confidentiality) RES=PASS; DET="modo $LOCKDOWN_ACTIVE" ;;
    none) RES=FAIL; DET="modo none (lockdown desactivado)" ;;
    *) RES=SKIP; DET="interfaz /sys/kernel/security/lockdown no disponible" ;;
esac
report lockdown

# ======================================================== 12. Mitigaciones CPU
CV_TOTAL=0; CV_NA=0; CV_MIT=0; CV_BAD=0
CV_BAD_NAMES=""
for f in /sys/devices/system/cpu/vulnerabilities/*; do
    [ -r "$f" ] || continue
    CV_TOTAL=$((CV_TOTAL + 1))
    NAME="${f##*/}"
    ST="$(cat "$f" 2>/dev/null)"
    case "$ST" in
        *"Not affected"*) CV_NA=$((CV_NA + 1)) ;;
        *Mitigation*) CV_MIT=$((CV_MIT + 1)) ;;
        *)
            CV_BAD=$((CV_BAD + 1))
            CV_BAD_NAMES="$CV_BAD_NAMES $NAME"
            ;;
    esac
done
if [ "$CV_TOTAL" -eq 0 ]; then
    RES=SKIP; DET="sin /sys/devices/system/cpu/vulnerabilities"
elif [ "$CV_BAD" -eq 0 ]; then
    RES=PASS
    DET="$CV_TOTAL archivos: $CV_NA no afectados, $CV_MIT mitigados, 0 vulnerables"
else
    RES=FAIL
    DET="$CV_TOTAL archivos: $CV_NA no afectados, $CV_MIT mitigados, $CV_BAD vulnerables/desconocidos:$CV_BAD_NAMES"
fi
report cpu-mitigations

# ===================================================================== 13. W^X
RES=SKIP
DET=""
if [ -n "$KLOG" ]; then
    WLINE="$(printf '%s\n' "$KLOG" | grep -E 'W\+X|W.X mappings' | head -n 1)"
    if [ -n "$WLINE" ]; then
        case "$WLINE" in
            *"no W+X pages found"*) RES=PASS ;;
            *"W+X pages found"*) RES=FAIL ;;
            *) RES=SKIP ;;
        esac
        DET="$WLINE"
    fi
fi
if [ "$RES" = SKIP ] && [ -z "${WLINE:-}" ]; then
    DW="$(cfg CONFIG_DEBUG_WX)"; [ -n "$DW" ] || DW="?"
    DET="sin mensaje DEBUG_WX en el log; no verificable sin privilegios (CONFIG_DEBUG_WX=$DW)"
fi
report wx

# ==================================================== 14. Politica de modulos
MOD_DIS="$(cat /proc/sys/kernel/modules_disabled 2>/dev/null)"
SIG_ENF="$(cat /sys/module/module/parameters/sig_enforce 2>/dev/null)"
[ -n "${MOD_DIS:-}" ] || MOD_DIS="?"
[ -n "${SIG_ENF:-}" ] || SIG_ENF="?"
if [ "$MOD_DIS" = "1" ] || [ "$SIG_ENF" = "Y" ] \
   || [ "$LOCKDOWN_ACTIVE" = "integrity" ] || [ "$LOCKDOWN_ACTIVE" = "confidentiality" ]; then
    RES=PASS
else
    RES=FAIL
fi
DET="modules_disabled=$MOD_DIS sig_enforce=$SIG_ENF lockdown=$LOCKDOWN_ACTIVE"
report module-policy

# ================================================================ informacion
printf '\n== Informacion adicional (no puntuada) ==\n'
printf 'LSMs: %s\n' "$(cat /sys/kernel/security/lsm 2>/dev/null || echo '?')"
printf 'perf_event_paranoid: %s\n' "$(cat /proc/sys/kernel/perf_event_paranoid 2>/dev/null || echo '?')"
printf 'Seccomp (este proceso): %s | CONFIG_SECCOMP=%s CONFIG_SECCOMP_FILTER=%s\n' \
    "$(grep '^Seccomp:' /proc/self/status 2>/dev/null | head -n 1 | sed 's/^Seccomp:[[:space:]]*//')" \
    "$(cfg CONFIG_SECCOMP)" "$(cfg CONFIG_SECCOMP_FILTER)"
printf 'Slab: FREELIST_HARDENED=%s FREELIST_RANDOM=%s HARDENED_USERCOPY=%s INIT_ON_ALLOC=%s INIT_ON_FREE=%s\n' \
    "$(cfg CONFIG_SLAB_FREELIST_HARDENED)" "$(cfg CONFIG_SLAB_FREELIST_RANDOM)" \
    "$(cfg CONFIG_HARDENED_USERCOPY)" "$(cfg CONFIG_INIT_ON_ALLOC_DEFAULT_ON)" \
    "$(cfg CONFIG_INIT_ON_FREE_DEFAULT_ON)"
if [ -e /sys/kernel/slab/kmalloc-8/sanity_checks ]; then
    if [ -r /sys/kernel/slab/kmalloc-8/sanity_checks ]; then
        printf 'SLUB debug (kmalloc-8): sanity_checks=%s\n' \
            "$(cat /sys/kernel/slab/kmalloc-8/sanity_checks 2>/dev/null)"
    else
        printf 'SLUB debug (kmalloc-8): atributos poison/red_zone/sanity_checks presentes pero solo root (0400)\n'
    fi
fi
printf 'Modulos: sig_enforce=%s modules_disabled=%s CONFIG_MODULE_SIG_FORCE=%s\n' \
    "$SIG_ENF" "$MOD_DIS" "$(cfg CONFIG_MODULE_SIG_FORCE)"
printf 'Mitigaciones (detalle):\n'
for f in /sys/devices/system/cpu/vulnerabilities/*; do
    [ -r "$f" ] || continue
    printf '  %-28s %s\n' "${f##*/}:" "$(cat "$f" 2>/dev/null)"
done

# =================================================================== resumen
EVAL=$((PASS_N + FAIL_N))
printf '\nResumen: %d/%d PASS' "$PASS_N" "$EVAL"
[ "$SKIP_N" -gt 0 ] && printf ' (SKIP: %d)' "$SKIP_N"
[ "$FAIL_N" -gt 0 ] && printf ' (FAIL: %d)' "$FAIL_N"
printf ' -- %d checks\n' "$TOTAL"
[ -n "$FAIL_NAMES" ] && printf 'FAIL:%s\n' "$FAIL_NAMES"
[ -n "$SKIP_NAMES" ] && printf 'SKIP:%s\n' "$SKIP_NAMES"

if [ "$FAIL_N" -gt 0 ]; then
    exit 1
fi
exit 0
