# Reporte de verificación — Cámara Moto Camera 4 en malmo

- **Fecha:** 2026-11-23, 19:52–20:18 (America/Monterrey)
- **Equipo:** Moto G85 5G (`malmo`), LineageOS 24.0-20261124-UNOFFICIAL, kernel `6.1.145-Mantecado`
- **Build instalada:** 2026-11-23 18:12 (ya incluye `libenginepostproc.moto.so`, `libportrait_repair_ppl3_ocl.so` y `libsdk_sr.so`)
- **App:** Moto Camera 4 `com.motorola.camera3`, versión `9.1.27.59`
- **Cámaras:** 3 dispositivos (0 = principal trasera, 1 = frontal, 2 = ultra gran angular/macro)
- **Método:** automatización por `adb` (toques + intents), validación de archivos con ImageMagick/ffprobe,
  revisión de `logcat -b crash`, tombstones y logs de CamX.

> La app se probó en su estado real. La mayoría de las pruebas se hicieron con el teléfono
> apoyado; por eso algunas primeras fotos salieron oscuras (no es falla de la cámara).
> Donde se necesitó validar imagen, se comprobó que la escena estuviera iluminada.

## Resultado global

**24 comprobaciones:** 14 correctas, 2 parciales, 8 con falla.

| # | Modo / función | Cámara | Resultado | Detalle |
|---|---|---|---|---|
| 1 | Foto (HDR) | Trasera | ✅ | 4096×3072, 4.4 MB |
| 2 | Foto | Frontal | ✅ | 3280×2460, 2.5 MB |
| 3 | Zoom 2x | Trasera | ✅ | 4096×3072 (zoom digital) |
| 4 | Ultra gran angular 0.5x | Trasera | ❌ | SIGSEGV al disparar; deja `.pending-*.jpg` |
| 5 | Macro | Trasera | ❌ | Mismo SIGSEGV al disparar |
| 6 | Retrato | Trasera | ❌ | Mismo SIGSEGV al disparar |
| 7 | Retrato | Frontal | ✅ | 3280×2460 |
| 8 | Pro | Trasera | ✅ | 4096×3072 |
| 9 | Night Vision | Trasera | ✅ | 4096×3072, 5.2 MB |
| 10 | Ultra-Res | Trasera | ✅ | 8192×6144 (50 MP), 10 MB |
| 11 | Panorámica | Trasera | ⚠️ | Abre y arranca; no se pudo completar sin paneo físico |
| 12 | Modo diorama | Trasera | ❌ | SIGSEGV al disparar |
| 13 | Captura doble | Trasera + frontal | ✅ | Compuesto 1080×1920 |
| 14 | Cabina de fotos | Frontal | ⚠️ | Captura tomas individuales; no se confirmó el collage final |
| 15 | Escáner | Trasera | ✅ | Captura y abre editor Adobe Scan |
| 16 | Color directo | Trasera | ✅ | 4096×3072 |
| 17 | Vídeo 1080p | Trasera | ✅ | H.264 1920×1080, ~20 Mbps, 3.7 s; audio AMR-NB ⚠️ |
| 18 | Vídeo 1080p 0.5x | Trasera | ✅ | H.264 1920×1080, 3.7 s |
| 19 | Vídeo | Frontal | ❌ | NPE al entrar a Vídeo con la frontal |
| 20 | Cámara lenta | — | ❌ | `ArithmeticException: divide by zero` al entrar |
| 21 | Cámara rápida (timelapse) | — | ❌ | NPE (`mVideoFrameSize`) al entrar |
| 22 | Flash | Trasera | ✅ | EXIF `Flash=9` (disparó), foto válida |
| 23 | Temporizador 3 s | Trasera | ✅ | Captura después del conteo |
| 24 | Lanzamiento por gesto/CLI | — | ❌ | `NoClassDefFoundError: ISnippetCliObserver$Stub` |

## Fallas

### F1. Retrato trasero, 0.5x, Macro y Diorama: cierre al disparar (misma causa)

Los cuatro modos mueren con **SIGSEGV (null deref, addr 0x28)** en el hilo
`McfBGSnapshotPr` de `libmcf-jni.so`, justo al capturar. La foto queda como
`/sdcard/DCIM/Camera/.pending-*.jpg` y la app se cierra.

Antes del SIGSEGV, CamX reporta que el nodo **OPE** no obtiene el buffer *LTM DC*:

```text
W CamX: [PPROC] camxopenode.cpp:11637 ProcessingNodeFenceCallback()
  ZSLPreviewRaw_LT1080p_OPE0 failed to get LTM DC CmdBuf:0x0 for reqId:134 ...
E CamX: [CORE] camxnode.cpp:2434 ProcessRequest() An Error occured with RequestId 83
  ... Node: ZSLPreviewRaw_LT1080p_UWDC_FDManager0 inErrorState: 1
```

- En **retrato trasero** falla `ZSLPreviewRaw_LT1080p_OPE0` (cámara principal).
- En **0.5x/Macro** falla `ZSLPreviewRaw_LT1080p_UWDC_OPE0` (cámara id 2, ultra gran angular).

**Interpretación:** todo apunta a que el HAL entrega un resultado nulo/incompleto
cuando el OPE no consigue el buffer LTM; la app no valida ese nulo y el hilo de snapshot
posterior (`McfBGSnapshotPr`) desreferencia `0x28`. **Las libs agregadas en la build no
lo corrigen** (ya están instaladas y el crash persiste); el problema apunta a
configuración/tuning del HAL de cámara (LTM/OPE) o a una diferencia con el vendor stock.

Evidencia: [`logs/crash-snapshot-trasero.txt`](logs/crash-snapshot-trasero.txt),
[`logs/camx-errores.txt`](logs/camx-errores.txt),
[`logs/log-ultrawide-completo.txt`](logs/log-ultrawide-completo.txt) y
[`logs/tombstone_06.txt`](logs/tombstone_06.txt).

### F2. Cámara lenta: crash inmediato al entrar

```text
java.lang.ArithmeticException: divide by zero
  at com.motorola.camera.VideoHelper.getRecorderDataForMode(SourceFile:299)
  at com.motorola.camera.VideoHelper.getMediaRecorderDataForCurrentMode(SourceFile:8)
  at com.motorola.camera.fsm.camera.modes.VideoMode.getSessionStreamRequest(SourceFile:0)
```

Ocurre en trasera y frontal, antes de grabar. El caché de la app solo tiene perfil
slow-mo para `BACK_MAIN` (`1280x720x120`); `BACK_WIDE`, `BACK_MACRO` y `FRONT_MAIN`
están vacíos. Es consistente con que la app divida entre 0 al resolver el perfil para
la lente/modo activo.

Evidencia: [`logs/crash-camara-lenta.txt`](logs/crash-camara-lenta.txt).

### F3. Vídeo frontal y Cámara rápida: NPE al inicializar vídeo

```text
java.lang.NullPointerException: Attempt to read from field
'android.util.Size ...MediaRecorderData.mVideoFrameSize' on a null object reference
  at ...VideoMode.getSessionStreamRequest(SourceFile:4)
```

- **Vídeo frontal:** falla al entrar a Vídeo con la cámara frontal seleccionada.
- **Cámara rápida (timelapse):** falla al entrar al modo.

El perfil de grabación (`MediaRecorderData`) se resuelve nulo para esos casos; la app
no lo comprueba antes de leer `mVideoFrameSize`.

Evidencia: [`logs/crash-video-frontal.txt`](logs/crash-video-frontal.txt),
[`logs/crash-camara-rapida.txt`](logs/crash-camara-rapida.txt).

### F4. Lanzamiento por gesto/CLI: clase del framework Moto ausente

```text
java.lang.NoClassDefFoundError: Failed resolution of: Landroid/app/ISnippetCliObserver$Stub;
  at com.motorola.camera.Camera.hasCliFreeRotationFeature(SourceFile:9)
  at com.motorola.camera.cli.camera.CliCameraActivity.onCreate(SourceFile:3)
```

Afecta a `STILL_IMAGE_CAMERA_CLI` (ruta que usa el gesto de abrir cámara) y a
`LaunchActionCli` (intent de `VIDEO_CAPTURE`). La app prebuilt espera una clase
oculta del framework de Motorola que LineageOS no trae. Abrir la app desde el ícono
sí funciona.

Evidencia: [`logs/crash-cli.txt`](logs/crash-cli.txt).

## Observaciones (no bloqueantes)

- **Audio de vídeo en AMR-NB:** los MP4 se graban con `amr_nb`, 8 kHz, mono,
  ~12.8 kbps (verificado con ffprobe y con `c2.android.amrnb.encoder` en logcat).
  Hay perfiles AAC en `/vendor/etc/media_profiles_blair.xml`, pero la app elige AMR.
  La imagen es correcta; el audio suena telefónico.
