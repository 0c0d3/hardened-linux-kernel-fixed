#!/usr/bin/env bash
# Fetch and verify the upstream kernel source.
set -euo pipefail
VER="${VER:-7.0.14}"
SHA="${SHA:-de9999b784d2293f00d39c62d8f92a08ab8a54bc4e80ffd250a0c09cb07a0f98}"
URL="https://cdn.kernel.org/pub/linux/kernel/v${VER%%.*}.x/linux-${VER}.tar.xz"
TARBALL="linux-${VER}.tar.xz"

for attempt in 1 2 3; do
  [ -f "$TARBALL" ] || curl -fL --retry 3 -o "$TARBALL" "$URL"
  if echo "$SHA  $TARBALL" | sha256sum -c -; then
    break
  fi
  echo "checksum mismatch (truncated download?), retrying" >&2
  rm -f "$TARBALL"
done
echo "$SHA  $TARBALL" | sha256sum -c -

rm -rf "linux-${VER}"
tar -xf "$TARBALL"
cd "linux-${VER}"
echo "source ready in $(pwd)"
