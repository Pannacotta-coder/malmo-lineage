# Parches

Cada carpeta corresponde a la ruta del proyecto dentro del árbol de build. Los parches salen de
`git format-patch` (autor, fecha y mensaje incluidos), así que se aplican con `git am`:

```bash
cd frameworks/av
git am ../../malmo-lineage/patches/frameworks/av/*.patch
```

## Hay que aplicarlos

| Carpeta | Base | Parches |
|---|---|---|
| `frameworks/av/` | `LineageOS/android_frameworks_av`, `lineage-24.0` (probado sobre `1c59147`) | 0001 FrameDecoder: back buffer cuando `wrap()` falla (evita que caiga mediaserver) · 0002 Codec2: suscribir los parámetros de los códecs Dolby de uno en uno (evita el SIGSEGV de `libcodec2_soft_dolby.so`) |

`frameworks/av` no tiene fork: el manifiesto usa el de LineageOS, así que estos dos parches hay
que aplicarlos a mano después de `repo sync`.

## Kernel 6.12 (port en curso)

Es el bring-up de blair/malmo sobre el kernel unificado 6.12 de Qualcomm. No forma parte todavía de
la build de la ROM, que sigue usando el kernel 6.1 prebuilt.

| Carpeta | Repo | Base | Parches |
|---|---|---|---|
| `kernel/6.12/vendor-qcom-sm8850/` | [`android_kernel_qcom_sm8850`](https://github.com/Pannacotta-coder/android_kernel_qcom_sm8850) | rama `ctwo-6.12` (`8841d864`) | 27 |
| `kernel/6.12/sm8850-modules/` | [`android_kernel_qcom_sm8850-modules`](https://github.com/Pannacotta-coder/android_kernel_qcom_sm8850-modules) | rama `cliffs-ctwo` (`d0170b90`) | 2 |

Los devicetrees de blair tienen su propio repo,
[`android_kernel_motorola_blair-devicetrees`](https://github.com/Pannacotta-coder/android_kernel_motorola_blair-devicetrees),
y no necesitan parches.

Orden de `vendor-qcom-sm8850`:
- **0001–0014:** plataforma blair: GCC, TLMM, PHY UFS v4, socinfo, DISP/GPU/debug clocks,
  remoteproc, interconnect, `ARCH_BLAIR`, target kleaf, listas de módulos y DTs.
- **0015–0022:** drivers de malmo: votables de smb5, PDO de usbpd, canales IIO MMI, drivers de carga MMI,
  FocalTech, huella ANC, háptica awinic, Kconfig del spinlock.
- **0023–0027:** activación: `blair_perf` (built-in del GKI / drivers de malmo), techpacks, DTBO
  y primera etapa.

Las dos series se aplican limpias sobre su base y reproducen exactamente el árbol con el que se
compila el kernel de prueba.

## Opcionales (`frameworks/base/optional/`)

Partes del port de SystemUI que se han sacado del fork (`android_frameworks_base`
`lineage-24.0-malmo`). Se aplican en orden encima de `11d69df`:

| Parche | Qué hace |
|---|---|
| 0001 | Isla de chips "Live Updates": los chips de actividad en curso, centrados en una pastilla negra (`config_statusBarChipIsland`) |
| 0002 | Injerto LiveContent de Moto (chip y tarjetas). Necesita 0001 y los prebuilts `moto-livecontent*.dex` y `moto-res.apk` en `/system_ext/etc/moto-livecontent/`, que ya no están en el device tree (se pueden sacar de su historia: commit `cb3d232` de `android_device_motorola_malmo`). Sin ellos, el injerto se desactiva solo |

```bash
cd frameworks/base
git am ../../malmo-lineage/patches/frameworks/base/optional/*.patch
```

## Ya integrados (no hace falta aplicarlos)

Estos cambios ya están en los repos que descarga el manifiesto:

| Cambio | Dónde |
|---|---|
| UDFPS touch-state, 3.ª cámara, refresco adaptativo, chips de la barra | `android_frameworks_base` `lineage-24.0-malmo` (`ff6de20`) |
| Refresco adaptativo activado por defecto (idle 2,5 s) | ídem (`4a88373`) |
| Ajustes de build de Dolby | `hardware_dolby` `moto-A17` (`1c61779`) |
| Ajustes del controlador Dolby | `packages_apps_DolbyUI` `main` |
| Permisos de Camera5 | `proprietary_vendor_motorola_MotCamera-common` `android-17` |
| Build de Signature y lib de postproceso | `proprietary_vendor_motorola_MotoSignatureApp` `android-17` |
| Camera4/3AI desactivada en `malmo.mk` | `proprietary_vendor_motorola_MotCamera3AI-sm6375` `android-17` |