- **Panorámica** y **Diorama** dependen del movimiento físico; Panorámica solo se
  validó hasta el arranque de la captura. Diorama sí se pudo disparar y crashea (F1).
- **Cabina de fotos** dispara tomas y llena las ranuras, pero no se vio un archivo
  de collage separado; habría que revisar la galería para confirmar el resultado final.
- Los archivos `.pending-*.jpg` que dejan los crashes son restos; se pueden borrar.

## Qué funciona (resumen)

Foto trasera/frontal, 2x, retrato frontal, Pro, Night Vision, Ultra-Res 50 MP,
Captura doble, Escáner (con editor), Color directo, vídeo trasero 1080p, vídeo 0.5x,
flash y temporizador.

## Recomendaciones

1. **F1 (lo más importante):** probar una app de cámara alterna (Aperture/GCam/OpenCamera)
   para separar app vs HAL. Si la alterna también falla en 0.5x/retrato, el problema es
   del HAL/tuning de CamX (LTM/OPE); si funciona, es de Moto Camera. Mientras tanto,
   evitar retrato trasero, 0.5x, macro y diorama.
2. **F2/F3:** ocultar Cámara lenta y Cámara rápida del carrusel (o desactivarlas) y no
   usar vídeo frontal hasta corregir la resolución de perfiles; requiere parchear la app
   prebuilt o completar los perfiles que espera.
3. **F4:** portar un stub de `ISnippetCliObserver` o desactivar el gesto; solo afecta el
   lanzamiento por gesto/CLI, no el uso normal desde el ícono.
4. **Audio:** revisar por qué Moto Camera elige AMR-NB; si se busca calidad, forzar AAC.

## Artefactos

- `capturas/` — pantallas de cada modo y del menú “Más”.
- `muestras/` — fotos y vídeos válidos de referencia (trasera, frontal, retrato frontal,
  Pro, Night Vision, Ultra-Res, doble, flash, temporizador, vídeo 1080p y vídeo 0.5x).
  `ultra-res.jpg` está reducida a 2000 px para que el paquete no pese de más (el original
  del teléfono es 8192×6144).
- `logs/` — pilas de crash, tombstone y log completo del crash de ultra gran angular.

---

# Actualización 2026-11-23 20:55

## VoLTE: verificado con llamada real (funciona)

- Llamada de prueba al buzón (`*86`): `ImsPhoneCallTracker` marcó `DIALING → ALERTING →
  ACTIVE` sobre `ImsCall` con `networkType: 13` (LTE), en ~1 s.
- Se mantuvo **ACTIVE 62 segundos en LTE**; no hubo CS fallback a UMTS/3G (a diferencia
  del 22 de noviembre, que caía a 3G a los ~40 s).
- `org.codeaurora.ims/.ImsService` está enlazado y el registro IMS queda activo.
- **VoWiFi sigue sin estar disponible**: la config del operador 334140 no incluye
  `carrier_wfc_ims_available_bool`; no es un fallo de la ROM.

## Funcionamiento general: sin bugs ajenos a la cámara

- Todos los tombstones/crashes/ANRs de este arranque son de `com.motorola.camera3`
  (pruebas de cámara). No hay crashes de otras apps.
- 55 sensores activos; huella OK (0 muertes de HAL); Bluetooth ON sin crashes;
  batería 100 % a 28 °C; 21 GB usados de 227 GB; sin denegaciones SELinux.
- Datos móviles y ubicación están apagados por ajuste del usuario (no es falla).

## Prueba del kernel stock: NO es el kernel

- Se arrancó temporalmente el kernel stock `6.1.145-android14-11-geaa643a2c0ee-ab14763719`
  con el sistema Lineage (`fastboot boot`, sin flashear).
- Con el kernel stock, la captura 0.5x **sigue fallando igual**:
  `ZSLPreviewRaw_LT1080p_Op_OPE0 failed to get LTM DC CmdBuf:0x0` y SIGSEGV en
  `McfBGSnapshotPr`.
- Conclusión: el crash de los modos traseros con postprocesado **no lo causa el kernel
  Mantecado**; está en el HAL/tuning de CamX (OPE/LTM) o en el cliente de postprocesado.
- Nota: tras el boot con kernel stock, `/data` quedó bloqueado (CE) hasta meter el PIN;
  al reiniciar vuelve el kernel Mantecado normal.

## Mitigación aplicada: Cámara lenta fuera del carrusel

