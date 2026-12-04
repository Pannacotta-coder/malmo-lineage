# Handoff verificado v4 — Moto Camera 5 en malmo

Fecha: 2026-11-28 12:4x.

## 1. Build instalada

- `malmo` / moto g85 5G, Android 17 / SDK 37
- Vendor fingerprint: `motorola/malmo_g/msi:16/W1UOS36M-W1-ST31/c4123:user/release-keys` (`msi:16` = vendor).
- Kernel: `6.1.145-Mantecado #6`
- Camera5: `com.motorola.camera5` v`10.0.57.91`
  - **Autoritativa en `/product`**: `/product/priv-app/MotCamera5/MotCamera5.apk`
  - Se hizo `pm uninstall-system-updates com.motorola.camera5` para eliminar el update de `/data/app`.
  - `pm path` actual: `/product/priv-app/MotCamera5/MotCamera5.apk`
  - **md5 = `775b4e01b1b160bbb50395c5ae739803`**
  - **sha256 = `d9b379b413c81a434f424f237c011f04ef760b1a276274d4271fca42e457fddc`**
  - **tamaño = 250,726,765 bytes**
  - Backup: `backups/cam5-2cam.apk`
- Camera4: md5 `81fb8bda2e9a5a226cd1d2485e4269f4`.

## 2. Hashes reales de dex (corregido)

Build con logging (`cam5-installed-log.apk`):

```
classes.dex   2ec13635865af66c6ed5aef62da56fb7
classes2.dex  2bdbae7134dc247adc5a411432ba6bee   <-- cambió
classes3.dex  f247073223602034abded833ea46f701
```

Build clean anterior (`cam5-installed-clean.apk`, md5 `4b3e54b1de7edee05806ea8c5b569163`):

```
classes2.dex  e1b17cb334642a52153fbe640f00ed86
```

El handoff v3 tenía mal el hash de classes2 (repetía el viejo `e1b17…`). El real con logging es **`2bdbae71…`**.

## 3. Tamaño y zip

- clean = **250,726,741** bytes
- log   = **250,726,741** bytes (`stat` real)
- `classes2.dex` comprimido:
  - clean: 3,201,845 bytes
  - log:   3,202,133 bytes (**+288**)
- El APK total queda igual porque el padding/bloque de firma absorbe la diferencia. No es un tamaño copiado; los md5 son distintos y el contenido de classes2 difiere.

## 4. Firma/empaquetado

- `resources.arsc` y `.so`: **Stored**.
- `zipalign -c -v 4`: OK.
- v3 = true, v2 = false con v2+v3.
- Prueba `--v2 true --v3 false`: v2 = true.
- Verificado con apksigner de build-tools 35. Certificado platform.
- Sin assets en la raíz.

## 5. Log.e de MotoCamera5 — sí se dispara

- `adb logcat -d -s MotoCamera5` tras abrir cámara/foto:
  - **1 ocurrencia** de `displayCameraErrorDialog suppressed`
  - stack:
    ```
    java.lang.Exception: camera error dialog suppressed
      at com.motorola.camera.Controller.displayCameraErrorDialog(SourceFile:4)
      at com.motorola.camera.Controller.stateChanged(SourceFile:869)
      at ...Fsm.fireChangeEvent ...
    ```
- El diálogo sigue oculto, pero el error ya queda en logcat.

## 6. ERROR_BUFFER — stream identificado

- Foto: `ERROR_BUFFER = 1`.
- Puntero del log: `0xb400007b82f12e58`.
- En el log de configuración:
  ```
  camxhal3.cpp configure_streams() stream[0] = 0xb400007b82f12e58
      format 34 (IMPLEMENTATION_DEFINED), width 1440, height 1080
  chifeature2base SetChiStreamInfo() RealTime: Not Supported : 0xb400007b82f12e58
  ...
  camxhaldevice Notify() error_stream 0xb400007b82f12e58
  TBM handle is null ... Port:0 Type:0
  ```
- `dumpsys media.camera`:
  ```
  Stream[0]: 1440 x 1080, format 0x22 (34), uso preview
  Stream[1]: 4096 x 3072, format 0x21 (33), JPEG/BLOB
  ```
- Conclusión: el `ERROR_BUFFER` es del **stream de preview en tiempo real (1440×1080)**, no del RAW/JPEG del burst. **No hay evidencia de pérdida de frame del burst**; la foto JPEG se completa.

## 7. Cámara lenta

- `VID_20261128_123453138.mp4`: 720p, **512 frames**, 17.06 s, AAC.
- Log: `High speed fps ranges: [[30, 120], [120, 120]]`.
- **ERROR_BUFFER = 0**; **HdrDetectMeta = 0**.
- 512 frames / ~4.3 s reales ≈ 120 fps de captura; contenedor 30 fps.

