# Handoff técnico — fallo OPE/LTM en Moto Camera (moto g85 5G “malmo”)

**Fecha:** 2026-11-23
**Objetivo:** documentar todo lo descubierto sobre el crash de los modos con
postprocesado de Moto Camera, para pedir una segunda opinión técnica.

---

## 1. Resumen ejecutivo

- Equipo: **Moto G85 5G (`malmo`)**, LineageOS 24.0-20261124-UNOFFICIAL, kernel
  `6.1.145-Mantecado`, 3 cámaras: 0 trasera principal, 1 frontal, 2 trasera ultra
  gran angular/macro.
- App: **Moto Camera 4 `com.motorola.camera3` 9.1.27.59**, APK **prebuilt** de
  Motorola (`MotCamera4-malmo.apk`), no compilada desde Lineage.
- Fallan al disparar: **Retrato trasero, 0.5x, Macro y Modo diorama**.
- Crash: **SIGSEGV (null deref, addr 0x28)** en el hilo nativo
  **`McfBGSnapshotPr`** de `libmcf-jni.so`, dentro del APK.
- Justo antes, CamX registra:

```text
W CamX: [PPROC] camxopenode.cpp:11637 ProcessingNodeFenceCallback()
  ZSLPreviewRaw_LT1080p_Op_OPE0 failed to get LTM DC CmdBuf:0x0 for reqId:...
W CamX: ... ZSLPreviewRaw_LT1080p_UWDC_OPE0 failed to get LTM DC CmdBuf:0x0 ...
W CAM-OPE: cam_ope_update_bw_v2: ... Invalid path 0, start offset=64, max=6
```

- Lo que **sí** está descartado:
  - No es el kernel (falla igual con kernel stock).
  - No son las libs de sistema que faltaban (se agregaron y el cliente de
    postprocesado ya carga; el crash sigue).
  - No es falta de blobs/configs de cámara en `/vendor` (son idénticos al stock).
  - No es el sensor/HAL “muerto”: la cámara 2 captura bien por Camera2 directo.
- Lo que **no** está confirmado: la causa raíz exacta dentro de CamX/OPE, y si se
  puede arreglar con tuning/buffer pools/override sin tocar la app.

---

## 2. Evidencia principal

### 2.1 Crash

Tombstone (retrato trasero, 20:15):

```text
signal 11 (SIGSEGV), code 1 (SEGV_MAPERR), fault addr 0x0000000000000028 (read)
Cause: null pointer dereference
pid: 19132, tid: 19495, name: McfBGSnapshotPr  >>> com.motorola.camera3 <<<
backtrace:
  #00 .../MotCamera4-malmo.apk!libmcf-jni.so
  ...
  #09 ...libfoundation.so (mcf::McfHandler::deliverMessage)
  #10 ...libfoundation.so (mcf::McfMessage::deliver())
  #11 ...libfoundation.so (mcf::McfLooper::loop())
```

Archivos: `cam-test/logs/crash-snapshot-trasero.txt`,
`cam-test/logs/tombstone_06.txt`.

### 2.2 CamX / OPE

Fragmento de `cam-test/logs/camx-errores.txt`:

```text
W CamX: [PPROC] camxopenode.cpp:11637 ProcessingNodeFenceCallback()
  ZSLPreviewRaw_LT1080p_UWDC_OPE0 failed to get LTM DC CmdBuf:0x0 ...
E CamX: [CORE] camxnode.cpp:2434 ProcessRequest() An Error occured with RequestId 83
  ... Node: ZSLPreviewRaw_LT1080p_UWDC_FDManager0 inErrorState: 1
W CAM-OPE: cam_ope_update_bw_v2: Invalid path 0, start offset=64, max=6
```

- Retrato trasero: falla `ZSLPreviewRaw_LT1080p_OPE0` (cámara principal).
- 0.5x/Macro: falla `ZSLPreviewRaw_LT1080p_UWDC_OPE0` (cámara 2).
- El nodo custom de Moto `..._com.mot.node.dc_preview5` aparece en los logs de
  flush; sugiere que el pipeline de snapshot usa nodos Moto además de OPE.

Archivo completo: `cam-test/logs/log-ultrawide-completo.txt`.

### 2.3 El HAL/sensor sí funciona (Camera2 directo)

Se compiló una app mínima (`cam2phys/`) que:

- Enumera cámaras: `getCameraIdList()` devuelve **solo [0,1]** y ninguna declara
  `getPhysicalCameraIds()`. La cámara 2 está **oculta** de la API pública.
- Aun así, `CameraManager.openCamera("2")` **funciona**.
- Captura con el ID 2: **JPEG 1920×1080, focal 1.66 mm (16 mm equivalente)**,
  sin crash y sin errores de LTM DC.

Conclusión: el sensor ultra gran angular, el HAL y el kernel pueden entregar
imágenes. El problema es específico de la **ruta de snapshot con postprocesado
de Moto** (OPE/MCF), no del hardware.

APK/fuente: `cam2phys/cam2phys.apk`, `cam2phys/src/...`.

---

## 3. Pruebas realizadas y resultado

| Prueba | Resultado |
|---|---|
| Kernel stock `6.1.145-android14-11-...` vía `fastboot boot` | El crash LTM DC/SIGSEGV **persiste** → no es el kernel |
| Agregar libs `android.hardware.camera.{common,device,provider}-V1-ndk.so` + `provider@2.4.so` | `libmotopostprocclient.so` ya carga; el crash **persiste** |
| OpenCamera 1.56.2 (Camera1 y Camera2) | Solo ve 2 cámaras (frontal/trasera lógica); no puede probar la cámara 2 |
| Cámara 2 por Camera2 directo (`openCamera("2")`) | **Funciona**, JPEG 16 mm, sin crash |
| Apagar “Optimización de foto” de Moto Camera | Sigue crasheando igual |
| `com.motorola.camera.mcf_debug_allow=false` (MCF off) | 0.5x/Macro/Diorama **funcionan**; Retrato y Night Vision fallan (`IllegalStateException: Must be initialized prior to querying capabilities` / la app sale) |
| MCF on (default) | Night Vision y Retrato frontal funcionan; Retrato trasero/0.5x/Macro/Diorama crashean |
| Parchear el tag HAL `offline_postproc` a 0 | La app deja de crashear en `McfBGSnapshotPr`, pero crashea con `IllegalArgumentException: Each request must have at least one Surface target`; la app asume postprocesado. Revertido |
| Comparar `/vendor` con dump stock | Blobs y configs de cámara **idénticos**; `camera.ko` idéntico tras strip; `usecaseKvManager.xml`, `mot_engine_config.bin`, tuned bins idénticos |

### 3.1 Detalle del parche HAL (por si sirve de pista)

- El tag se llama `com.lenovo.moto.staticinfo.offline_postproc` y lo escribe el
  HAL en `camera.qcom.so` / `com.qti.chi.override.so`.
- En `camera.qcom.so` (AArch64), el valor se carga en `0xa01ce4`:
  `ldr w20, [x19, #0xac]` y se pasa a la función que publica el tag.
- Se parcheó a `mov w20, wzr` y se probó con bind-mount en
  `/vendor/lib64/hw/camera.qcom.so`. Resultado: crash distinto (sin Surface).
  Se revirtió; el HAL original está restaurado.

### 3.2 Diferencia de DTBO

- `dtbo.img` del build (`out/target/product/malmo/dtbo.img`) **no** coincide con
  el stock (`malmo-kernel/images/dtbo.img`); el stock está en el árbol pero el
  build usa otro. No se llegó a probar el DTBO stock.
- No se encontraron strings `ope/ltm` en el DTBO, pero el fallo
  `cam_ope_update_bw_v2: Invalid path 0` podría venir de configuración de
  bandwidth/DT.

---

## 4. Hipótesis de causa raíz (para segunda opinión)

1. **El pool/buffer de LTM DC no se asigna para el usecase de Moto.**
   `OPECmdBufferLTMDCBuffer` aparece en `camera.qcom.so`. El nodo OPE pide un
   command buffer LTM DC y recibe 0. ¿Quién debería asignarlo? ¿El nodo LTM, el
   usecase de CamX, o el cliente de postprocesado? ¿Se puede forzar su tamaño/
   cantidad con un override de CamX?
2. **El nodo custom `com.mot.node.dc_preview5` no está configurado igual que en
   stock.** Los logs muestran nodos `com.mot.node.*`; si su tuning/registration
   falla, el OPE queda sin el buffer que espera.
3. **Diferencia de integración Lineage vs stock**: el framework de Lineage puede
   no estar pasando algún vendor tag/feature de Moto (`com.motorola.camera.extensions`,
   `MotoSignature`, `motorola.hardware.camera.desktop`) que en stock configura el
   pipeline. El servicio desktop está corriendo, pero no se validó qué metadata
   aporta.