- Se usó el modo edición de Moto Camera (mantener presionado un modo) y se arrastró
  **Cámara lenta** al panel “Más”. Ya no aparece en el carrusel principal y el cambio
  persiste en las preferencias de la app.
- “Cámara rápida” sigue disponible en “Más”; se puede seguir usando por error, pero está
  menos accesible. Ocultarla del todo requiere modificar la app.

## Fix de libs para el build (pendiente de aplicar)

Faltan en `/system` y `/system_ext` estas libs que stock sí tiene en `/system/lib64`:

- `android.hardware.camera.common-V1-ndk.so`
- `android.hardware.camera.device-V1-ndk.so`
- `android.hardware.camera.provider-V1-ndk.so`
- `android.hardware.camera.provider@2.4.so`

Sin ellas `libmotopostprocclient.so` no carga (`PostProc-Wrapper: dlopen ... failed`).
Al ponerlas en vivo, el cliente cargó, pero el crash por LTM DC persistió: son una
pieza real que falta, aunque no la causa única del crash.

El árbol `~/android/lineage` está en `/home`, montado **ro**, así que no se pudo editar
desde aquí. Queda listo:

```
cam-test/aplicar-fix-libs-camara.sh
```

Hay que remontar `/home` en rw (o ejecutarlo con permisos) y recompilar.

## Prueba con app alterna (OpenCamera): limite de acceso a la cámara 2

- Se instaló OpenCamera 1.56.2 (F-Droid). Por defecto usaba la **API de cámara original**
  (Camera1), que solo veía frontal/trasera.
- Se cambió a **Camera2 API**: con ella capturó sin problemas la principal
  (4096×3072) y la frontal (3280×2460), también sin crashes.
- Pero OpenCamera **no expone la cámara 2** (ultra gran angular): la alternancia solo
  pasa entre frontal y trasera lógica, su zoom va de 1x a 10x, y no apareció el botón
  multi-cámara. La cámara 2 es una **cámara física** dentro de la cámara lógica
  trasera; Moto Camera la usa por ID físico, OpenCamera no.
- Por eso no se pudo hacer la comparación 0.5x. Se necesitaría una app que use
  `getPhysicalCameraIds()`/`Camera2` físico, o parchear Moto Camera.
- OpenCamera se desinstaló después de la prueba.

**Conclusión del aislamiento:** el crash no es del kernel (falla igual con kernel
stock), no lo arreglan las libs de sistema (el cliente de postprocesado ya carga),
y no se pudo reproducir/descartar con una app estándar porque el ultra gran angular
solo está expuesto como cámara física. El fallo está en la ruta de snapshot con
postprocesado de Moto Camera + HAL (OPE/LTM) para esa cámara física.

## Test Camera2 propio: la cámara 2 SÍ funciona — el problema es Moto Camera

Se compiló una app de diagnóstico mínima (`cam2phys/`, APK en `cam2phys/cam2phys.apk`)
que enumera cámaras, usa `getPhysicalCameraIds()` y, si no aparecen, intenta abrir
directamente el ID 2.

Resultado en el teléfono:

- `getCameraIdList()` devuelve **solo [0, 1]**; ninguna de las dos declara
  `physicalIds`. El ultra gran angular está **oculto** para la API pública.
- Aun así, `openCamera("2")` **funciona** (CameraService no bloquea la apertura
  directa del ID 2 a una app normal).
- Captura con el ID 2: **JPEG 1920×1080, focal 1.66 mm (16 mm equivalente)**,
  es decir, el ultra gran angular real.
- **Sin crash y sin error de LTM DC**; el proceso siguió vivo y la imagen se guardó.

Esto cambia la conclusión: **el HAL, el sensor ultra gran angular y el kernel están
bien**. La captura estándar de la cámara 2 no usa el camino OPE/postprocesado que
revienta; el SIGSEGV es específico de la ruta de snapshot con postprocesado de
**Moto Camera** (su `libmotopostprocclient`/OPE), no del hardware.

Consecuencias:

- No hace falta tocar el kernel ni “arreglar” el HAL para 0.5x; el sensor responde.
- El fix real es en Moto Camera: evitar/ajustar su ruta de postprocesado para
  retrato/0.5x/macro/diorama, o usar otra app para esos modos.
- Las libs de sistema que faltaban siguen siendo un bug real (el cliente no cargaba),
  pero no son la causa del crash.
- El APK de diagnóstico se desinstaló; quedó el fuente y el APK en `cam2phys/`.