## 8. Foto/orientación

- `IMG_20261128_123401319.jpg`, 4096×3072.
- EXIF Orientation = **6 (RightTop)**, correcto para retrato.
- `HDR_BST HdrDetectMeta NULL`, `CHIGPU rotation=1`, `motmakernote NULL` (cosmético).

## 9. 0.5×/ultra-wide — intento

- Con parches en `hasCamera`, `getCameraId(BACK_WIDE)="2"` y `getCameraType("2")=BACK_WIDE` **aparece el botón 0.5**.
- Pero al capturar, la foto sigue saliendo de la principal:
  - EXIF `FocalLength 4710/1000` (4.71 mm), 25 mm eq., no la wide.
- Incluir `BACK_WIDE` en `getCameraTypes()` (corregido con `keySet()`) hace que camera5 intente inicializar la cámara 2 y crashea más profundo:
  - `NullPointerException` en `SettingsHelper.isVideoStabilizationConfigured` / `getCameraCharacteristic` null.
  - Antes también `ClassCastException` por pasar `EnumMap` en vez de `keySet()`; corregido, pero aparece el NPE de características.
- Conclusión: no basta mapear el tipo; falta portar la **inicialización de características/config de la cámara 2** para camera5. Revertido; la build instalada no incluye estos parches.
- Se probó en caliente (`adb install -r` + `am force-stop/start`) y después con **reinicio en frío**.

## 10. Macro / 4K60

- **Macro**: no hay modo macro explícito en la UI; `MACRO_MODE_WITH_WIDE` eliminado. No probado.
- **4K60 largo**: el hardware/ROM no expone 4K60; forzando prefs sigue grabando 1080p30. No aplica el parche térmico.

## 11. Flags

`app_feature_marvel` 69 flags: `DISABLE_MCF` presente; `MACRO_MODE_WITH_WIDE` y `QCFA_SINGLE_SESSION_WITH_MCF` ausentes.

## 12. Parches no aplicados (21)

```
settings_fragment_postproc_profile
rbh_gate_in_sensor_crop_by_profile
mcf_apply_postproc_nr_edge
iq_override_profile_scene
save_apply_custom_lut
save_export_clean_bayer_raw
photo_apply_custom_capture_overrides   (equivalente manual)
gallery_skip_processing_uri_for_gphotos
gallery_disable_exit_on_swipe_for_gphotos
attach_effects_selector
show_effects_shortcut
open_effects_instead_of_google_lens
remove_viewfinder_lens_availability_check
dismiss_effects_on_activity_transition
hide_retired_google_lens_setting
remove_google_lens_preference
video_mediarecorder_scale_bitrate
video_thermal_stepdown_60fps
symbol_enqueue_raw_sensor_locals
symbol_enqueue_raw_sensor_body
hdr10_hide_icon_above_60fps
```

## 13. Fuente / aclaraciones

- Decompilación exacta de la build clean: `/run/media/ivan/lineage/tmp/cam5-installed-src` (la build log difiere sólo en classes2 del logging del diálogo).
- `ctwo ≠ marvel`: donante camera5 = marvel; motor/repo = ctwo.
- Fingerprint `msi:16` = vendor.
- El diálogo suprimido ahora loguea stack.

## 14. Backups

```
cam5-2cam.apk                md5 775b4e01...  sha256 d9b379b4...  (INSTALADA)
cam5-installed-clean.apk     md5 4b3e54b1de7edee05806ea8c5b569163
cam5-installed-flagsfix.apk  md5 c01a0937...
cam5-installed-47d13c.apk    md5 47d13ce5...
cam5-stable-no-mcf.apk       md5 16f97ca4...
MotCamera4-malmo-stock.apk   md5 a88d16ce...
```

## 15. Pruebas finales (2026-11-28 12:47–12:53)

| Prueba | Resultado |
|---|---|
| Foto principal | `IMG_20261128_124737155.jpg`, 4096×3072, focal 4.71 mm, Orientation 6 |
| Retrato | `IMG_20261128_125227131.jpg`, 4096×3072, focal 4.71 mm |
| Frontal | `IMG_20261128_125243520.jpg`, 3280×2460, focal 3.28 mm |
| Vídeo por defecto | `VID_20261128_125118408.mp4`, 1920×864, 30 fps, H.264 ~20 Mbps, AAC 256 kbps |
| Slow-mo | 720p, 120 fps de captura (`[[30,120],[120,120]]`), 512 frames/17.06 s, `ERROR_BUFFER=0` |
| 4K60 forzado en prefs | `video_resolution=3840x2160`, `video_frame_rate.BACK=60`; el archivo sale **1920×1080 30 fps** |
| Macro | No hay modo macro; no se pudo probar dedicado |
| ERROR_BUFFER foto | 1, stream preview 1440×1080 format 34 |
| Log.e MotoCamera5 | 1 vez, stack `Controller.stateChanged` |
| Estabilidad | Sin crash en foto/retrato/frontal/vídeo/slow-mo |

