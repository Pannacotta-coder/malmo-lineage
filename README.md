# Malmo — LineageOS 24.0 para el Motorola moto g85 5G

Repositorio de referencia del bring-up de **LineageOS 24.0** para el **Motorola moto g85 5G**
(codename `malmo`, Qualcomm SM6375 *blair*, Android 15 / API 35).

Aquí están los manifests, parches, scripts y documentación; el código va en los repos de
abajo y los binarios grandes en el **Release `malmo-v1`**.

## Repositorios

| Ruta en el árbol | Repositorio | Rama |
| --- | --- | --- |
| `device/motorola/malmo` | [`android_device_motorola_malmo`](https://github.com/Pannacotta-coder/android_device_motorola_malmo) | `malmo` |
| `vendor/motorola/malmo` | [`android_vendor_motorola_malmo`](https://github.com/Pannacotta-coder/android_vendor_motorola_malmo) | `malmo` |
| `hardware/motorola` | [`android_hardware_motorola`](https://github.com/Pannacotta-coder/android_hardware_motorola) (fork) | `lineage-24.0-malmo` |
| `hardware/dolby` | [`hardware_dolby`](https://github.com/Pannacotta-coder/hardware_dolby) | `moto-A17` |
| `packages/apps/DolbyUI` | [`packages_apps_DolbyUI`](https://github.com/Pannacotta-coder/packages_apps_DolbyUI) | `main` |
| Kernel (source) | [`android_kernel_motorola_sm6375`](https://github.com/Pannacotta-coder/android_kernel_motorola_sm6375) | `malmo-opt-20261130` |
| TWRP | [`android_device_motorola_malmo-twrp`](https://github.com/Pannacotta-coder/android_device_motorola_malmo-twrp) | `twrp-14.1` |
| `frameworks/base` | [`android_frameworks_base`](https://github.com/Pannacotta-coder/android_frameworks_base) (fork) | `lineage-24.0-malmo` |
| Utilidades/parches | [`malmo-tools`](https://github.com/Pannacotta-coder/malmo-tools) | `malmo` |
| Port cámara (Edge 50 Ultra) | [`Edge50ultra-Camera-Port`](https://github.com/Pannacotta-coder/Edge50ultra-Camera-Port) | `malmo` |

Mirrors propios de los 7 repos de cámara/vendor de Moto (los 6 que usa la build +
`MotoPhotoEditor`), todos en la rama `android-17`:
[`MotCamera4-sm6375`](https://github.com/Pannacotta-coder/proprietary_vendor_motorola_MotCamera4-sm6375) (APK en su release),
[`MotCamera-common`](https://github.com/Pannacotta-coder/proprietary_vendor_motorola_MotCamera-common),
[`MotCamera3AI-sm6375`](https://github.com/Pannacotta-coder/proprietary_vendor_motorola_MotCamera3AI-sm6375),
[`MotCameraAI-common`](https://github.com/Pannacotta-coder/proprietary_vendor_motorola_MotCameraAI-common),
[`MotoSignatureApp`](https://github.com/Pannacotta-coder/proprietary_vendor_motorola_MotoSignatureApp),
[`MotorolaSettingsProvider`](https://github.com/Pannacotta-coder/proprietary_vendor_motorola_MotorolaSettingsProvider),
[`MotoPhotoEditor`](https://github.com/Pannacotta-coder/proprietary_vendor_motorola_MotoPhotoEditor).

La rama `lineage-24.0-malmo` del fork de `frameworks/base` lleva el port del SystemUI de Moto
(chips LiveContent, barra de estado, UDFPS) que usa la ROM.

Los repos de cámara de Moto (`vendor/motorola/MotCamera4-sm6375`, `MotCamera3AI-sm6375`,
`MotCamera-common`, `MotCameraAI-common`, `MotoSignatureApp`, `MotorolaSettingsProvider`,
`MotoPhotoEditor`) se usan **tal cual** desde [gitlab.com/Deivid21](https://gitlab.com/Deivid21)
(rama `android-17`): `MotCamera4-sm6375` pesa ~6 GB por los APK de 15 dispositivos.

## Release `malmo-v1`

Los binarios que no caben en Git están en
[`releases/tag/malmo-v1`](https://github.com/Pannacotta-coder/malmo-lineage/releases/tag/malmo-v1):

| Asset | Va en | Contenido |
| --- | --- | --- |
| `vendor-proprietary.tar.gz` | `vendor/motorola/malmo/` | blobs propietarios (~1.2 GB) |
| `MotCamera5-malmo.apk` | `device/motorola/malmo/camera5/` | cámara de Moto Camera 5 (260 MB) |
| `malmo-kernel-prebuilt.tar.gz` | `device/motorola/` | `malmo-kernel/` (Image + módulos DLKM) |

Descarga y coloca todo automáticamente:

```bash
./scripts/fetch-assets.sh            # TOP=~/android/lineage por defecto
```

## Compilar

El manifest que se usa es **`local_manifests/malmo.xml`** (un solo fichero: dispositivo,
vendor, HAL de Sedona61, cámara y Dolby). Clona primero este repo y luego el árbol:

```bash
git clone https://github.com/Pannacotta-coder/malmo-lineage.git
repo init -u https://github.com/LineageOS/android.git -b lineage-24.0 --git-lfs
mkdir -p .repo/local_manifests
cp malmo-lineage/local_manifests/malmo.xml .repo/local_manifests/
repo sync -c -j8

# Blobs del vendor, APK de cámara y kernel prebuilt
./malmo-lineage/scripts/fetch-assets.sh
```

O todo de una vez con el script de arranque (init + sync + assets):

```bash
./malmo-lineage/scripts/setup-build.sh          # TREE=~/android/lineage por defecto
```

Y después:

```bash
source build/envsetup.sh
breakfast malmo
mka bacon
```

`scripts/compilar-malmo.sh` envuelve la build en un cgroup con `MemoryHigh` (Soong
necesita 12+ GB) y deja los checks de VoLTE/VoWiFi/recovery.

### Kernel

La ROM compila con el **prebuilt** de `device/motorola/malmo-kernel` (Image 6.1.172-Mantecado
y módulos de stock). El source del kernel vive aparte:

- `malmo-ack-6.1.182`: merge del ACK android14-6.1 (6.1.182) sobre el árbol de Mantecado.
- `malmo-opt-20261130` (rama por defecto): tuning de PELT/CASS/perf2/minería, zram, etc.

Para compilarlo: [`scripts/build_malmo_oss.sh`](scripts/build_malmo_oss.sh) (usa el clang de
`prebuilts/clang/host/linux-x86/clang-r547379` y la config `gki + blair + moto-blair-malmo`).

## Qué hay en este repo

- `local_manifests/malmo.xml` — el manifest de build: 23 proyectos (device, vendor,
  frameworks/base, hardware/motorola, Dolby, cámara de Moto y HAL SM6375/6.1 de
  [Motorola-Sedona61](https://github.com/Motorola-Sedona61)).
- `docs/` — bitácora completa: cámara, Dolby, TWRP, códecs, kernel, VoLTE/VoWiFi.
- `patches/` — parches de `frameworks/base`, Dolby, cámara y CCodec usados en la ROM.
- `scripts/` — build de la ROM, build del kernel y descarga de assets.

## Notas

- **No se publican claves de firma.** Compila con tus claves (`vendor/lineage-priv/keys`) o
  con las test keys por defecto.
- El HAL de Sedona61 va integrado en `malmo.xml` y sustituye `hardware/qcom-caf/*` por las
  versiones 6.1 (`blair` → `QCOM_HARDWARE_VARIANT := sm6375-6.1`); sin él la ROM no arranca.
- El `device tree` incluye `MotoLiveContentDex` (dex del port de LiveContent) y
  `MotoStyleSystemUIOverlay`; el APK de cámara no se versiona (release asset).