4. **DTBO/bandwidth distinto**: el log `cam_ope_update_bw_v2: Invalid path 0,
   start offset=64, max=6` sugiere una tabla de bandwidth/paths mal configurada;
   podría ser DT/DTBO o config de OPE.
5. **Bug de la app al no manejar “sin postprocesado”**: al forzar el tag a 0, la
   app arma un `captureBurst` sin superficies. Aunque se arregle el HAL, si el
   tag se pone en 0 la app sigue rota; el objetivo correcto es que el OPE
   **entregue** el buffer, no desactivarlo.

---

## 5. Qué haría un segundo par de ojos

1. **Activar logs CamX/OPE detallados** y reproducir 0.5x:
   ```bash
   adb root
   # crear /vendor/etc/camera/camxoverridesettings.txt con:
   overrideLogLevels=0xFF
   logVerboseMask=0xFFFFFFFF
   # (y habilitar el grupo de log OPE/CAM_OPE)
   # reiniciar vendor.camera-provider y la app
   ```
   Buscar en el log:
   - quién llama a `GetCmdBuffer(OPECmdBufferLTMDCBuffer)`,
   - qué pool devuelve 0,
   - si `cam_ope_update_bw_v2` se queja antes.
2. **Comparar el pipeline con stock**: ejecutar la misma captura 0.5x en la ROM
   stock (o con vendor/system stock) y comparar los logs de OPE/LTM y los
   usecases. La diferencia entre “funciona en stock” y “falla en Lineage” es la
   clave.
3. **Probar DTBO stock** (con backup) para descartar bandwidth/DT.
4. **Revisar el nodo `com.mot.node.dc_preview5`**: su .so/tuning, si se registra,
   y qué buffers aporta. Comparar con stock.
5. **Buscar un override de CamX** para el pool de LTM DC/OPE (nombre exacto en
   `camxoverridesettings.cpp` o en el binario); si existe, probar tamaños.
6. **Probar una versión distinta de Moto Camera** que no use el mismo pipeline
   OPE (si existe para malmo).
7. **Si nada de lo anterior**: parchear la app para manejar el caso sin
   postprocesado (captura estándar) o usar una cámara source-built.

---

## 6. Artefactos y rutas

- Reporte general: `cam-test/REPORTE-CAMARA-MALMO.md`
- Logs:
  - `cam-test/logs/crash-snapshot-trasero.txt`
  - `cam-test/logs/camx-errores.txt`
  - `cam-test/logs/log-ultrawide-completo.txt`
  - `cam-test/logs/tombstone_06.txt`
- App Camera2 de diagnóstico:
  - `cam2phys/cam2phys.apk`
  - `cam2phys/src/com/ivan/cam2phys/MainActivity.java`
- Moto Camera:
  - `motocam/MotCamera4-malmo.apk` (copia)
  - `motocam/smali_out/.../SettingsHelper.smali` (parche candidato)
  - `motocam/camera.qcom.patched.so` (parche HAL de prueba, revertido)
- Workarounds:
  - `cam-test/mcf-workaround.sh` (`off` = MCF apagado; `on` = MCF normal)
  - `cam-test/aplicar-fix-libs-camara.sh` (libs que faltaban en `/system`)

---

## 7. Comandos útiles para reproducir

```bash
# Reproducir 0.5x con MCF normal (debe crashear)
adb shell am force-stop com.motorola.camera3
adb shell am start -a android.media.action.STILL_IMAGE_CAMERA \
  -n com.motorola.camera3/com.motorola.camera.Camera
# tocar 0.5x y disparar; luego:
adb shell logcat -d -b crash | head
adb shell logcat -d | grep -iE "LTM DC|CAM-OPE|McfBGSnapshot"

# Captura directa de la cámara 2 (debe funcionar)
adb install -r cam2phys/cam2phys.apk
adb shell pm grant com.ivan.cam2phys android.permission.CAMERA
adb shell am start -n com.ivan.cam2phys/.MainActivity

# Workaround MCF
./cam-test/mcf-workaround.sh off   # 0.5x/macro/diorama funcionan
./cam-test/mcf-workaround.sh on    # comportamiento original
```

---

## 8. Preguntas concretas para la segunda opinión

1. ¿El buffer `LTM DC` de OPE se asigna por usecase o por tuning? ¿Qué API/
   override lo controla?