### 4K60
El G85/ROM **no expone 4K60**: aun forzando las prefs, Camera5 graba 1080p30. El parche `video_thermal_stepdown_60fps` no es aplicable porque no hay 4K60 real. No se puede hacer la prueba larga 4K60.

### Macro
No hay modo macro explícito en Camera5; `MACRO_MODE_WITH_WIDE` fue eliminado. Forzar `BACK_MACRO`/wide requiere la misma inicialización de características de la cámara 2 que falla para 0.5× (NPE en `getCameraCharacteristic`/`isVideoStabilizationConfigured`). No se pudo habilitar macro dedicado.

## 16. ERROR_BUFFER/HDR/GPU: baseline del HAL

Prueba comparativa con **camera4 stock** (`com.motorola.camera3`) en la misma sesión:

| Log | camera5 | camera4 |
|---|---:|---:|
| `ERROR_BUFFER` | 1 | **1** |
| `HdrDetectMeta NULL` | 1 | **1** |
| `CHIGPU rotation = 1` | 1 | **1** |

Conclusión: esos tres no son fallos de camera5 ni del motor custom; el **HAL/CHI de malmo** los emite también con la cámara stock. `ERROR_BUFFER` sigue siendo del stream de preview 1440×1080; no hay evidencia de pérdida de frames del burst. No se corrigen desde la app.

## 17. Estado final

- Build instalada: `cam5-2cam.apk`, md5 `775b4e01b1b160bbb50395c5ae739803`, **corriendo desde `/product`**.
- Pruebas en caliente y **reinicio en frío** realizados; el script se corrió antes y después del reinicio.
- Limitaciones reales: 0.5×/macro requieren inicialización de características de la cámara 2; 4K60 no existe en el hardware/ROM.

## 18. Cierre de los cuatro puntos abiertos

### 18.1 /product vs /data/app
- Se ejecutó `pm uninstall-system-updates com.motorola.camera5`.
- Ahora `pm path` = `/product/priv-app/MotCamera5/MotCamera5.apk`.
- md5 `/product` = `775b4e01b1b160bbb50395c5ae739803`; es la build autoritativa.
- `pm path` y `md5` coinciden; ya no hay update de `/data/app`.

### 18.2 Reinicio en frío
- `adb reboot` completo; `sys.boot_completed=1`.
- `verify_cam5.sh` tras el reinicio: **0 fallas, 7 avisos**.
- Sin errores `privapp` en el boot; permisos normales denegados (storage/phone).
- `/product` verificado tras el boot.

### 18.3 Causa real del Log.e
Contexto previo al `MotoCamera5: displayCameraErrorDialog suppressed`:

```
VendorTagDescriptor: lookupTag: 'EnableRAWSVQ' does not exist
VendorTagDescriptor: lookupTag: 'vstab_smarteis_support' does not exist
VendorTagDescriptor: lookupTag: 'photo_mode_high_resolution_sizes' does not exist (x2)
VendorTagDescriptor: lookupTag: 'supports_mcf' does not exist
VendorTagDescriptor: lookupTag: 'supports_reproc' does not exist
SettingsManager: hasAllPhysicalCameras reported:2, expected: 3
MotoCameraController: stateChanged: sensor missing, getNumberOfCameras: 2
```

- Causa: camera5 espera **3 cámaras físicas** (config marvel) y el HAL de malmo reporta **2**; faltan las cámaras wide/macro.
- El argumento `Z` del método es el aviso de error de sensor; se suprime el diálogo pero queda el Log.e.
- No se corrige con flags: requiere que camera5 acepte 2 cámaras o portar las características de la cámara 2.

### 18.4 4K: ¿hardware o app?
- `dumpsys media.camera`: **el HAL no anuncia 3840×2160**.
- `media_profiles_V1_0.xml`: sí contiene entradas 2160p, pero el HAL no expone ese tamaño.
- Forzando `video_resolution=3840x2160` y `video_frame_rate.BACK=60`, Camera5 grabó **1920×1080 30 fps**.
- Conclusión: **el HAL/ROM de malmo no expone 4K**; no es que la app ignore las prefs. `video_thermal_stepdown_60fps` no aplica.

### 18.5 Retrato y 16:9
- Retrato: la primera prueba salió borrosa (fallo de AF puntual). Repetida con la config 2-cámaras: **enfoca nítido, pero sin bokeh** (MCF/motor de retrato desactivado).
- Vídeo 16:9: con `video_aspect_ratio.BACK=16x9` y `video_resolution=1920x1080`, el archivo sale **1920×1080 30 fps** (no 864). El default 21:9 de marvel era 1920×864.
- Prefs restauradas al valor original tras la prueba.

