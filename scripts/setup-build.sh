#!/usr/bin/env bash
# Arranca la construccion de LineageOS 24.0 para malmo: repo init + manifest + sync + assets.
#
# Uso:   ./scripts/setup-build.sh                 # TREE=~/android/lineage
#        TREE=/ruta/lineage JOBS=8 ./scripts/setup-build.sh
#        SKIP_SYNC=1 ./scripts/setup-build.sh      # solo init + manifest + assets
set -euo pipefail

TREE=${TREE:-$HOME/android/lineage}
JOBS=${JOBS:-$(nproc)}
MANIFEST_REPO=${MANIFEST_REPO:-https://github.com/Pannacotta-coder/malmo-lineage.git}
HERE=$(cd -- "$(dirname -- "$0")/.." && pwd)   # raiz de malmo-lineage

command -v repo >/dev/null || { echo "Falta el comando repo" >&2; exit 1; }

mkdir -p "$TREE"
cd "$TREE"

echo "== repo init (LineageOS 24.0)"
LFS=""
command -v git-lfs >/dev/null && LFS="--git-lfs"
repo init -u https://github.com/LineageOS/android.git -b lineage-24.0 $LFS

echo "== manifest de malmo"
mkdir -p .repo/local_manifests
cp "$HERE/local_manifests/malmo.xml" .repo/local_manifests/malmo.xml
rm -f .repo/local_manifests/sedona61-hal.xml

if [ "${SKIP_SYNC:-0}" != 1 ]; then
    echo "== repo sync -c -j$JOBS"
    repo sync -c -j"$JOBS" --force-sync --no-clone-bundle
fi

echo "== assets del release malmo-v1"
TOP="$TREE" "$HERE/scripts/fetch-assets.sh"

cat <<MSG

== Listo. Para compilar:
    cd $TREE
    source build/envsetup.sh
    breakfast malmo
    mka bacon

(o usa $HERE/scripts/compilar-malmo.sh)
MSG