2. ¿`cam_ope_update_bw_v2: Invalid path 0` es síntoma o causa?
3. ¿El nodo `com.mot.node.dc_preview5` necesita un blob/tuning que no está en
   `/vendor` (aunque los archivos “de cámara” coincidan con stock)?
4. ¿Es viable hacer que OPE entregue el buffer sin tocar la app, o el problema
   es que la app pide un pipeline que stock no usa?
5. ¿Alguien ha visto este `ZSLPreviewRaw_LT1080p_Op_OPE0 failed to get LTM DC
   CmdBuf` en ports de Moto Camera a Lineage? ¿Se resuelve con DTBO stock,
   vendor_dlkm stock, o un `camxoverridesettings`?

---

## 9. Actualización 2026-11-23 22:40 — DTBO y comparación de particiones

### 9.1 DTBO stock: negativo

- Se respaldó `dtbo_b` y se flasheó el `dtbo.img` stock; booteó, pero 0.5x
  siguió crasheando igual (`SIGSEGV` en `McfBGSnapshotPr`,
  `cam_ope_update_bw_v2: Invalid path 0`, `failed to get LTM DC CmdBuf:0x0`).
- Se restauró el `dtbo_b` original.
- Sumado al boot con kernel stock (DTB base stock), el device tree queda
  prácticamente descartado.

### 9.2 Comparación de particiones

- `/product`: APK `MotCamera4.apk` **idéntico** al stock (md5 `a88d16...`,
  9.1.27.59, compileSdk 35, minSdk 31).
- `/vendor`: blobs/configs de cámara idénticos a stock.
- `/vendor_dlkm`: `camera.ko` idéntico tras strip.
- `/system_ext`: faltaban 4 libs Moto (`libjni_helper.motocameradesktop.so`,
  `libmotocare.so`, `libparamupdater_jni.motoparamupdater.so`,
  `motorola.hardware.tcmd@1.0.so`); se agregaron al overlay. **No arreglaron el
  crash** (probado 0.5x: mismo SIGSEGV).
- `/odm`: vacío.
- `/mnt/vendor/persist/camera`: solo 5 archivos:
  ```
  ois_hall/aw86006_hall_test.bin
  gyro_compat/aw86006_gyro_cal.bin
  gyro_compat/aw86006_gyro_cal_update_flag.bin
  dualcal/module_id_wide.bin
  dualcal/module_id_main.bin
  ```
  `iqtuning`, `focus`, `ledcal`, `mot_gyrocal`, `mot_ledcal` están vacíos.

### 9.3 Evidencia nueva: calibración dual inválida

Log de CamX al abrir/0.5x:

```text
W CamX: [ WARN][SENSOR ] camxois.cpp:450 [ois_gyro] Read
  /mnt/vendor/persist/camera/dualcal/module_id_main.bin, len 16
W CamX: [ WARN][STATS_AEC] caecxcamsync.cpp:311
  UpdateDCCalibrationInfo Incorrect relative OTP data
```

- `camera.qcom.so` tiene `ReadDCCalibrationDataFromFile`,
  `SetDCCalibrationData`, `getDCCalibrationData` y lee de
  `/mnt/vendor/persist/camera/dualcal/module_id_main.bin`.
- En `persist/camera/dualcal` solo están los **module IDs**, no los datos de
  calibración dual (OTP). Eso explica el warning de “Incorrect relative OTP
  data”.
- **Hipótesis nueva y más fuerte**: la calibración dual (portrait/wide) está
  incompleta; CamX no puede configurar bien el pipeline de postprocesado y el
  OPE termina sin el buffer LTM DC. El crash de `McfBGSnapshotPr` sería
  consecuencia. La captura estándar y la cámara 2 directa no usan esa
  calibración, por eso funcionan.

### 9.4 Qué se necesita

- Un **backup de `persist`** (TWRP) de antes de instalar Lineage, o el
  `persist.img` original del equipo. Sin eso, no se puede reconstruir la
  calibración por unidad.
- Alternativa: recalibración en servicio técnico Moto.
- Mientras tanto: MCF off para 0.5x/macro/diorama, o app Camera2 propia.

### 9.5 Preguntas nuevas para la segunda opinión

1. ¿El warning `UpdateDCCalibrationInfo Incorrect relative OTP data` es
   suficiente para que el pipeline de portrait/wide falle, o CamX sigue con
   defaults?
