#!/usr/bin/env bash
# Descarga los assets del release malmo-v1 y los coloca en el arbol de LineageOS.
# Uso: TOP=~/android/lineage ./scripts/fetch-assets.sh
set -euo pipefail

TOP=${TOP:-$HOME/android/lineage}
REPO="Pannacotta-coder/malmo-lineage"
TAG="malmo-v1"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

[ -d "$TOP/device/motorola/malmo" ] || {
    echo "No encuentro $TOP/device/motorola/malmo (define TOP=...)" >&2; exit 1; }

bajar() {
    local name=$1
    if command -v gh >/dev/null; then
        gh release download "$TAG" --repo "$REPO" --pattern "$name" --clobber -D "$TMP"
    else
        curl -L --fail -o "$TMP/$name" \
            "https://github.com/$REPO/releases/download/$TAG/$name"
    fi
}

echo "== Blobs del vendor (~1.2 GB)"
bajar vendor-proprietary.tar.gz
mkdir -p "$TOP/vendor/motorola/malmo"
tar -xzf "$TMP/vendor-proprietary.tar.gz" -C "$TOP/vendor/motorola/malmo"

echo "== APK de Moto Camera 5"
bajar MotCamera5-malmo.apk
mkdir -p "$TOP/device/motorola/malmo/camera5"
cp "$TMP/MotCamera5-malmo.apk" "$TOP/device/motorola/malmo/camera5/"

echo "== Kernel prebuilt (Image + modulos DLKM)"
bajar malmo-kernel-prebuilt.tar.gz
tar -xzf "$TMP/malmo-kernel-prebuilt.tar.gz" -C "$TOP/device/motorola"

echo "== Listo"
du -sh "$TOP/vendor/motorola/malmo/proprietary" "$TOP/device/motorola/malmo-kernel"
