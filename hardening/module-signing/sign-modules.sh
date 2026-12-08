#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# sign-modules.sh - (re)sign every module of an installed kernel with the
# project's module-signing key and verify the result with modinfo.
#
# Why: a kernel built with CONFIG_MODULE_SIG_FORCE=y refuses to load any
# module not signed by a key it trusts (the key compiled in at build time
# through CONFIG_MODULE_SIG_KEY). Anything that rewrites a module after the
# build - `strip`, DKMS rebuilds, copying files around - invalidates the
# signature, so this script re-signs and verifies the whole tree.
#
# Idempotent: modules already signed by the configured certificate are
# skipped unless --force is given.
#
# Usage:
#   sign-modules.sh [-k <release>] [-d <dir>] [-K <key>] [-C <cert>]
#                   [-s <sign-file>] [-H <hash>] [-f] [-n] [-i] [-h]
#
#   -k <release>    kernel release              (default: uname -r)
#   -d <dir>        module tree                (default: /lib/modules/<release>)
#   -K <key>        private key                 (default: keys/module-signing.key)
#   -C <cert>       certificate               (default: keys/module-signing.crt)
#   -s <sign-file>  kernel sign-file helper    (default: autodetect)
#   -H <hash>       digest algorithm           (default: sha512)
#   -f              re-sign even if already signed by us
#   -n              dry run (list what would be signed)
#   -i              run update-initramfs -u -k <release> when done
#   -h              show this help
#
# Environment overrides: MODULE_SIGN_KEY, MODULE_SIGN_CERT, MODULE_SIG_HASH,
# SIGN_FILE, KVER.
#
# The script runs as root (the module tree is root-owned).

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

die() { echo "error: $*" >&2; exit 1; }
warn() { echo "warning: $*" >&2; }
info() { echo "==> $*"; }

usage() {
    sed -n '/^# Usage:/,/^# The script runs as root/p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

KVER="${KVER:-$(uname -r)}"
MODDIR=""
KEY="${MODULE_SIGN_KEY:-}"
CERT="${MODULE_SIGN_CERT:-}"
SIGN_FILE="${SIGN_FILE:-}"
HASH="${MODULE_SIG_HASH:-sha512}"
FORCE=0
DRY_RUN=0
UPDATE_INITRAMFS=0

while getopts ":k:d:K:C:s:H:fnih" opt; do
    case "$opt" in
        k) KVER="$OPTARG" ;;
        d) MODDIR="$OPTARG" ;;
        K) KEY="$OPTARG" ;;
        C) CERT="$OPTARG" ;;
        s) SIGN_FILE="$OPTARG" ;;
        H) HASH="$OPTARG" ;;
        f) FORCE=1 ;;
        n) DRY_RUN=1 ;;
        i) UPDATE_INITRAMFS=1 ;;
        h) usage; exit 0 ;;
        :) die "option -$OPTARG requires an argument" ;;
        \?) die "unknown option -$OPTARG (try -h)" ;;
    esac
done
shift $((OPTIND - 1))
[ "$#" -eq 0 ] || die "unexpected argument: $1 (try -h)"

MODDIR="${MODDIR:-/lib/modules/$KVER}"
KEY="${KEY:-$SCRIPT_DIR/keys/module-signing.key}"
CERT="${CERT:-$SCRIPT_DIR/keys/module-signing.crt}"

[ -d "$MODDIR" ] || die "module directory not found: $MODDIR"
[ -f "$KEY" ] || die "private key not found: $KEY (see module-signing-plan.md)"
[ -f "$CERT" ] || die "certificate not found: $CERT (see module-signing-plan.md)"
[ -r "$KEY" ] || die "private key not readable: $KEY"

if [ "$DRY_RUN" -eq 0 ] && [ ! -w "$MODDIR" ]; then
    die "module tree is not writable: $MODDIR (run as root)"
fi

key_mode="$(stat -c '%a' "$KEY" 2>/dev/null || echo '?')"
case "$key_mode" in
    600|400) ;;
    *) warn "private key $KEY has mode $key_mode; recommended: chmod 600" ;;
esac