2. ¿Hay un override/flag de CamX para usar calibración por defecto o saltar
   dualcal, y así evitar el fallo (a costa de calidad)?
3. ¿La calibración dual de malmo vive solo en `persist/camera/dualcal`, o hay
   una copia en EEPROM/`/vendor` que se pueda regenerar?

### 9.6 Confirmado: no hay `persist.img` en el dump de malmo

- El dump (`/home/ivan/malmo-dump`) no incluye la partición `persist`, y el
  firmware stock disponible tampoco trae `persist.img`.
- Por tanto **no hay forma de restaurar la calibración dual desde el dump**.
- `persist` es específico de cada unidad (calibración de sensores, MACs, etc.);
  una imagen de otro malmo no es válida y puede empeorar el equipo.
- Consecuencia: si la causa es la calibración dual faltante, la única vía es un
  backup TWRP previo de `persist`, una recalibración en servicio Moto, o un
  proceso de stock que la regenere desde EEPROM (no confirmado).

---

## 10. Corrección 2026-11-23 22:48 — la calibración dual NO es la causa

Se hizo la comprobación que faltaba: buscar el aviso de OTP en los casos que
**sí funcionan**.

- **Foto 1x normal (MCF on)**: funciona y guarda
  `IMG_20261123_224702558_HDR.jpg`. En el mismo log aparece:
  ```
  W CamX: [SENSOR] camxois.cpp:450 [ois_gyro] Read
    /mnt/vendor/persist/camera/dualcal/module_id_main.bin, len 16
  W CamX: [STATS_AEC] caecxcamsync.cpp:311
    UpdateDCCalibrationInfo Incorrect relative OTP data
  ```
- **0.5x con MCF off**: funciona y guarda
  `IMG_20261123_224724564.jpg`; el **mismo** aviso de OTP aparece.

Conclusión: el aviso `Incorrect relative OTP data` es **genérico** en esta unidad,
no específico de los modos que fallan. Por tanto **no es la causa** del fallo
OPE/LTM; la hipótesis de la calibración dual queda retirada.

### Timestamps de persist/camera

- `dualcal/module_id_*.bin`, `gyro_compat/*`, `ois_hall/*`: **2024-07-09**
  (fábrica).
- Directorios `focus`, `iqtuning`, `ledcal`, `mot_gyrocal`, `mot_ledcal`: fecha
  **1969-12-31** (creados por init, nunca poblados).
- No hay escrituras recientes: Lineage **no borró** nada; esos directorios
  probablemente nunca tuvieron archivos en esta unidad.
- No se encontró backup de `persist` ni en el host ni en `/sdcard/TWRP`.

### Estado de la investigación

- DTBO stock: descartado (probado, sigue fallando).
- Calibración dual: descartada como causa (aviso presente en casos que funcionan).
- Kernel stock, libs de sistema, blobs/configs de `/vendor`: descartados.
- Queda como principal diferencia **system/framework de Lineage vs stock** y la
  configuración de streams/usecase que `cameraserver` manda al HAL.
- El experimento del slot stock sigue siendo útil para desempatar “la app
  funciona en stock” vs “el problema es la integración”, pero ya no por
  calibración.

---

## 11. Comparación con malmo stock (2026-11-23 23:00)

Equipo stock: serial `ZY22K6N3QC`, mismo modelo, Moto Camera **9.1.27.59**.

### Versiones

- Stock: **system Android 16 (SDK 36)**, **vendor Android 14 (SDK 34)**,
  fingerprint `W1UOS36H.35-39-8`.
- Lineage: system **Android 17 (SDK 37)**; el dump/vendor también es
  **Android 14 (SDK 34)** (`fw_copy/vendor/build.prop`).
- O sea: **los blobs de vendor son A14 en ambos**; la diferencia grande es el
  **system/framework A17** de Lineage.

### Funciona en stock

- 0.5x: guarda **3264×2448, 16 mm** (`stock_05x_true.jpg`).
- Retrato trasero: guarda **4096×3072, 25 mm** (`stock_portrait.jpg`).
- Streams 0.5x: preview 1440×1080, JPEG/YUV/RAW 3264×2448; usecase
  `ZSLPreviewRaw_LT1080p_UWDC`.

### Dato clave: el aviso LTM DC también sale en stock

En stock, con 0.5x y Retrato **funcionando**, el log muestra exactamente:

```text
W CamX: [PPROC] camxopenode.cpp:11637
  ZSLPreviewRaw_LT1080p_Op_OPE0 failed to get LTM DC CmdBuf:0x0 ...
```

Pero **no** aparece:

```text
CAM-OPE: cam_ope_update_bw_v2: Invalid path 0, start offset=64, max=6
```

y el pipeline **cae al fallback JPEG**: se ve `Flushing feature:(JPEG)`,
`JPEG_SW_LIB ... Encoding Completed`, y la foto se guarda.

### Lectura

- El `failed to get LTM DC` es **benigno** en stock: la app/HAL se recupera con
  JPEG. No es la causa del crash.
- Lo específico de Lineage es el **`Invalid path 0`** de OPE (voto de bandwidth
  con path_data_type=0, fuera del rango 64-69) y la ausencia de ese fallback:
  en Lineage la app termina en `McfBGSnapshotPr` con null.
- Como vendor A14 y app son iguales en ambos, el sospechoso principal pasa a ser
  el **framework/cameraserver de Android 17**: puede estar mandando streams,
  usages o session params que el HAL A14 interpreta mal, generando el
  `path_data_type=0`.

### Siguiente comparación

Comparar `dumpsys media.camera` (streams, usage, dataspace, stream use case,
dynamic range profile, session params) entre stock y Lineage para 0.5x y
Retrato, con la misma app. Si Lineage manda un usage/session param distinto,
la causa está antes del OPE.

---

## 12. Streams stock vs Lineage (2026-11-23 23:40)

Comparación de `dumpsys media.camera` con 0.5x y la misma app:

- **Stock 0.5x (funciona)**:
  - preview `1440x1080` formato `0x23`, usage `0x20200`
  - JPEG/YUV/RAW `3264x2448` formatos `0x21/0x23/0x20`, usage `0x20003`
  - Dynamic Range Profile `0x1`, Stream use case `0`
- **Lineage 0.5x con MCF on (falla)**:
  - **exactamente los mismos** tamaños, formatos, usages, DRP y stream use case.

Por tanto **no es una diferencia de selección de stream/usecase** a nivel Camera2.

Lo que sí difiere:

- Stock 0.5x: **no** aparece `CAM-OPE: Invalid path 0`; guarda la foto.
- Lineage 0.5x MCF on: aparece `CAM-OPE: cam_ope_update_bw_v2: Invalid path 0,
  start offset=64, max=6` **antes** del crash, y luego el SIGSEGV en
  `McfBGSnapshotPr`.
- Stock Retrato: aparece el `failed to get LTM DC CmdBuf` (benigno), pero **no**
  `Invalid path 0`, y cae al fallback JPEG.

Conclusión: con el mismo APK, mismos blobs de vendor A14 y mismos streams, la
diferencia es el **system/cameraserver de Android 17** (o props/config de cámara
que el framework A17 ya no pone igual). El `Invalid path 0` es el síntoma
específico de Lineage; el LTM DC es ruido benigno.

Siguiente: comparar props de cámara stock vs Lineage y, si no aparece nada,
hacer el experimento del slot stock (system A16 + vendor A14) con backups.

---

## 13. Decisión 2026-11-23 23:50 — no se hace el experimento del slot

- No se flashea stock en el slot A: no hay boot/init_boot/vbmeta de **W1UOS36M**
  y usar los de H/A15 arriesga anti-rollback/brick. No compensa.
- Se queda la comparación contra el **stock H físico**, que ya demostró que la
  misma app y el mismo vendor A14 funcionan en system A16.
- Conclusión de trabajo: el fallo es específico de **Lineage system A17** con el
  vendor A14; el `Invalid path 0` de OPE aparece solo en Lineage y precede al
  crash. El `failed to get LTM DC` es benigno (también sale en stock).
- Líneas de arreglo posibles sin tocar el slot:
  1. MCF off (0.5x/macro/diorama; pierde Night Vision/Portrait).
  2. Cámara source-built (Aperture/app propia) para 0.5x/macro.
  3. Arreglar la interacción cameraserver A17 ↔ HAL A14 (difícil).
  4. Usar una base system A16 (no disponible como boot M).

### Diff de props pendiente

- Lineage ya volcado en `lineage-logs/props_lineage.txt` (1592 props).
- Falta `props_stock.txt` del malmo H para comparar props de cámara
  (`persist.vendor.camera*`, `vendor.camera*`, `ro.camera*`, `media.camera*`,
  `mcf`, `postproc`).
