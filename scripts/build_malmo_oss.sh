#!/usr/bin/env bash
# Compila el kernel OSS de malmo desde el source de Motorola 6.1.145 (dump de stock).
# Genera solo el Image; los modulos prebuilt de stock se siguen usando (misma KMI).
#
# Uso:   ./build_malmo_oss.sh
# Vars:  KSRC (source), LLVM (clang), OUT (salida), JOBS, STOCK_IMG (para comparar)
set -euo pipefail

KSRC=${KSRC:-/home/ivan/malmo-dump/kernel-msm-MMI-W1UOS36H.35-39-7}
LLVM=${LLVM:-/home/ivan/android/lineage/prebuilts/clang/host/linux-x86/clang-r547379/bin}
OUT=${OUT:-/home/ivan/malmo-kbuild/oss}
JOBS=${JOBS:-$(nproc)}
STOCK_IMG=${STOCK_IMG:-/home/ivan/android/lineage/device/motorola/malmo-kernel/images/kernel}

for f in "$KSRC/Makefile" "$LLVM/clang"; do
  [[ -e "$f" ]] || { echo "Falta: $f" >&2; exit 1; }
done

mkdir -p "$OUT"
export ARCH=arm64 LLVM="$LLVM/" LLVM_IAS=1 PATH="$LLVM:$PATH"
export KBUILD_BUILD_USER=malmo KBUILD_BUILD_HOST=build
MAKE=(make -C "$KSRC" O="$OUT" -j"$JOBS" LOCALVERSION=)
CFG="$KSRC/arch/arm64/configs"
HERE=$(cd -- "$(dirname -- "$0")" && pwd)

echo "== Configurando (gki + blair + moto-blair + malmo)"
bash "$KSRC/scripts/kconfig/merge_config.sh" -m -O "$OUT" \
    "$CFG/gki_defconfig" \
    "$CFG/vendor/blair_GKI.config" \
    "$CFG/vendor/ext_config/moto-blair.config" \
    "$CFG/vendor/ext_config/moto-blair-malmo.config" \
    "$HERE/moto-blair-malmo-oss.config"
"${MAKE[@]}" olddefconfig

echo "== Compilando Image"
"${MAKE[@]}" Image

REL=$(cat "$OUT/include/config/kernel.release")
echo "kernel.release: $REL"
[[ "$REL" == "6.1.145-android14-11-geaa643a2c0ee-ab14763719" ]] || \
    echo "AVISO: la version no coincide con la de stock" >&2

IMG="$OUT/arch/arm64/boot/Image"
[[ -s "$IMG" ]] || { echo "No se genero $IMG" >&2; exit 1; }
echo "Image: $(stat -c %s "$IMG") bytes"
echo "sha256: $(sha256sum "$IMG" | cut -d' ' -f1)"
if [[ -f "$STOCK_IMG" ]]; then
    echo "stock: $(stat -c %s "$STOCK_IMG") bytes"
    echo "stock sha256: $(sha256sum "$STOCK_IMG" | cut -d' ' -f1)"
fi