### 18.6 Estado
- Build /product `775b4e01…`, app abierta sin crash.
- Avisos residuales: v2 no emitida (v3 válida), permisos storage/phone denegados normales y HAL sin 4K. “Sensor missing” y Log.e quedaron resueltos con la config 2-cámaras.

## 19. Estado final con config de 2 cámaras

- Se reemplazó `assets/config_device_marvel` por una versión con:
  - `camera-type = ["BACK_MAIN","FRONT_MAIN"]`
  - `camera-mapping` recortado a 2 entradas
  - `physical-camera-count = 2`
- Build resultante: `backups/cam5-2cam.apk`
  - md5 `775b4e01b1b160bbb50395c5ae739803`
  - sha256 `d9b379b4...`
  - tamaño 250,726,765
- Instalada en `/product/priv-app/MotCamera5/MotCamera5.apk`; `pm uninstall-system-updates` ejecutado.
- Reinicio en frío: `sys.boot_completed=1`.
- **Log.e `MotoCamera5` = 0**; ya no aparece “sensor missing” porque la app espera 2 cámaras y el HAL reporta 2.
- Foto principal: `IMG_20261128_132109503.jpg`, 4096×3072, nítida.
- Retrato: `IMG_20261128_132127642.jpg`, 4096×3072, **enfoca nítido pero sin bokeh** (MCF/motor de retrato desactivado). El borroso anterior fue un fallo de AF puntual.
- Vídeo: `VID_20261128_132149683.mp4`, 1920×864 30 fps, AAC 256 kbps, sin regresión.
- `media_profiles`: se quitaron los caps 4K (`maxFrameWidth 4096`/`maxFrameHeight 2160`) en `/product` y `/system`; md5 `bc6de4c2b43bb9c93c1e05505d805f95`; AAC intacto.
- `ERROR_BUFFER`/HdrDetect/GPU siguen apareciendo 1 vez, igual que camera4 stock: son baseline del HAL, no de camera5.
- 0.5×/macro: no incluidos; la config 2-cámaras elimina la expectativa de wide/macro y el error de arranque.
- Avisos restantes reales: v2 no emitida (v3 válida), permisos storage/phone denegados normales, HAL sin 4K; nada de camera5.

## 20. Intento de port profundo (mapeo real de malmo)

- Se extrajo la config real de Camera4: `assets/config_devices_malmo`.
  - Tipos: `BACK_MAIN, FRONT_MAIN, BACK_WIDE, BACK_MACRO`
  - Sensores: `mot_imx882`, `mot_s5kjd1`, `mot_s5k4h7`, `mot_s5k4h7_macro`
  - `physical-camera-count = 3`
- Se inyectó solo ese mapeo en la config de Camera5 conservando el resto de su pipeline.
- El HAL reporta **3 dispositivos** (`dumpsys media.camera`: 0,1,2) con sensores `mot_imx882`, `mot_s5kjd1`, `mot_s5k4h7`.
- Aun así Camera5 sigue reportando:
  `hasAllPhysicalCameras reported:2, expected: 3`
  `stateChanged: sensor missing, getNumberOfCameras: 2`
- Conclusión: la wide/macro no se expone como **cámara lógica separada**; camera5 la busca como `BACK_WIDE` independiente. No basta config: hay que implementar integración Camera2 de cámara lógica/física (physical ID dentro de la cámara principal o sesión multi-cámara).
- Revertido a la config 2-cámaras; build `/product` md5 `775b4e01…`, Log.e=0.

## 21. Sonda Camera2: por qué no se puede portar la wide con config

Se compiló una app Camera2 de prueba y se instaló incluso como **priv-app** (`/product/priv-app/CamProbe`).

Resultado:

```
getCameraIdList=[0, 1]
id=0 facing=BACK  physical=null keys=84
id=1 facing=FRONT physical=null
```

- Ni como app privilegiada aparece la cámara `2` ni un physical ID de wide.
- La API Camera2 pública/privilegiada de malmo solo expone **main y front**.
- Camera4 sí muestra 0.5×/macro, pero usa una **extensión vendor privada de Motorola**, no la API estándar.
- Al probar captura 0.5× en Camera4 modificada, el proceso nativo crasheó:
  `SIGSEGV in McfBGSnapshotPr` (`com.motorola.camera3`).

Conclusión: portar 0.5×/macro a Camera5 ya no es config JSON ni smali de mapeo; requiere implementar el acceso vendor privado de Motorola (o el HAL), y la propia Camera4 modificada es inestable en esa ruta. La build estable queda en 2 cámaras.

## 22. Estado tras el intento

