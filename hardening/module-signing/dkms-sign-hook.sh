#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
#
# dkms-sign-hook.sh - sign the modules DKMS has just built (POST_BUILD hook).
#
# DKMS runs a POST_BUILD hook with the build directory as the current
# directory, so this script signs every *.ko found below $PWD. It can also be
# run by hand after `dkms build`:
#
#   dkms-sign-hook.sh [kernel-release]
#
# The kernel release defaults to $kernelver (set by DKMS when the hook is
# declared as POST_BUILD="dkms-sign-hook.sh $kernelver") and then to uname -r.
#
# Installation is documented in module-signing-plan.md; the short version:
#
#   sudo install -m 755 dkms-sign-hook.sh /usr/src/nvidia-<version>/
#   echo 'POST_BUILD="dkms-sign-hook.sh $kernelver"' | \
#       sudo tee /etc/dkms/nvidia.conf
#
# Environment overrides:
#   MODULE_SIGN_KEY, MODULE_SIGN_CERT, MODULE_SIG_HASH, SIGN_FILE,
#   DKMS_MODULE (default: nvidia), DKMS_TREE (default: /var/lib/dkms),
#   STRICT (1|0|auto).
#
# Only uncompressed *.ko files are handled: DKMS always builds modules
# uncompressed. For the installed tree (which may be *.ko.zst) use
# sign-modules.sh.
#
# STRICT=auto means: fail if the target kernel has CONFIG_MODULE_SIG_FORCE=y
# and nothing could be signed. With enforcement on, an unsigned NVIDIA module
# means no graphics at all, so failing the build early is safer.

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

die() { echo "error: $*" >&2; exit 1; }
warn() { echo "warning: $*" >&2; }
info() { echo "==> $*"; }

KVER="${1:-${kernelver:-$(uname -r)}}"
DKMS_MODULE="${DKMS_MODULE:-nvidia}"
DKMS_TREE="${DKMS_TREE:-/var/lib/dkms}"
STRICT="${STRICT:-auto}"
HASH="${MODULE_SIG_HASH:-}"
SIGN_FILE="${SIGN_FILE:-}"

# --- key and certificate ----------------------------------------------------
first_existing() {
    local f
    for f in "$@"; do
        if [ -f "$f" ]; then printf '%s\n' "$f"; return 0; fi
    done
    return 1
}

KEY="${MODULE_SIGN_KEY:-}"
if [ -z "$KEY" ]; then
    KEY="$(first_existing \
        "$SCRIPT_DIR/keys/module-signing.key" \
        "/var/lib/dkms/module-signing/module-signing.key" \
        "/etc/dkms/module-signing/module-signing.key")" \
        || die "private key not found (set MODULE_SIGN_KEY; see module-signing-plan.md)"
fi

CERT="${MODULE_SIGN_CERT:-}"
if [ -z "$CERT" ]; then
    CERT="$(first_existing \
        "$SCRIPT_DIR/keys/module-signing.crt" \
        "/var/lib/dkms/module-signing/module-signing.crt" \
        "/etc/dkms/module-signing/module-signing.crt")" \
        || die "certificate not found (set MODULE_SIGN_CERT; see module-signing-plan.md)"
fi

[ -r "$KEY" ] || die "private key not readable: $KEY"

key_mode="$(stat -c '%a' "$KEY" 2>/dev/null || echo '?')"
case "$key_mode" in
    600|400) ;;
    *) warn "private key $KEY has mode $key_mode; recommended: chmod 600" ;;
esac

# --- kernel config: hash algorithm and enforcement --------------------------
KCONFIG=""
for f in "/boot/config-$KVER" "/lib/modules/$KVER/build/.config"; do
    if [ -r "$f" ]; then KCONFIG="$f"; break; fi
done

