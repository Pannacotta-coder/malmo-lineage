#!/usr/bin/env bash
# Compila LineageOS para malmo dentro de un cgroup con MemoryHigh, para que el analisis de
# Soong (12+ GB) se vaya a swap antes de dejar sin RAM al resto del sistema. Sin esto, el
# OOM killer global del kernel mata soong_build cuando la RAM se fragmenta.
#
# Uso (en bash o fish, con Claude cerrado):
#   ~/Descargas/LineageOS-24.0-Unofficial-Malmo/compilar-malmo.sh            -> m bacon
#   ~/Descargas/LineageOS-24.0-Unofficial-Malmo/compilar-malmo.sh fodbridge  -> m fodbridge
#
# Variables opcionales: MEM_HIGH (por defecto 8G), JOBS (por defecto 12).

set -euo pipefail

TOP="$HOME/android/lineage"
MALMO_DT="$TOP/device/motorola/malmo"
MEM_HIGH="${MEM_HIGH:-8G}"
JOBS="${JOBS:-12}"
TARGETS="${*:-bacon}"
LOG="$TOP/out/compilar-malmo-$(date +%Y%m%d-%H%M%S).log"

# ---------------------------------------------------------------------------
# VoLTE: sin config_ims_mmtel_package el framework no enlaza org.codeaurora.ims
# ("registerMmTelCapabilityCallback: registration failed, no ImsService available")
# y las llamadas caen a CS fallback 3G en vez de VoLTE. El overlay y su entrada en
# device.mk se aseguran aqui para que sobrevivan a repo sync o a un arbol limpio.
# ---------------------------------------------------------------------------
OVL="$MALMO_DT/overlay/TelephonyOverlayMalmo"
mkdir -p "$OVL/res/values"

if [ ! -f "$OVL/Android.bp" ]; then
    cat > "$OVL/Android.bp" <<'BP'
//
// SPDX-FileCopyrightText: The LineageOS Project
// SPDX-License-Identifier: Apache-2.0
//

runtime_resource_overlay {
    name: "TelephonyOverlayMalmo",
    vendor: true,
}
BP
fi

if [ ! -f "$OVL/AndroidManifest.xml" ]; then
    cat > "$OVL/AndroidManifest.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<!--
     SPDX-FileCopyrightText: The LineageOS Project
     SPDX-License-Identifier: Apache-2.0
-->
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
          package="com.android.phone.malmo">
    <overlay android:targetPackage="com.android.phone"
             android:isStatic="true" />
</manifest>
XML
fi

if ! grep -q 'org.codeaurora.ims' "$OVL/res/values/config.xml" 2>/dev/null; then
    cat > "$OVL/res/values/config.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<!--
     SPDX-FileCopyrightText: The LineageOS Project
     SPDX-License-Identifier: Apache-2.0
-->
<resources>
    <!-- ImsService de Qualcomm. Sin este valor (vacio por defecto en AOSP), ImsResolver
         no enlaza ningun IMS y el framework se queda sin VoLTE: las llamadas acaban en
         CS fallback 3G. Para RCS haria falta config_ims_rcs_package. -->
    <string name="config_ims_mmtel_package" translatable="false">org.codeaurora.ims</string>
</resources>
XML
fi

if ! grep -q 'TelephonyOverlayMalmo' "$MALMO_DT/device.mk"; then
    python3 - "$MALMO_DT/device.mk" <<'PY'
import pathlib
import sys

ruta = pathlib.Path(sys.argv[1])
texto = ruta.read_text()
ancla = "    FrameworkResOverlayMalmo \\\n"
if ancla in texto:
    texto = texto.replace(ancla, ancla + "    TelephonyOverlayMalmo \\\n", 1)
else:
    texto += "\n# VoLTE: ImsService por defecto\nPRODUCT_PACKAGES += TelephonyOverlayMalmo\n"
ruta.write_text(texto)
PY
    echo "VoLTE: TelephonyOverlayMalmo agregado a device.mk"
else
    echo "VoLTE: overlay TelephonyOverlayMalmo listo"
fi

# ---------------------------------------------------------------------------
# VoWiFi + iconos: el CarrierConfig de AOSP no trae WFC para ningun operador. En el
# firmware de stock hay 85 operadores con VoLTE y VoWiFi; ese listado (con VoWiFi y los
# iconos/estado de VoLTE y llamadas Wi-Fi habilitados) vive en el device tree y se copia
# a packages/apps/CarrierConfig/res/xml/vendor.xml en cada build.
# ---------------------------------------------------------------------------
CC_SRC="$MALMO_DT/carrierconfig/vendor.xml"
CC_XML="$TOP/packages/apps/CarrierConfig/res/xml/vendor.xml"
if [ -f "$CC_SRC" ]; then
    if ! cmp -s "$CC_SRC" "$CC_XML"; then
        cp "$CC_SRC" "$CC_XML"
        echo "VoWiFi: CarrierConfig de 85 operadores instalado"
    else
        echo "VoWiFi: CarrierConfig listo"
    fi
fi

