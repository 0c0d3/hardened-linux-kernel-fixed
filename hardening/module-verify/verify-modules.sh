#!/usr/bin/env bash
# verify-modules.sh
# Verificación de SOLO LECTURA del estado de firmas de los módulos cargados
# en el kernel en ejecución.
#
# Uso:
#   ./verify-modules.sh          # inspecciona el kernel en ejecución
#   ./verify-modules.sh -h       # ayuda
#
# Códigos de salida:
#   0  todos los módulos cargados están firmados y sin taint de módulo no firmado
#   1  hay módulos no firmados (o no verificables) y/o taint por módulo no firmado
#   2  no se pudo inspeccionar el sistema
#   3  uso incorrecto
#
# El script NO escribe nada en el sistema: solo lee /proc, /sys y consulta
# modinfo. No carga ni descarga módulos, no modifica parámetros del kernel.

set -u

TAINT_PROPRIETARY_BIT=0
TAINT_OOT_BIT=12
TAINT_UNSIGNED_BIT=13

usage() {
  cat <<'EOF'
Uso: verify-modules.sh [OPCIÓN]

Verifica, sin modificar nada, que los módulos cargados en el kernel en
ejecución estén firmados, y reporta el estado de taint del kernel.

Opciones:
  -h, --help   muestra esta ayuda

Códigos de salida:
  0  todos los módulos cargados están firmados y sin taint de módulo no firmado
  1  hay módulos no firmados/no verificables o taint por módulo no firmado
  2  no se pudo inspeccionar el sistema
  3  uso incorrecto

Solo lectura: no carga/descarga módulos ni cambia parámetros del kernel.
EOF
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
  "") ;;
  *) usage >&2; exit 3 ;;
esac

command -v modinfo >/dev/null 2>&1 || { echo "ERROR: falta modinfo (paquete kmod)" >&2; exit 2; }
[ -r /proc/modules ] || { echo "ERROR: no se puede leer /proc/modules" >&2; exit 2; }

KREL=$(uname -r)
TAINTED=$(cat /proc/sys/kernel/tainted 2>/dev/null || echo 0)
MODULES_DISABLED=$(cat /proc/sys/kernel/modules_disabled 2>/dev/null || echo "n/d")
LOADED=$(wc -l < /proc/modules)

decode_taint() {
  local value=$1 bit found=0
  local -a names=(
    "módulo propietario (P)"
    "módulo cargado a la fuerza (F)"
    "descarga forzada de módulo (S)"
    "machine check (M)"
    "página defectuosa (B)"
    "taint solicitado por el usuario (U)"
    "kernel murió / oops (D)"
    "tabla ACPI sobrescrita (A)"
    "warning / softlockup (W)"
    "livepatch (C)"
    "módulo auxiliar (I)"
    "driver de staging (K)"
    "módulo out-of-tree (O)"
    "módulo sin firmar (E)"
    "technology preview (L)"
  )
  for bit in "${!names[@]}"; do
    if (( value & (1 << bit) )); then
      printf '  bit %-2d = %s\n' "$bit" "${names[$bit]}"
      found=1
    fi
  done
  if (( found == 0 )); then
    echo "  (sin taint)"
  fi
  if (( value >> 15 )); then
    printf '  bits >= 15 = 0x%x (sin decodificar)\n' "$(( value >> 15 ))"
  fi
}

echo "== verify-modules.sh (solo lectura) =="
printf 'Kernel en ejecución : %s\n' "$KREL"
printf 'Módulos cargados    : %s\n' "$LOADED"
printf 'modules_disabled    : %s\n' "$MODULES_DISABLED"
printf 'Tainted             : %s (0x%x)\n' "$TAINTED" "$TAINTED"

echo
echo "== Taint del kernel (bits) =="
decode_taint "$TAINTED"

echo
echo "== Módulos cargados: firma y taint por módulo =="
printf '%-32s %-12s %-8s %-8s %s\n' "MÓDULO" "FIRMA" "SIG_ID" "SIG_KEY" "TAINT"

declare -a unsigned_modules=() unknown_modules=() tainted_E_modules=()
signed_count=0
unsigned_count=0
unknown_count=0

while read -r name _rest; do
  [ -n "${name:-}" ] || continue

  taint=""
  if [ -r "/sys/module/$name/taint" ]; then
    taint=$(cat "/sys/module/$name/taint" 2>/dev/null || true)
  fi

  state="NO"
  sig_id=""
  sig_key=""
  if ! sig_id=$(modinfo -F sig_id -- "$name" 2>/dev/null); then
    state="DESCONOCIDO"
  else
    sig_key=$(modinfo -F sig_key -- "$name" 2>/dev/null || true)
    if [ -n "$sig_id" ] || [ -n "$sig_key" ]; then
      state="SÍ"
    fi
  fi

  case "$state" in
    "SÍ") signed_count=$((signed_count + 1)) ;;
    "NO") unsigned_count=$((unsigned_count + 1)); unsigned_modules+=("$name") ;;
    *)    unknown_count=$((unknown_count + 1)); unknown_modules+=("$name") ;;
  esac

  case "$taint" in
    *E*) tainted_E_modules+=("$name") ;;
  esac

  printf '%-32s %-12s %-8s %-8s %s\n' "$name" "$state" "${sig_id:--}" "${sig_key:--}" "${taint:--}"
done < /proc/modules

echo
echo "== Resumen =="
printf 'Firmados               : %d\n' "$signed_count"
printf 'No firmados            : %d\n' "$unsigned_count"
printf 'No verificables        : %d\n' "$unknown_count"
printf 'Con taint E (no firma) : %d\n' "${#tainted_E_modules[@]}"

if (( ${#unsigned_modules[@]} > 0 )); then
  echo
  echo "== Módulos NO firmados (${#unsigned_modules[@]}) =="
  printf '%s\n' "${unsigned_modules[@]}" | paste -sd ' ' - | fold -s -w 100
fi

if (( ${#unknown_modules[@]} > 0 )); then
  echo
  echo "== Módulos NO verificables: sin archivo .ko localizado (${#unknown_modules[@]}) =="
  printf '%s\n' "${unknown_modules[@]}" | paste -sd ' ' - | fold -s -w 100
fi

if [ "$MODULES_DISABLED" = "1" ]; then
  echo
  echo "NOTA: modules_disabled=1: no se pueden cargar módulos nuevos hasta reiniciar."
  echo "      Esto rompe hotplug (USB nuevo, impresora, wifi, bluetooth, etc.)."
fi

taint_unsigned=$(( TAINTED & (1 << TAINT_UNSIGNED_BIT) ))
taint_oot=$(( TAINTED & (1 << TAINT_OOT_BIT) ))
taint_prop=$(( TAINTED & (1 << TAINT_PROPRIETARY_BIT) ))

exit_code=0
if (( unsigned_count > 0 || unknown_count > 0 )); then
  exit_code=1
fi
if (( taint_unsigned != 0 )); then
  exit_code=1
fi
if (( ${#tainted_E_modules[@]} > 0 )); then
  exit_code=1
fi

echo
if (( exit_code == 0 )); then
  echo "RESULTADO: OK - todos los módulos cargados están firmados y sin taint E."
else
  echo "RESULTADO: FALLO - hay módulos sin firma y/o taint por módulo no firmado."
fi
if (( taint_prop != 0 || taint_oot != 0 )); then
  echo "  (el kernel además está tainted por módulo propietario y/o out-of-tree;"
  echo "   eso no lo limpia la firma de módulos, solo descargar esos módulos)"
fi
exit "$exit_code"