# --- locate the kernel sign-file helper -------------------------------------
find_sign_file() {
    local candidate
    for candidate in \
        "/lib/modules/$KVER/build/scripts/sign-file" \
        "/usr/src/linux-headers-$KVER/scripts/sign-file" \
        "$(command -v kmodsign 2>/dev/null || true)"
    do
        if [ -n "$candidate" ] && [ -x "$candidate" ]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    return 1
}

if [ -z "$SIGN_FILE" ]; then
    SIGN_FILE="$(find_sign_file)" || die "sign-file not found; pass it with -s (e.g. /usr/src/linux-headers-$KVER/scripts/sign-file)"
fi
[ -x "$SIGN_FILE" ] || die "sign-file is not executable: $SIGN_FILE"

# --- kernel config sanity checks -------------------------------------------
KCONFIG=""
for f in "/boot/config-$KVER" "/lib/modules/$KVER/build/.config"; do
    if [ -r "$f" ]; then KCONFIG="$f"; break; fi
done
if [ -n "$KCONFIG" ]; then
    cfg_hash="$(sed -n 's/^CONFIG_MODULE_SIG_HASH="\(.*\)"/\1/p' "$KCONFIG" | head -1)"
    if [ -n "$cfg_hash" ] && [ "$cfg_hash" != "$HASH" ]; then
        warn "kernel config uses CONFIG_MODULE_SIG_HASH=\"$cfg_hash\" but signing with $HASH"
    fi
    if grep -q '^CONFIG_MODULE_SIG_FORCE=y' "$KCONFIG"; then
        info "target kernel enforces module signatures (CONFIG_MODULE_SIG_FORCE=y)"
    else
        info "target kernel does not enforce signatures (CONFIG_MODULE_SIG_FORCE is not set)"
    fi
fi

# --- certificate common name (used to recognise our own signatures) --------
cert_cn() {
    local cn
    cn="$(openssl x509 -in "$CERT" -noout -subject -nameopt multiline 2>/dev/null \
          | sed -n 's/^ *commonName *= *//p' | head -1)" || cn=""
    if [ -z "$cn" ]; then
        cn="$(openssl x509 -inform DER -in "$CERT" -noout -subject -nameopt multiline 2>/dev/null \
              | sed -n 's/^ *commonName *= *//p' | head -1)" || cn=""
    fi
    printf '%s\n' "$cn"
}

CN="$(cert_cn)"
if [ -z "$CN" ]; then
    warn "could not read the certificate CN; already-signed modules will be skipped without key comparison"
fi

module_sig() { modinfo -F signature -- "$1" 2>/dev/null || true; }
module_signer() { modinfo -F signer -- "$1" 2>/dev/null || true; }

already_signed() {
    local m="$1" sig
    sig="$(module_sig "$m")"
    [ -n "$sig" ] || return 1
    [ -z "$CN" ] && return 0
    [ "$(module_signer "$m")" = "$CN" ]
}

verify_module() {
    local m="$1" sig signer
    sig="$(module_sig "$m")"
    if [ -z "$sig" ]; then
        echo "FAIL  $m: no signature (modinfo -F signature is empty)" >&2
        return 1
    fi
    if [ -n "$CN" ]; then
        signer="$(module_signer "$m")"
        if [ "$signer" != "$CN" ]; then
            echo "FAIL  $m: signed by '$signer', expected '$CN'" >&2
            return 1
        fi
    fi
    return 0
}

# --- signing helpers --------------------------------------------------------
TMPMOD=""
cleanup() { [ -n "$TMPMOD" ] && rm -rf "$TMPMOD"; }
trap cleanup EXIT

ensure_tmp() {
    if [ -z "$TMPMOD" ]; then
        TMPMOD="$(mktemp -d "${TMPDIR:-/tmp}/sign-modules.XXXXXX")"
    fi
}

decompress() {
    case "$1" in
        gz)  gzip -dc -- "$2" ;;
        xz)  xz -dc -- "$2" ;;
        zst) zstd -q -dc -- "$2" ;;
        *) return 1 ;;
    esac
}