# ---------------------------------------------------------------------------
# Kernel OSS: compila el kernel desde el source oficial de Motorola 6.1.145 y
# reemplaza el prebuilt de device/motorola/malmo-kernel. KERNEL_OSS=0 lo omite.
# ---------------------------------------------------------------------------
KERNEL_OSS="${KERNEL_OSS:-1}"
KERNEL_BUILD_DIR="$HOME/malmo-kbuild/malmo-oss"
KERNEL_SRC_OSS="$HOME/malmo-kbuild/oss-kernel"
KERNEL_DUMP_SRC="$HOME/malmo-dump/kernel-msm-MMI-W1UOS36H.35-39-7"
KERNEL_OUT_OSS="$HOME/malmo-kbuild/oss"
PREBUILT_KERNEL="$MALMO_DT/../malmo-kernel/images/kernel"

if [ "$KERNEL_OSS" = 1 ] && [ -x "$KERNEL_BUILD_DIR/build_malmo_oss.sh" ]; then
    if [ -d "$KERNEL_SRC_OSS" ]; then KSRC_OSS="$KERNEL_SRC_OSS"; else KSRC_OSS="$KERNEL_DUMP_SRC"; fi
    echo "Kernel OSS: compilando desde $KSRC_OSS"
    if KSRC="$KSRC_OSS" OUT="$KERNEL_OUT_OSS" "$KERNEL_BUILD_DIR/build_malmo_oss.sh" \
            > "$KERNEL_BUILD_DIR/ultimo-build.log" 2>&1; then
        [ -f "${PREBUILT_KERNEL}.stock" ] || cp -p "$PREBUILT_KERNEL" "${PREBUILT_KERNEL}.stock"
        cp "$KERNEL_OUT_OSS/arch/arm64/boot/Image" "$PREBUILT_KERNEL"
        echo "Kernel OSS: Image instalado ($(stat -c %s "$PREBUILT_KERNEL") bytes)"
    else
        echo "ERROR: fallo la compilacion del kernel OSS (ver $KERNEL_BUILD_DIR/ultimo-build.log)" >&2
        exit 1
    fi
else
    echo "Kernel OSS: omitido (KERNEL_OSS=$KERNEL_OSS)"
fi

mkdir -p "$TOP/out"
echo "Limite de RAM de la build: $MEM_HIGH | trabajos: $JOBS | objetivo: $TARGETS"
echo "Log: $LOG"

systemd-run --user --scope --quiet \
    --unit="android-build-$(date +%s)" \
    -p MemoryHigh="$MEM_HIGH" \
    -p MemorySwapMax=infinity \
    bash -c "cd '$TOP' && source build/envsetup.sh && breakfast malmo && m -j$JOBS $TARGETS" \
    2>&1 | tee "$LOG"

# IMS/VoLTE check: el overlay de Telephony tiene que quedar en la imagen; si no aparece,
# no se enlaza org.codeaurora.ims y no habra VoLTE (las llamadas caen a CS/3G).
IMS_OVL="$TOP/out/target/product/malmo/vendor/overlay/TelephonyOverlayMalmo.apk"
if [ -f "$IMS_OVL" ]; then
    echo "Overlay IMS en la build: TelephonyOverlayMalmo.apk" | tee -a "$LOG"
else
    echo "WARNING: falta TelephonyOverlayMalmo.apk en la imagen: no habra VoLTE" | tee -a "$LOG"
fi

# VoWiFi check: el CarrierConfig compilado debe llevar el bloque WFC/VoLTE de los 85
# operadores y los flags de icono/estado.
CC_APK=""
for candidato in \
    "$TOP/out/target/product/malmo/system_ext/priv-app/CarrierConfig/CarrierConfig.apk" \
    "$TOP/out/target/product/malmo/obj/PACKAGING/target_files_intermediates/lineage_malmo-target_files/SYSTEM_EXT/priv-app/CarrierConfig/CarrierConfig.apk"
do
    if [ -f "$candidato" ]; then CC_APK="$candidato"; break; fi
done
AAPT="$TOP/out/host/linux-x86/bin/aapt2"
if [ -n "$CC_APK" ] && [ -x "$AAPT" ]; then
    WFC_LINEAS=$("$AAPT" dump xmltree --file res/xml/vendor.xml "$CC_APK" 2>/dev/null | grep -c 'carrier_wfc_ims_available_bool' || true)
    if [ "${WFC_LINEAS:-0}" -gt 0 ]; then
        echo "CarrierConfig con VoWiFi e iconos: OK ($WFC_LINEAS operadores)" | tee -a "$LOG"
    else
        echo "WARNING: el CarrierConfig de la imagen no trae el bloque VoWiFi" | tee -a "$LOG"
    fi
fi

# Recovery check: on malmo the recovery ramdisk only boots if it is lz4 legacy (vendor_boot's
# goes in front of it and that format has no end marker) and at most ~19.6 MB (20.4 MB no
# longer boots). It now carries the charger/USB/touch modules (device/motorola/malmo/recovery).
RD="$TOP/out/target/product/malmo/ramdisk-recovery.img"
if [ -f "$RD" ]; then
    TAM=$(stat -c %s "$RD")
    MAGIA=$(head -c 4 "$RD" | od -An -tx1 | tr -d ' \n')
    echo "Recovery ramdisk: $TAM bytes, header $MAGIA" | tee -a "$LOG"
    [ "$MAGIA" = 02214c18 ] || echo "WARNING: the recovery ramdisk is not lz4 legacy: it will NOT boot" | tee -a "$LOG"
    [ "$TAM" -le 19650000 ] || echo "WARNING: the recovery ramdisk exceeds ~19.6 MB: it may not boot" | tee -a "$LOG"
fi