**Corrección a la conclusión anterior:** el fallo no está en el HAL/tuning por sí
solo; la captura directa de la cámara 2 demuestra que el hardware y el HAL pueden
entregar imágenes. El crash está en la ruta de Moto Camera + su postprocesado.

## Workaround encontrado: desactivar MCF

Se encontró un interruptor de configuración de Moto Camera que evita el crash:

```
com.motorola.camera.mcf_debug_allow = false
```

Con MCF desactivado (Moto deja de usar su framework de postprocesado y captura por
el camino estándar):

| Modo | Resultado con MCF off |
|---|---|
| 0.5x | ✅ 3264×2448, focal 1.66 mm (16 mm) |
| Macro | ✅ 3264×2448, focal 1.66 mm (16 mm) |
| Modo diorama | ✅ archivo de 6.2 MB, sin crash |
| Foto/Pro/Vídeo/frontal | ✅ (captura estándar) |
| **Portrait** | ❌ `IllegalStateException: Must be initialized prior to querying capabilities` |
| **Night Vision** | ❌ la app sale al entrar al modo |

Se probaron también, sin éxito, los flags `mcf_sn_enable`, `mcf_sp_enable`,
`mcf_debug_reproc_allow`, `mcf_composition_capture` y `mcf_bst_dslr_mode` en false:
el crash de `McfBGSnapshotPr` seguía. Solo desactivando MCF completo se evita.

El cambio se revirtió para dejar la cámara como estaba. Para aplicarlo:
`cam-test/mcf-workaround.sh off` (y `on` para revertir). Es un **workaround**, no un
parche: para conservar Portrait/Night Vision hay que modificar el código de la app
(por ejemplo, forzar `SettingsHelper.isPostProcSupported()` a false sin desactivar
MCF) o cambiar el metadata del HAL que declara soporte de postprocesado offline.

## Intento de parche HAL/vendor

- Se compararon blobs y configs de `/vendor` contra el dump stock: **todo idéntico**
  (camera.qcom.so, chi_override.so, tuned bins, usecaseKvManager.xml, mot_engine_config.bin,
  vídeos/firmware). No falta ningún blob de cámara.
- El tag `com.lenovo.moto.staticinfo.offline_postproc` lo escribe el HAL
  (`camera.qcom.so` / `com.qti.chi.override.so`). Se parcheó `camera.qcom.so` en
  `0xa01ce4` (`ldr w20,[x19,#0xac]` → `mov w20,wzr`) para forzar el tag a 0 y se
  probó con un bind-mount en `/vendor/lib64/hw/camera.qcom.so`.
- Resultado: Moto Camera dejó de crashear en `McfBGSnapshotPr`, pero crasheó con
  `IllegalArgumentException: Each request must have at least one Surface target`.
  Es decir, la app **asume** que hay superficie de postprocesado; si el HAL dice que
  no lo soporta, construye una petición sin targets y revienta igual.
- Se revirtió el parche (HAL original, sin bind-mount, MCF normal); la cámara abre.

**Conclusión:** desactivar el postprocesado desde el HAL no es viable con esta app;
habría que hacer que el OPE/LTM **funcione** (buffers de CamX/OPE) o parchear la app
para manejar el caso sin postprocesado. El workaround MCF off sigue siendo la única
mejora práctica sin tocar la firma de Moto Camera.






## Estado final aplicado (2026-11-23 22:15)

- **Workaround MCF off aplicado** en el teléfono:
  `com.motorola.camera.mcf_debug_allow=false`.
- Verificado con capturas reales:
  - 0.5x: **3264×2448, focal 1.66 mm (16 mm)**, sin crash.
  - Macro: **3264×2448, 16 mm**, sin crash.
  - Modo diorama: guarda archivo, sin crash.
- La captura se está guardando en la **SD** (`/storage/EF33-F30F/DCIM/Camera/`)
  porque al reinstalar la app se reseteó la preferencia de almacenamiento.
- **No usar**: Cámara lenta (crash Java), Portrait (IllegalStateException),
  Night Vision (la app sale). El carrusel se reseteó al reinstalar y volvió a
  mostrar Cámara lenta/Retrato; no se pudieron volver a ocultar de forma fiable
  con el editor de modos.
- El parche HAL/vendor quedó **revertido** (`camera.qcom.so` original, sin bind-mount).
- Para revertir todo: `cam-test/mcf-workaround.sh on`.

Pendiente si se quiere conservar Portrait/Night Vision: parche de código real
(smali/Frida 17) o una cámara source-built.