- Camera5 `/product` md5 `775b4e01b1b160bbb50395c5ae739803` (config 2 cámaras).
- `pm path` = `/product/priv-app/MotCamera5/MotCamera5.apk`.
- Log.e de sensor missing = 0.
- Sonda eliminada de `/product/priv-app/CamProbe`.
- Camera4 sigue instalada como fallback; su 0.5× puede crashear en la build modificada.

## 23. Prueba con Camera4 stock Moto-signed

- Se instaló `MotCamera4-malmo-stock.apk` (md5 `a88d16ce...`) en `/product`.
- Se seleccionó 0.5× y se capturó:
  - `IMG_20261128_133005823_HDR.jpg`
  - **3264×2448**, `FocalLength 1660/1000` (**1.66 mm**) → wide real.
  - La foto se guardó correctamente.
- Después de guardar, el proceso crasheó:
  `SIGSEGV in McfBGSnapshotPr` (com.motorola.camera3).
- La app **stock Moto-signed** sí accede a la wide; Camera2 pública/privilegiada sigue mostrando `[0,1]` y `physSet=[]`.
- Conclusión: el acceso a wide es una **vía privada de Motorola**, no Camera2 estándar. Reutilizarla en Camera5 exige:
  - ingeniería inversa del HAL/FSM privado de Moto, o
  - re-firmar/instalar con la clave Moto (no disponible), o
  - dejar Camera4 stock como app de 0.5× (pero crashea después de capturar).

## 24. Estado actual

- Camera5: `/product`, md5 `775b4e01...`, config 2 cámaras, estable, Log.e=0.
- Camera4: **stock Moto-signed** md5 `a88d16ce...` instalado; 0.5× guarda wide pero crashea.
- Backup Camera4 modificada: `backups/cam4-modded-81fb.apk` (md5 `81fb8bda...`).
- Sonda Camera2 eliminada del sistema; paquete de prueba retirado (puede requerir reinicio para limpiar el paquete huérfano).

## 25. Ingeniería inversa de la cámara oculta ID 2

- Sonda Camera2 normal y priv-app: `getCameraIdList=[0,1]`, pero **`getCameraCharacteristics("2")` sí funciona** (back, 83 claves).
- `openCamera("2")` falla en la sonda solo por falta de looper; no se llegó a probar sesión.
- Se parcheó Camera5:
  - `getCameraTypes()` incluye `BACK_WIDE`.
  - `hasCamera(BACK_WIDE)=true`, `getCameraId(BACK_WIDE)="2"`, `getCameraType("2")=BACK_WIDE`.
  - `getCharacteristics(String)` con fallback a `CameraManager.getCameraCharacteristics`.
- Resultado: Camera5 encuentra el ID2, pero falla al inicializar:
  `pic size result is null`
  `normalFormats or slowMoFormats is null`
  y luego `NullPointerException` en `SettingsHelper.isVideoStabilizationConfigured` / `isVideoNightVisionKeySupported`.
- Causa: la cámara 2 es **vendor-only**; no expone `StreamConfigurationMap`/formatos públicos utilizables por Camera2. Camera4 la usa con configuración/sesión privada de Motorola.
- Conclusión: no se puede completar el port desde smali/config. Haría falta reverse engineering del **HAL/proveedor vendor** (blobs) o la clave Moto; no es viable a nivel app.
- Revertido a la build 2-cámaras `/product` md5 `775b4e01...`; Log.e=0 y app estable.

## 26. Reverse Camera2 ID2: hallazgo y límite

- La sonda Camera2 confirmó que **ID2 sí tiene StreamConfigurationMap completo**:
  - JPEG/YUV/PRIVATE hasta **3264×2448**
  - 27 tamaños, RAW_SENSOR 3264×2448.
- Es decir, la wide **no es solo vendor**: Camera2 puede consultarla y, en teoría, abrirla.
- Se inyectaron sus características en el mapa de `GetCharacteristicsRunnable$1` antes de `processCharacteristics` y se activó BACK_WIDE con config de 3 cámaras.
- Camera5 sigue crasheando porque su pipeline de settings asume características no nulas para todas las cámaras configuradas:
  - `pic size result is null`
  - `normalFormats or slowMoFormats is null`
  - `NullPointerException` en `SettingsHelper.isVideoStabilizationConfigured` / `isVideoNightVisionKeySupported`
- El siguiente paso real sería portar la lógica exacta de `GetCharacteristicsCallable` de Camera4 (cómo añade IDs ocultos y rellena el mapa) y hacer null-safe todos los settings de vídeo; es un cambio de varias clases, no un parche único.
- Revertido a build estable 2 cámaras `/product` md5 `775b4e01...`, Log.e=0.

## 27. Reverse de Camera4: por qué Camera4 sí y Camera5 no