ENFORCED=0
if [ -n "$KCONFIG" ]; then
    if [ -z "$HASH" ]; then
        HASH="$(sed -n 's/^CONFIG_MODULE_SIG_HASH="\(.*\)"/\1/p' "$KCONFIG" | head -1)"
    fi
    if grep -q '^CONFIG_MODULE_SIG_FORCE=y' "$KCONFIG"; then
        ENFORCED=1
    fi
fi
HASH="${HASH:-sha512}"

case "$STRICT" in
    1|yes|true)  STRICT_ON=1 ;;
    0|no|false)  STRICT_ON=0 ;;
    *)           STRICT_ON="$ENFORCED" ;;
esac

# --- sign-file --------------------------------------------------------------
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
    SIGN_FILE="$(find_sign_file)" || die "sign-file not found; pass it in SIGN_FILE"
fi
[ -x "$SIGN_FILE" ] || die "sign-file is not executable: $SIGN_FILE"

# --- certificate common name ------------------------------------------------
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

# --- collect modules --------------------------------------------------------
declare -A seen=()
MODULES=()

add_dir() {
    local d="$1" f
    [ -d "$d" ] || return 0
    while IFS= read -r -d '' f; do
        if [ -z "${seen[$f]:-}" ]; then
            seen[$f]=1
            MODULES+=("$f")
        fi
    done < <(find "$d" -maxdepth 4 -type f -name '*.ko' -print0 2>/dev/null)
}

# POST_BUILD runs inside $DKMS_TREE/<module>/<version>/build.
case "$PWD" in
    "$DKMS_TREE"/*|/var/lib/dkms/*) add_dir "$PWD" ;;
esac

# Per-kernel module staging tree and the installed copies (rebuild case).
for d in "$DKMS_TREE"/"$DKMS_MODULE"/*/"$KVER"/*/module; do
    add_dir "$d"
done
add_dir "/lib/modules/$KVER/updates/dkms"

info "kernel release : $KVER"
info "signing key    : $KEY"
info "certificate    : $CERT"
info "sign-file      : $SIGN_FILE"
info "digest         : $HASH"
info "modules found  : ${#MODULES[@]}"
if [ "$ENFORCED" -eq 1 ]; then
    info "kernel enforces module signatures (CONFIG_MODULE_SIG_FORCE=y)"
fi

if [ "${#MODULES[@]}" -eq 0 ]; then
    if [ "$STRICT_ON" -eq 1 ]; then
        die "no modules found to sign for $KVER (signatures are enforced)"
    fi
    warn "no modules found to sign for $KVER"
    exit 0
fi

# --- sign and verify --------------------------------------------------------
sign_module() {
    local m="$1" mode sig signer
    mode="$(stat -c '%a' "$m")"
    if ! "$SIGN_FILE" "$HASH" "$KEY" "$CERT" "$m"; then
        echo "FAIL  $m: sign-file failed" >&2
        return 1
    fi
    chmod "$mode" "$m"
    sig="$(modinfo -F signature -- "$m" 2>/dev/null || true)"
    if [ -z "$sig" ]; then
        echo "FAIL  $m: no signature after signing" >&2
        return 1
    fi
    if [ -n "$CN" ]; then
        signer="$(modinfo -F signer -- "$m" 2>/dev/null || true)"
        if [ "$signer" != "$CN" ]; then
            echo "FAIL  $m: signed by '$signer', expected '$CN'" >&2
            return 1
        fi
    fi
    return 0
}

signed=0
skipped=0
failed=0
for m in "${MODULES[@]}"; do
    if [ -n "$CN" ] && [ "$(modinfo -F signer -- "$m" 2>/dev/null || true)" = "$CN" ]; then
        skipped=$((skipped + 1))
        continue
    fi
    if sign_module "$m"; then
        signed=$((signed + 1))
        echo "signed  $m"
    else
        failed=$((failed + 1))
    fi
done

echo
echo "dkms-sign-hook: kernel=$KVER signed=$signed skipped=$skipped failed=$failed"

[ "$failed" -eq 0 ] || exit 1
exit 0