compress() {
    case "$1" in
        gz)  gzip -n -c "$2" ;;
        xz)  xz -c "$2" ;;
        zst) zstd -q -c "$2" ;;
        *) return 1 ;;
    esac
}

check_tool() {
    command -v "$1" >/dev/null 2>&1 || die "required tool not found: $1"
}

run_sign_file() {
    "$SIGN_FILE" "$HASH" "$KEY" "$CERT" "$1"
}

SIGNED=0
SKIPPED=0
FAILED=0
WOULD=0

sign_one() {
    local m="$1" ext="" tmp="" new="" mode

    case "$m" in
        *.ko) ;;
        *.ko.gz) ext=gz ;;
        *.ko.xz) ext=xz ;;
        *.ko.zst) ext=zst ;;
        *) return 0 ;;
    esac

    if [ "$FORCE" -eq 0 ] && already_signed "$m"; then
        SKIPPED=$((SKIPPED + 1))
        return 0
    fi

    if [ "$DRY_RUN" -eq 1 ]; then
        echo "would sign  $m"
        WOULD=$((WOULD + 1))
        return 0
    fi

    mode="$(stat -c '%a' "$m")"

    if [ -n "$ext" ]; then
        case "$ext" in
            gz)  check_tool gzip ;;
            xz)  check_tool xz ;;
            zst) check_tool zstd ;;
        esac
        ensure_tmp
        tmp="$TMPMOD/mod.$$.$RANDOM.ko"
        if ! decompress "$ext" "$m" >"$tmp"; then
            echo "FAIL  $m: could not decompress" >&2
            FAILED=$((FAILED + 1))
            return 1
        fi
        if ! run_sign_file "$tmp"; then
            echo "FAIL  $m: sign-file failed" >&2
            FAILED=$((FAILED + 1))
            return 1
        fi
        if ! verify_module "$tmp"; then
            FAILED=$((FAILED + 1))
            return 1
        fi
        new="$m.new.$$"
        if ! compress "$ext" "$tmp" >"$new"; then
            echo "FAIL  $m: could not recompress" >&2
            rm -f "$new"
            FAILED=$((FAILED + 1))
            return 1
        fi
        chmod "$mode" "$new"
        mv -f "$new" "$m"
        rm -f "$tmp"
    else
        if ! run_sign_file "$m"; then
            echo "FAIL  $m: sign-file failed" >&2
            FAILED=$((FAILED + 1))
            return 1
        fi
        chmod "$mode" "$m"
    fi

    if ! verify_module "$m"; then
        FAILED=$((FAILED + 1))
        return 1
    fi
    SIGNED=$((SIGNED + 1))
    return 0
}

# --- main -------------------------------------------------------------------
info "kernel release : $KVER"
info "module tree    : $MODDIR"
info "signing key    : $KEY"
info "certificate    : $CERT"
info "sign-file      : $SIGN_FILE"
info "digest         : $HASH"

modules=()
while IFS= read -r -d '' m; do
    modules+=("$m")
done < <(find "$MODDIR" -type f \
            \( -name '*.ko' -o -name '*.ko.gz' -o -name '*.ko.xz' -o -name '*.ko.zst' \) \
            -print0 | sort -z)

[ "${#modules[@]}" -gt 0 ] || die "no modules found under $MODDIR"

for m in "${modules[@]}"; do
    if ! sign_one "$m"; then
        : # failure already reported and counted
    fi
done

echo
if [ "$DRY_RUN" -eq 1 ]; then
    echo "dry run: $WOULD module(s) would be signed, $SKIPPED already signed"
else
    echo "signed: $SIGNED  skipped (already signed): $SKIPPED  failed: $FAILED"
fi

[ "$FAILED" -eq 0 ] || exit 1

if [ "$UPDATE_INITRAMFS" -eq 1 ]; then
    [ "$DRY_RUN" -eq 0 ] || die "-i cannot be combined with -n"
    command -v update-initramfs >/dev/null 2>&1 || die "update-initramfs not found"
    info "regenerating initramfs for $KVER (signed copies must be the ones that boot)"
    update-initramfs -u -k "$KVER"
fi