- `GetCharacteristicsCallable` de Camera4 **también usa `CameraManager.getCameraIdList()`**; no hay magia de código.
- La diferencia es el **UID/firma**: Camera4 stock Moto-signed recibe **3 IDs** del servicio; Camera5 platform-signed recibe **2**.
- Camera2 ID2 tiene `StreamConfigurationMap` completo (3264×2448 JPEG/YUV/PRIVATE), así que el hardware sí puede.
- Inyectar ID2 en el mapa de Camera5 no basta: Camera5 no tiene `CameraData/CameraInfo` de Camera4 y su pipeline de settings revienta con características nulas (`isVideoStabilizationConfigured`, `isVideoNightVisionKeySupported`).
- Siguiente vía real: parchear el **camera service/framework** para exponer ID2 a Camera5, o replicar `CameraInfo` de Camera4 en Camera5. Ambas son cambios mayores.
- Estado: build estable 2 cámaras `/product` md5 `775b4e01...`, Log.e=0.

## 28. Framework patch: 0.5× REAL funcionando

- Se parcheó `/system/framework/framework.jar`:
  - `CameraManager.getCameraIdList()` ahora añade `"2"` a la lista.
  - Parche hecho con baksmali/smali **3.0.10** y API 34 (DEX 040).
  - md5 framework parcheado: `7bdadbd64ad634157f833e281b022d29`
  - Backup host: `backups/framework-patched-7bdadbd6.jar`
  - Backup original dispositivo: `/data/local/tmp/framework.jar.bak`
  - Original host: `/run/media/ivan/lineage/tmp/build/fw/framework-orig.jar`
- Camera5 `/product` con config de **3 cámaras** (main/front/wide):
  - md5 `a3ebadc27950b1014a399da743a9001f`
  - backup `backups/cam5-3cam-clean.apk`
- Reinicio en frío verificado.
- **0.5× real confirmado**:
  - Foto `IMG_20261128_144857435.jpg`
  - **3264×2448**, focal **1.66 mm**
  - Sin crash; `Log.e` de sensor missing = 0.
- Macro: intento con 4º tipo `BACK_MACRO` duplicando ID2 → `No usable preview size found`; descartado. Solo 0.5×/wide.

### Revertir
```bash
adb root; adb remount
adb push backups/framework-patched... # o usar /data/local/tmp/framework.jar.bak
# restaurar framework original:
adb shell 'cp /data/local/tmp/framework.jar.bak /system/framework/framework.jar'
# restaurar Camera5 2 cámaras (backup 775b4e01...)
adb reboot
```

### Caveats
- Framework modificado: una OTA/reflash puede sobrescribirlo.
- Todas las apps ven la cámara 2; si el HAL ya la listara, habría duplicado (en malmo no).
- La recuperación sigue disponible por recovery/ZIP.

## 29. Macro: resultado

- `MACRO_MODE_WITH_WIDE` reactivado: **no añade icono ni modo macro** en Camera5.
- `BACK_MACRO` como cuarto tipo reutilizando ID2: crashea con `No usable preview size found!`; descartado.
- Macro automático al acercar: no cambia; la foto sigue en principal (4.71 mm).
- **Macro práctico = 0.5× de cerca**: con la wide (ID2) y el sujeto cerca, la foto sale nítida:
  - `IMG_20261128_145106709.jpg`
  - **3264×2448**, focal **1.66 mm**
  - Enfoque correcto a distancia macro.
- Conclusión: Camera5 no tiene UI macro dedicada, pero el hardware macro es la wide; usar 0.5× cerca es la vía funcional.
- Build final: `/product` `a3ebadc2...` (3 cámaras), framework `7bdadbd6...`; Log.e=0.

## 30. Integración en el árbol de compilación

### Framework (código limpio)
- `frameworks/base/core/java/android/hardware/camera2/CameraManager.java`
  - Constante `PROPERTY_EXTRA_CAMERA_ID = "ro.camera.extra_id"`.
  - Helper privado `addExtraCameraIdIfConfigured()`:
    - no hace nada si la propiedad está vacía;
    - no duplica si el ID ya existe;
    - añade el ID al array solo cuando está configurado.
  - Aplicado a `getCameraIdList()` y `getCameraIdListNoLazy()`.
- `device/motorola/malmo/properties/system.prop`: `ro.camera.extra_id=2`.

### Camera5 prebuilt
- `device/motorola/malmo/camera5/Android.bp`
- `device/motorola/malmo/camera5/MotCamera5-malmo.apk`
  - md5 `a3ebadc27950b1014a399da743a9001f`
  - `presigned: true`, privileged, product_specific, `dex_preopt` off.
- `device/motorola/malmo/camera5/README.md`
- `device/motorola/malmo/device.mk`:
  - `TARGET_USES_MOTCAMERA5 := true`
  - `PRODUCT_SOONG_NAMESPACES += device/motorola/malmo/camera5`
  - `PRODUCT_PACKAGES += MotCamera5-malmo`
- `vendor/motorola/MotCamera-common/motcamera5-common.mk`:
  - añadidos `com.motorola.camera5` y `privapp-permissions-com.motorola.camera5`.

### Perfiles de medios
- `vendor/motorola/malmo/proprietary/vendor/etc/media_profiles_blair.xml`: sin caps 4K.
- `device/motorola/malmo/configs/media_profiles_V1_0.xml`: copia a `/product/etc`.
- AAC intacto.

### Camera4 / AI / sondas eliminadas
- `vendor/motorola/MotCamera4-sm6375/malmo/malmo.mk`: paquete `MotCamera4-malmo` desactivado.
- `vendor/motorola/MotCamera3AI-sm6375/malmo/malmo.mk`: paquete `MotCamera3AI-malmo` desactivado.
- Dispositivo: eliminados `/product/priv-app/MotCamera4-malmo`, `/product/app/MotCamera3AI-malmo` y paquetes `com.motorola.camera3*`.
- Todas las apps `com.ivan.camprobe*` eliminadas; artefactos de sonda borrados del host.
- Camera5 queda como única app de cámara instalada.

### Compilar después
```bash
cd /home/ivan/android/lineage
source build/envsetup.sh
lunch lineage_malmo
m -j$(nproc)
```
No hay build configurado todavía (`out/soong/build.ninja` no existe); la próxima compilación tomará estos cambios.

### Estado del teléfono
- Camera5 `/product` `a3ebadc2...`, framework `7bdadbd6...`.
- 0.5× real: 3264×2448, focal 1.66 mm.
- Log.e=0; Camera4/probes ausentes.

## 31. Intento de compilar la ROM

Comando:
```bash
bash -lc 'cd /home/ivan/android/lineage && source build/envsetup.sh && lunch lineage_malmo && m -j4'
```
- `lunch lineage_malmo` correcto: `TARGET_PRODUCT=lineage_malmo`, `OUT_DIR=out`.
- Fallos de Soong corregidos en el árbol:
  - `external/skia/Android.bp`: `libskia_skcms` con `vendor_available: true`.
  - `external/google-highway/Android.bp`: `libhwy` con `vendor_available: true`.
  - `external/XMP-Toolkit-SDK/Android.bp`: `xmp_toolkit_sdk` y `zuid_md5` con `vendor_available: true`.
- Tras esos fixes Soong ya no reporta errores de dependencias, pero la máquina tiene **14.5 GB de RAM** (mínimo recomendado 16 GB): Soong quedó más de 30 minutos analizando, con 28–40 GB en swap y sin generar el ninja. Se detuvo para no degradar el host.
- No es un error del port ni de Camera5; falta RAM para la primera generación completa del grafo.
- Recomendación: compilar en una máquina con **32 GB+ de RAM** (o build server). El árbol ya está listo; no hay que rehacer cambios.
- `out/` parcial se conserva para reanudar.

## 32. Blur en la cortina de notificaciones

Integrado en el árbol:
- `device/motorola/malmo/properties/vendor.prop`:
  - `ro.surface_flinger.supports_background_blur=1`
  - `ro.surface_flinger.max_frame_buffer_acquired_buffers=4`
- `vendor/lineage/release/aconfig/cp2a/com.android.systemui/notification_shade_blur_flag_values.textproto`:
  - `notification_shade_blur` = `ENABLED`.
- `compilar-malmo.sh`: preflight comprueba ambos.

No está activo en el teléfono actual porque el build no llegó a completarse; requiere una ROM nueva con SystemUI/SurfaceFlinger reconstruidos. El intento de build volvió a quedarse en Soong por los 14.5 GB de RAM y se detuvo.

## 33. Macro añadida (2026-11-29)

Se corrige el punto de §29: sí se puede añadir macro, y ya está integrada.

### Config (4 tipos, 3 cámaras físicas)
`assets/config_device_marvel` (y `_marvel2`) pasa a:

```
camera-type: ["BACK_MAIN","FRONT_MAIN","BACK_WIDE","BACK_MACRO"]
camera-mapping:
  BACK_MAIN   mot_imx882
  FRONT_MAIN  mot_s5kjd1, mot_gc32e1
  BACK_WIDE   mot_s5k4h7
  BACK_MACRO  mot_s5k4h7  (sensor-name-override mot_s5k4h7_macro)
physical-camera-count: 3
```

`BACK_WIDE` y `BACK_MACRO` comparten el id de vendor `2`; es el mismo sensor,
igual que en Camera4. `app_feature_marvel` recupera
`MACRO_MODE_WITH_WIDE = 1.515` y añade `AUTO_MACRO = 0` (apagado por defecto).
`iq_config_marvel` gana `mot_s5k4h7` y `mot_s5k4h7_macro` en
`lux-idx-to-std-params`.

### Por qué antes crasheaba
Al pulsar la flor, Camera5 llama `SettingsManager.setupPreviewSize()` y
`getPreviewSizes(BACK_MACRO)` devuelve la tabla vacía porque el tipo es un alias
del id 2 y Camera5 indexa tamaños por **tipo**, no por id. Resultado:
`RuntimeException: No usable preview size found!`. Igual para
`PICTURE_SIZE`/`VIDEO_SIZE` (`pic size result is null`,
`normalFormats or slowMoFormats is null`).

### Parche dex (2 métodos, `classes2.dex`)
1. `Setting.getSupportedValues(CameraType)`: si el tipo es `BACK_MACRO` y su
   lista es nula/vacía, devuelve la de `BACK_WIDE`.
2. `CacheBehavior.getKey(Setting, CameraType)`: usa la clave de `BACK_WIDE`
   también para `BACK_MACRO`.

Detalle y smali exacto: `device/motorola/malmo/camera5/MACRO-PATCH.md`.

### APK final
- `device/motorola/malmo/camera5/MotCamera5-malmo.apk`
- md5 `5c31de390fef0de48712249724670762`
- sha256 `06e1030daea22eb16444a336b384a3d08da5aca71947bf894b27019b3e5093f9`
- tamaño 259,658,016 bytes
- `preprocessed: true`, `presigned: true`, dex stored, `zipalign -p 4` OK,
  pasa `check_prebuilt_presigned_apk.py`; firma v3 platform.
- backup del 3-cámaras anterior: `/run/media/ivan/lineage/tmp/backups/cam5-3cam-a3ebadc2.apk`
  (md5 `a3ebadc27950b1014a399da743a9001f`).

### Pruebas en el teléfono (build como update de `/data/app`)
| Prueba | Resultado |
|---|---|
| Icono flor (macro) | aparece en la barra de zoom; al pulsarlo abre cámara 2 sin crash |
| Foto macro | `IMG_20261129_120700154.jpg`, 3264x2448, focal 1.7 mm, zoom digital 1.5x |
| Foto 1x | cámara 0, 3264x2448, focal 4.7 mm |
| Foto 0.5x | cámara 2, sin crash |
| Frontal | cámara 1, 3280x2460 |
| Vídeo corto | graba y para sin crash |
| Log.e sensor missing | 0 |

Nota: el `pm clear` usado durante las pruebas borró las prefs de Camera5 del
teléfono; se pueden restaurar desde
`/run/media/ivan/lineage/tmp/build/prefs-cam5.xml`. El APK macro quedó instalado
como update; para que sea el de `/product` hay que copiarlo a
`/product/priv-app/MotCamera5/MotCamera5.apk` (o flashear la ROM con el prebuilt
nuevo) y hacer `pm uninstall-system-updates com.motorola.camera5`.

## 34. Build con Camera5 macro integrada (2026-11-29)

Build de ROM completada:

- Log: `~/android/lineage/out/compilar-malmo-20261129-175716.log`
- Resultado: `build completed successfully (01:22:08)`, 33.554 pasos, 6,93/s.
- ZIP: `out/target/product/malmo/lineage-24.0-20261129-UNOFFICIAL-malmo.zip` (1,3 GB)
  y `lineage_malmo-ota.zip`, firmados con release-keys.
- `product.img` generado: 785 MB sparse (2.042.454.016 bytes lógicos).

Camera5 macro verificada **dentro de `product.img`**:

- Ruta: `/priv-app/MotCamera5-malmo/MotCamera5-malmo.apk`
- md5 `5c31de390fef0de48712249724670762`
- 259.658.016 bytes
- Extraída con `simg2img` + `debugfs` y comparada; coincide con el APK del árbol.

El aviso `WARNING: falta MotCamera5.apk en product/priv-app` era **falso positivo**:
el check de `compilar-malmo.sh` buscaba la ruta vieja
`product/priv-app/MotCamera5/MotCamera5.apk`, pero el módulo Soong
`MotCamera5-malmo` instala en `product/priv-app/MotCamera5-malmo/MotCamera5-malmo.apk`.
Corregido el script (`C5_OUT` acepta ambas rutas y el md5 esperado es el macro).

Otros checks del script: overlay IMS OK, CarrierConfig VoWiFi 99 operadores,
recovery ramdisk 19.613.818 bytes / header lz4 legacy.

Pendiente: flashear la ROM (sideload o fastboot) y, si queda el overlay manual
`/product/priv-app/MotCamera5/MotCamera5.apk`, borrarlo para no tener dos copias
del mismo paquete; la ruta nueva es `MotCamera5-malmo`.
