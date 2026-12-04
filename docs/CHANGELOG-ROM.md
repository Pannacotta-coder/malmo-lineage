# CHANGELOG técnico — LineageOS 24.0 UNOFFICIAL para `malmo` (Moto G85 5G)

- **Dispositivo:** Motorola `malmo` (Moto G85 5G, XT2427-1), Qualcomm SM6375 «blair», A/B.
- **ROM:** LineageOS 24.0 no oficial, base Android 17 (`ro.build.version.sdk=37`), parche de
  seguridad `2026-11-01`, vendor `2026-09-01`, kernel `6.1.145-Mantecado`.
- **Ventana documentada:** 2026-10-20 (import del device tree) → 2026-11-25.
- **Método:** el device tree **no es repo git**: la cronología sale de `mtime` y de los `LEEME.md`/
  reportes del proyecto. En `frameworks/base` y `frameworks/av` sí hay `git diff` (cambios sin
  commitear = nuestros). Todo lo inferido sin evidencia directa va marcado **(sin confirmar)**.

## Builds producidas

| Build | Evidencia | Notas |
|---|---|---|
| `lineage-24.0-20261121-1733-UNOFFICIAL-malmo.zip` | `builds/` del proyecto, 2026-11-21 18:28 (1 299 751 104 B) | primera build con `fodbridge` y el fix de suspensión (probada en el equipo: 6 suspensiones forzadas, 5 completas, sin panic) |
| `lineage-24.0-20261122-UNOFFICIAL-malmo.zip` | `~/Imágenes/`, 2026-11-21 21:04 (1 302 359 278 B) | segunda build del día 21 (nombre con fecha 22) |
| build **2026-11-23 18:12:41** | `lineage-logs/props_lineage.txt`: `ro.build.date.utc=1795479161`, id `CP2A.260605.016` | build instalada en el equipo de pruebas; ya incluye `libenginepostproc.moto.so`, `libportrait_repair_ppl3_ocl.so`, `libsdk_sr.so` |

## Resumen de hitos

| Fecha | Hito |
|---|---|
| 2026-10-20 | base del device tree (`BoardConfig.mk`, `device.mk`, `init/`, `overlay/`, `proprietary-files*.txt`) |
| 2026-11-19 | VINTF, política de audio y arreglo de volumen; primer análisis de recovery/USB |
| 2026-11-20 | cámara auxiliar, huella (fodbridge), nfc, allocator AIDL, suspensión, Aperture |
| 2026-11-21 | sepolicy Enforcing, `fodbridge` nativo, doze/gestos, recovery con módulos, Dolby, primera build |
| 2026-11-22 | kernel OSS desde source de Motorola, VoLTE/VoWiFi, variante CN, gralloc de stock |
| 2026-11-23 | cierre de cámara (crash OPE/LTM → workaround MCF), TWRP con vibración, builds de verificación |

---

## 1. Build / bring-up

- **Device tree completo sobre base común** — `BoardConfig.mk` define A/B, cabecera boot v4,
  kernel prebuilt + DTBO prebuilt, `super` de 9 126 805 504 B, recovery de 128 MiB, densidad 400,
  `target-level` 8, `BOARD_RAMDISK_USE_LZ4 := true`; `device.mk` (18 481 B, 2026-11-22 16:51)
  empaqueta overlays, módulos, servicios y paquetes propios. Base importada el 2026-10-20.
- **Extracción de blobs desde el volcado stock** — `extract-files.py` + `proprietary-files.txt`
  (59 804 B). `-n` conserva el resto de blobs y `-s` filtra por sección con `fnmatch`
  (`"Camera Motorola - App*"`, `"Motorola Display"`). Añade Moto Camera, `motosignature`,
  `moto-core_services`, `moto-settings` y los blobs del panel; los jars se reubican de
  `system/framework` a `system_ext/framework` con un `blob_fixup`.
- **Fingerprint de build** — `lineage_malmo.mk` fija `PRODUCT_BUILD_PROP_OVERRIDES` con
  `malmo_g-user 16 W1UOS36M-W1-ST31 c4123`; el props real de la build lo confirma. Existe
  `device/motorola/malmo-kernel/0001-lineage_malmo-use-stock-fingerprint.patch` (2026-11-18)
  para pasar a `malmo_gn … W1UO36H.35-39`, **no aplicado** en el árbol actual.
- **Kernel OSS desde el source de Motorola** — `compilar-malmo.sh` con `KERNEL_OSS=1` compila
  `Image` desde `kernel-msm-MMI-W1UOS36H.35-39-7` (Linux 6.1.145) con
  `gki_defconfig + blair_GKI + moto-blair + moto-blair-malmo` y
  `moto-blair-malmo-oss.config` (`CONFIG_LOCALVERSION="-Mantecado"`, sin
  `MODULE_SIG_PROTECT` para cargar los `.ko` de stock, sin `TRIM_UNUSED_KSYMS`). Los módulos
  siguen siendo los prebuilt de stock (misma KMI). El `Image` final (34 843 136 B,
  `d04d548f…`) sustituyó al prebuilt original (35 564 032 B, `baef9190…`).
  *Nota:* los logs `build2…build11` (2026-11-22 15:24–17:26) muestran varias vueltas para
  acertar la cadena de versión (`6.1.145-mantecado de vainilla`, `6.1.145-Mantecado`,
  `6.1.145-android14-11-geaa643a2c0ee-ab14763719`). El «sha256 idéntico a stock» del último log
  compara contra el `Image` que ya estaba instalado (build anterior), **no** contra
  `kernel.stock`; la reproducción exacta del kernel de fábrica no está demostrada **(sin
  confirmar)**.
- **Build sin OOM de Soong** — `systemd-run --user --scope` con `MemoryHigh=8G` y
  `MemorySwapMax=infinity` alrededor de `m -j12 bacon`: el análisis de Soong (12+ GB) va a swap
  en vez de que el OOM killer mate `soong_build`.
- **Firma** — si existe `vendor/lineage-priv/keys/keys.mk` se firma con `release-keys`;
  si no, `test-keys` y aviso explícito.
- **VoLTE/VoWiFi inyectados en cada build** — el script crea/asegura
  `overlay/TelephonyOverlayMalmo` (`config_ims_mmtel_package=org.codeaurora.ims`) y su entrada en
  `device.mk` si faltan, y copia `carrierconfig/vendor.xml` a
  `packages/apps/CarrierConfig/res/xml/vendor.xml`. Así sobreviven a `repo sync` y a un árbol
  limpio.
- **Comprobaciones post-build automáticas** — presencia de `TelephonyOverlayMalmo.apk`; que el
  `CarrierConfig` compilado lleve `carrier_wfc_ims_available_bool` (85 operadores);
  `ramdisk-recovery.img` debe ser **lz4 legacy** (magic `02214c18`) y ≤ 19 650 000 B o avisa de
  que no arrancará.
- **VINTF arreglado para FCM 8** — `checkvintf` rompía `m bacon` porque el manifest de
  `hardware/qcom-caf/sm6375-6.1/display` servía `android.hardware.graphics.allocator@4.0` y
  `vendor.qti.hardware.display.allocator@4.0`, deprecados en target-level 8. El parche
  `pantalla/0001-malmo-pantalla-allocator-solo-aidl-fcm8.patch` (2026-11-20 19:32) quita las dos
  entradas HIDL y deja el AIDL; validado con `checkvintf --check-compat` en los 5 SKUs (`b`, `d`,
  `de`, `dn`, `n`): original rc=65, corregido rc=0. Falta validar en el teléfono con la nueva
  build.
- **Sin app de cámara en la ROM** — `PRODUCT_NO_CAMERA := true` en `lineage_malmo.mk` **antes**
  de heredar `common_full_phone.mk` (es la única forma de que `common_mobile_full.mk` no meta
  Aperture). 2026-11-21 12:18.
- **Árbol limpio para compilar** — `git -C frameworks/native status` solo tiene 3 `.txt` sin
  seguimiento: el `libbinder` A17 parcheado de las pruebas de TWRP ya está revertido, así que el
  aviso del handoff («no compilar la ROM con `frameworks/native` modificado») está resuelto.
  `packages/apps/Settings` no tiene cambios.

## 2. Cámara

- **Ultra gran angular y macro expuestos** — `ro.vendor.qti.va_aosp.support=1` en
  `properties/system.prop` (2026-11-20 02:30). Sin ella `com.qti.chi.override.so` registra
  «Pure AOSP Version build, switching current xml … to default» y solo arma
  `WidePhysicalCam` + `FrontPhysicalCam` (`ExposedNumOfCamera:2`); con ella aparecen
  `UltrawidePhysicalCam` y el macro del mismo S5K4H7 → Android ve 3 cámaras (0 trasera,
  1 frontal, 2 ultra/macro).
- **Lista de paquetes con acceso a cámaras auxiliares** —
  `vendor.camera.aux.packagelist=com.motorola.camera3,com.android.MGC_9_8_102` en
  `properties/odm.prop` (verificado en `props_lineage.txt`). Se movió de `vendor.prop` a `odm.prop`
  porque el paquete de MotCamera ya define la propiedad en vendor/system_ext y dos valores en la
  misma partición rompen `post_process_props.py`; init carga odm después de vendor, así que ese es
  el valor efectivo. `aux.packagelist2` cubre `com.motorola.ccc`, `com.android.settings`,
  `com.motorola.motocit`.
- **Aperture con auxiliares** — `overlay/ApertureOverlayMalmo` con
  `config_enableAuxCameras=true` (2026-11-20 02:30) expuso el 0.5x a Aperture. Quedó **fuera** de
  la ROM cuando se decidió no llevar app de cámara: `device.mk` ya no lo referencia, aunque el
  directorio sigue en el árbol (no se compila).
- **Moto Camera 4 del paquete de la comunidad** — `TARGET_MOTCAMERA4 := malmo` +
  `inherit-product vendor/motorola/MotCamera4-sm6375/motcamera4.mk` (2026-11-21 12:26), con los 7
  repos de Deivid21 (rama `android-17`). Antes se intentó trasplantar la Moto Camera de stock, pero
  se cerraba en los modos porque el `dlopen` de `libmotopostprocclient.so` fallaba dentro de la app;
  esa sección se borró de `proprietary-files.txt`.
- **Autopsia del crash de postprocesado (2026-11-23)** — en 0.5x, macro, diorama y retrato trasero
  la app muere con **SIGSEGV (null deref, addr 0x28) en el hilo `McfBGSnapshotPr` de
  `libmcf-jni.so`** al disparar, dejando `.pending-*.jpg`. Antes, CamX reporta que el nodo **OPE**
  no obtiene el buffer LTM DC:
  `ZSLPreviewRaw_LT1080p_OPE0 failed to get LTM DC CmdBuf:0x0` (retrato) y
  `ZSLPreviewRaw_LT1080p_UWDC_OPE0` (0.5x/macro).
- **Aislamiento del fallo** — con el **kernel stock** el crash persiste (`fastboot boot`, sin
  flashear); las 4 libs de cámara que faltaban
  (`android.hardware.camera.common/device/provider-V1-ndk.so`, `provider@2.4.so`) son un bug real
  (sin ellas no carga el cliente de postprocesado) pero **no** la causa; y una app de diagnóstico
  propia (`cam2phys/`) abrió el **ID 2 directo** y capturó **JPEG 1920×1080, focal 1,66 mm
  (16 mm)** sin crash ni error de LTM → el HAL y el sensor están bien; el problema es la ruta de
  Moto Camera + su postprocesado.
- **Parche al HAL descartado** — forzar `com.lenovo.moto.staticinfo.offline_postproc=0` en
  `camera.qcom.so` (`0xa01ce4`: `ldr w20,[x19,#0xac]` → `mov w20,wzr`) evita el SIGSEGV pero la app
  revienta con `IllegalArgumentException: Each request must have at least one Surface target`.
  Revertido a HAL original.
- **Workaround aplicado en el equipo (2026-11-23 22:15)** —
  `com.motorola.camera.mcf_debug_allow=false` en las prefs de Moto Camera: 0.5x y macro capturan
  **3264×2448, 16 mm**, diorama guarda sin crash. Contrapartida: **se pierden Portrait y Night
  Vision** (`IllegalStateException: Must be initialized prior to querying capabilities`).
  Flags intermedios (`mcf_sn_enable`, `mcf_sp_enable`, `mcf_debug_reproc_allow`,
  `mcf_composition_capture`, `mcf_bst_dslr_mode`) no evitan el crash.
- **Empaquetado del workaround para la build (2026-11-23 23:59)** —
  `camera-build-patch/` añade 4 libs Moto a `system_ext/lib64`
  (`libjni_helper.motocameradesktop.so`, `libmotocare.so`,
  `libparamupdater_jni.motoparamupdater.so`, `motorola.hardware.tcmd@1.0.so`) y un servicio init
  `malmo_camera_mcf` que, tras `sys.boot_completed=1`, espera a que Moto Camera cree sus prefs y
  escribe la clave `mcf_debug_allow=false` (sed + `restorecon`, corre como root en dominio init,
  SELinux permisivo). **No está aplicado al device tree** (no existen
  `camera-workaround.mk`/`prebuilts/camera_system_ext` en `device/motorola/malmo`): queda pendiente
  de aplicar y compilar.
- **Estado funcional de Moto Camera 4** (reporte de 24 comprobaciones: 14 OK, 2 parciales,
  8 fallas): funcionan foto trasera/frontal, 2x, retrato frontal, Pro, Night Vision, Ultra-Res
  50 MP, captura doble, escáner, color directo, vídeo trasero 1080p y vídeo 0.5x, flash y
  temporizador. Fallan: cámara lenta (`ArithmeticException: divide by zero` en
  `VideoHelper.getRecorderDataForMode`, solo hay perfil slow-mo para `BACK_MAIN`), vídeo frontal y
  timelapse (NPE `mVideoFrameSize`), lanzamiento por gesto/CLI
  (`NoClassDefFoundError: ISnippetCliObserver$Stub`) y el grupo F1 de postprocesado.
- **Detalle de audio en vídeo** — los MP4 de Moto Camera se graban con **AMR-NB** (8 kHz, mono,
  ~12,8 kbps) aunque `/vendor/etc/media_profiles_blair.xml` trae perfiles AAC; el vídeo es correcto,
  el audio suena telefónico.

## 3. Huella / UDFPS

- **Causa raíz del sensor que «no detecta el dedo»** — el HAL JIIOV declara
  `halHandlesDisplayTouches=true`, así que `FingerprintProvider` descarta `onPointerDown`; el dedo
  debe llegarle por **netlink** desde `anc_fps_mmi` escribiendo `touch_down`/`touch_up` en
  `/sys/devices/platform/soc/soc:jiiov_fp/netlink_event`. En stock lo hace Motorola; en LineageOS
  no lo hacía nadie. Además faltaban dos blobs del panel (`displaypanel.default.so`,
  `com.motorola.hardware.display.panel@1.0.so`) y sin HBM todas las capturas salían `PARTIAL`.
- **`fodbridge` nativo (2026-11-21 17:27)** — daemon C++ (`device/motorola/malmo/fodbridge/`) con
  cliente binder mínimo de `com.motorola.hardware.display.panel.IDisplayPanel/default`
  (transacciones `setMode=5`, `setDcMode=4`): al apoyar el dedo enciende **HBM local**
  (`setMode(4)` → `HBM=2`, solo la zona del sensor, sin oscurecer el resto), escribe `touch_down`,
  y apaga el HBM a los **400 ms** o al levantar; `touch_up` con **debounce 150 ms** porque el panel
  corta el contacto cada 0,1–1,3 s aunque el dedo siga quieto. Ignora el dedo si
  `sys.udfps.active != 1` (lectura no en curso).
- **Señal desde SystemUI** — `UdfpsControllerOverlay` publica `sys.udfps.active` al añadir/quitar la
  vista y `sys.udfps.touch` **solo** desde `UdfpsController.onFingerDown` (es decir, cuando el
  overlay acepta el dedo: no con cortina, QS, PIN ni sin huellas). Nueva clase
  `UdfpsTouchState.kt` (`StateFlow` de dedo en sensor) para el icono de bloqueo.
- **Icono de huella solo al tocar** — `config_udfpsIconOnTouchOnly=true` en
  `SystemUIOverlayMalmo`; `DeviceEntryIconViewModel` expone `udfpsIconTouchAlpha` y
  `DeviceEntryIconViewBinder` combina ese alpha con el del icono y su fondo. Efecto: en el bloqueo
  el icono no está siempre visible, aparece al apoyar el dedo.
- **Capa oscura opcional (hoy desactivada)** — se añadieron `config_udfpsDimOnTouch`,
  `config_udfpsDimOnTouchDurationMs` y en `UdfpsHelper` un modelo lineal
  `alpha = 1 − coef·(brillo/max)^exp` con ajuste en vivo por
  `persist.sys.udfps.dim_coef / dim_exp / dim_scale / dim_delay_ms / dim_duration_ms`; mantiene la
  capa durante el pulso de HBM para que no destelle al desbloquear. Con el HBM local del panel es
  innecesaria: el overlay pone `config_udfpsFrameworkDimming=false` y ninguno de esos cambios actúa.
- **HBM local solo a 120 Hz** — el panel declara 60/90 Hz en `lhbm-not-allowed-fps-list`; el voto
  UDFPS de `DisplayModeDirector` (`PRIORITY_UDFPS`) sube la pantalla a la tasa máxima durante la
  lectura.
- **`pixel_pitch` del panel** — `overlay/SystemUIOverlayMalmo/res/values/dimens.xml` fija
  `pixel_pitch=63.9` (6,67" 1080×2400 ≈ 397,6 ppp); con el valor por defecto el icono UDFPS del
  bloqueo salía con tamaño negativo y relleno de ~3091 px (se veía un trozo gigante recortado).
  También fija el centro del sensor (`540px, 2154px`) y del botón de encendido (`y=936px`).
- **Unidades Goodix** — `fodbridge` arranca solo con `vendor.hw.fps.ident=jiiov`
  (`fodbridge.rc`); las unidades con `goodix_fod_mmi` usan su HAL, que gestiona HBM y toque por
  `/sys/class/touchscreen/primary/fp_event`; si `fodbridge` corriera ahí encendería el HBM dos veces.
  El `chown` de `netlink_event` se hace en `on property:vendor.hw.fps.ident=jiiov` porque
  `anc_fps_mmi` está en `modules.blocklist.malmo` y se carga tarde (si se hacía en `on boot`, el
  nodo nacía `root:root 0200` y `fodbridge` daba `Permission denied`).
- **Resultados medidos** — registro completo y desbloqueo con HBM local; 6/7 aciertos con 120 Hz
  fijos y 8/11 sin forzarlos; **270–300 ms** del toque al desbloqueo. Pendiente: probar en
  Enforcing y re-medir con el SystemUI parcheado.
- ⚠ **`SystemUIOverlayMalmo/res/values/config.xml` tiene `mtime` 2026-11-25 20:55**, posterior a la
  última build instalada (2026-11-23 18:12) y a la última build del proyecto: los valores de
  `config_udfps*`/`config_dozeGesture*` que fija ese archivo podrían no estar en la ROM instalada
  **(sin confirmar)**.

## 4. Doze y gestos

- **`DozeSensors.GestureSensor` (nuevo, 2026-11-21 17:31)** — el táctil `touchscreen_mmi` publica
  todos los gestos en un único sensor special-trigger de Motorola
  (`com.motorola.sensor.double_tap`) y los distingue por `values[0]`: **4 = doble toque**,
  **2 = dedo en la zona del sensor de huella**, 3 = dedo fuera. Un `TriggerSensor` no sirve (solo
  sensores one-shot y sin filtrar por valor), así que se escucha aparte y se traduce a
  `REASON_SENSOR_DOUBLE_TAP` (respeta el ajuste de doble toque) o
  `REASON_SENSOR_UDFPS_LONG_PRESS` (ruta AOSP de huella con pantalla apagada, inyectando
  `x,y,diámetro` del área UDFPS).
- **Sin doble registro del sensor** — los tipos AOSP `config_dozeDoubleTapSensorType` y
  `config_dozeUdfpsLongPressSensorType` apuntan al **mismo** sensor de Moto
  (`FrameworkResOverlayMalmo`) solo para que aparezcan los ajustes; `DozeSensors` anula esas
  entradas de los `TriggerSensor` cuando coincide con el sensor de gestos.
- **Táctil en modo gesto al arrancar** — `init.mmi.overlay.rc` escribe `17` (zero tap) y `49`
  (doble toque) en `/sys/class/touchscreen/primary/gesture` al completar el boot, y ajusta
  dueño/modo de `dt-gesture`, `gesture`, `edge`, `sensitivity`, `pocket_mode`, etc.
- **Pantalla apagada con huella** — `config_screen_off_udfps_enabled=true` y
  `config_screen_off_udfps_default_on=true`: al apoyar el dedo el panel pasa a doze sin interfaz,
  se ilumina solo el círculo (HBM local) y se desbloquea. AOD apagado por defecto
  (`config_dozeAlwaysOnEnabled=false`), `config_dozeAfterScreenOff=true`.
- **MotoActions en la ROM** — linterna «chop chop», silenciar al voltear/levantar/pasar la mano y
  pantalla ambiente, desde `hardware/motorola/packages/MotoActions`.
- **Giro de muñeca para abrir cámara** — `config_cameraLaunchGestureSensorType=65540` +
  `com.motorola.sensor.camera_activate` (2026-11-21 19:03), gestionado por
  `GestureLauncherService`; se desactiva con `Settings.Secure.CAMERA_GESTURE_DISABLED`.
- **Multi Backtap (2026-11-21 22:30)** — parche en `hardware/motorola` para el sensor
  `com.motorola.sensor.tap` (tipo 65581, `values[0]` = 2 o 3 toques) con acciones linterna,
  captura, cámara, reproducir/pausar y notificaciones; se ignora con el sensor de proximidad tapado
  y la categoría se oculta si el equipo no tiene el sensor. Medido en vivo el 2026-11-21.
- **Apagar la linterna con doble toque (2026-11-22)** — el sensor Multi Backtap deja de emitir con
  la linterna encendida (la cámara está en uso), así que MotoActions escucha el acelerómetro
  (~500 Hz, `AccelDoubleTapDetector`): dos impactos sobre +Z (≥4 m/s², ≥75 % del impacto) a
  120–550 ms, con el teléfono en reposo los 400 ms previos y sin impactos >30 m/s² alrededor.
  Calibración: 7/8 dobles toques, 0 falsos positivos al caminar/girar/dejar caer.
- **Acelerómetro para todas las acciones (2026-11-22)** — con pantalla encendida el detector del
  acelerómetro también dispara la acción del doble toque (el sensor de Moto pierde toques), con
  1,2 s de anti-repetición entre fuentes. El triple solo llega por el sensor de Moto (el rebote del
  dedo parece un tercer toque al acelerómetro).
- **Kernel: TDDI y gestos de despertar** — `malmo-oss/patches/.patch` es el commit de sedona
  `soc: qcom: retain TDDI power state for wake gestures` (`6100cad7475e…`, en
  `sedona.commits.tsv`). **Sin confirmar** si está aplicado: el `build_malmo_oss.sh` no aplica
  parches y el `Image` final no los refleja.

## 5. Audio

- **Curvas de volumen (bug «solo 0 o 100»)** — el XML de política incluía
  `/vendor/etc/bluetooth_qti_audio_policy_configuration.xml`, que no existe en la ROM (tampoco el
  HAL `audio.bluetooth_qti`); `EngineConfig::parseLegacyVolumeFile()` llama a `xmlXIncludeProcess()`
  y **si falla un solo include descarta el XML completo**, dejando todas las curvas en las de
  respaldo `{ (0,0),(100,15) }`. Fix: quitar ese `xi:include` de
  `audio/audio_policy_configuration.xml` (2026-11-19 23:43). Probado en vivo: 55 curvas `(100,15)`
  antes → 0 después, y la curva música/altavoz queda `(1,−6200)…(100,0)`. Se intentó primero añadir
  el XML de Bluetooth y apareció `could not load HW module bluetooth_qti`.
- **Dolby Atmos (2026-11-21 22:37)** — `hardware/dolby` (rama `moto-A17`) + `packages/apps/DolbyUI`
  (rama `aa`); efectos `dap`/`dvl`/`gamedap` con los **mismos UUID que stock** en
  `audio/audio_effects.xml`, afinaciones DAX de malmo stock en `audio/dolby/`
  (`dax-default.xml` + `dax-moto_1..6.xml`), `libdapparamstorage` de stock quitado de
  `proprietary-files.txt` (queda la del repo, a juego con sus libs DAX 3.7) y
  `RemovePackagesDolby` sustituye AudioFX/MusicFX (el ecualizador pasa a ser el de Dolby).
- **Parche de apps OEM duplicadas** — `dolby/0001-hardware-dolby-quitar-apps-OEM-duplicadas.patch`
  quita del `Android.bp` MotoDolbyDax3, daxService, MotoSignatureApp, MotorolaSettingsProvider y
  `com.motorola.*`/`moto-*`: no se usan (no se activa `TARGET_INCLUDES_OEM_App`) y duplicaban
  namespace con los repos de Deivid21 de Moto Camera.
- **Store C2 de Dolby retrasado al final del boot (2026-11-22 16:31)** — el store C2 crashea con
  SIGSEGV (null deref en el registro HIDL) si arranca en `class hal` junto a los demás C2 stores;
  reiniciarlo con el sistema ya arrancado no crashea. `zz-dolby-c2-delay.rc` lo arranca en
  `late_start` y lo lanza en `sys.boot_completed=1`.
- **Perfiles y props QTI de stock** — `audio_policy_configuration.xml` (32 KB), props de offload,
  fluence/voicecall, Crystal Talk, `vendor.audio.c2.preferred=true`, period sizes, fast track y
  `aaudio.hw_burst_min_usec=2000`; `audio_effects.xml` incluye además los efectos de voz Moto
  (`voice_helper`, `ring_helper`, `notification_helper`).
- **Audio espacial** — `dolby.mk` activa las props, pero no hay salida `spatializer` en la política
  de audio: no aparece en Ajustes (no rompe nada) **(sin confirmar)**.

## 6. Pantalla / HBM

- **Brillo adaptativo por nits (2026-11-21 19:03)** — `FrameworkResOverlayMalmo` añade
  `config_autoBrightnessDisplayValuesNits` (14 niveles), `config_screenBrightnessBacklight`,
  `config_screenBrightnessNits`, mínimo/máximo/por defecto y `config_screenBrightnessDimFloat`,
  copiados del overlay stock (`framework-res__malmo_g__auto_generated_rro_product`, W1UOS36H).
  Antes solo estaba `config_autoBrightnessLcdBacklightValues` con 8 valores para 13 niveles de lux
  (hacen falta 14): el framework descartaba la curva y **el brillo adaptativo no hacía nada**.
- **Perfil de energía de stock (2026-11-21 19:01)** — `power_profile.xml` con clusters 6+2,
  velocidades y potencias del SM6375, `camera.avg`, radio, wifi, GPS y `battery.capacity=5000`; lo
  usa BatteryStats para estimar consumo por app (antes no había ninguno).
- **Atenuación DC del panel** — `fodbridge -c` llama a `setDcMode` del `IDisplayPanel`; en stock la
  activa el ajuste de Moto y el panel la **pierde en cada encendido**, así que el servicio se
  relanza con `debug.tracing.screen_state=2` y comprueba `panelDC`; se desactiva con
  `setprop persist.vendor.panel.dc 0`.
- **Vídeo verde al grabar** — la pila gralloc compilada de Sedona61
  (`hardware/qcom-caf/sm6375-6.1/display`, commit `c5e555f`) no es compatible con CamX ni con los
  códecs de stock: al grabar, el vídeo sale verde y `mediaserver` cae al generar miniaturas. Se
  probaron combinaciones en vivo: solo `libqdMetaData` de stock → sigue verde; añadir
  `libgrallocutils` → SurfaceFlinger en bucle; las **5 libs** (`libgrallocutils`, `libgralloccore`,
  `libgralloc.qti`, `android.hardware.graphics.mapper@4.0-impl-qti-display`, `libqdMetaData`) →
  vídeo bien. El parche `pantalla/0002-malmo-pantalla-gralloc-de-stock.patch` (2026-11-21 13:42)
  las pasa a `cc_prebuilt_library_shared` con el binario de stock, mismos nombres, y el resto del
  HAL sigue compilándose. **Falta compilar y probar en el teléfono**.
- **Allocator solo AIDL** — ver §1; además evita el deprecado HIDL 4.0 en FCM 8.
- **SurfaceFlinger / HWC** — pico 120 Hz y `config_show_smooth_display=true`, color management con
  `persist.sys.sf.native_mode=1` y `force_p3_to_srgb_oem`, `HDR10 GPU target`,
  `force_brightness_capability`, 4 buffers adquiridos y blur desactivado
  (`ro.surface_flinger.supports_background_blur=0`).
- **HBM** — local (solo la zona del sensor) vía `setMode(4)`; `setMode(3)` (HBM global) se probó con
  una capa oscura de SystemUI y «queda peor»; el panel solo acepta HBM local a 120 Hz.

## 7. Conectividad

- **NFC (2026-11-20)** — el chip es **SN220** (FW 01.01.35; el HAL loguea
  `processChipType Product : SN220`) y el HAL NXP de AOSP no encuentra configuración: busca
  `persist.vendor.nfc.config_file_name`, luego `libnfc-nxp-<ro.boot.product.hardware.sku>.conf`
  (`libnfc-nxp-dn.conf`) y luego `libnfc-nxp.conf`, y ninguna existe → `Firmware version=<Unknown>`.
  Fix: `persist.vendor.nfc.config_file_name=libnfc-nxp_SN220T.conf` en `vendor.prop`. Probado en
  vivo: `RF_DISCOVER` aceptado, tarjeta bancaria leída 4 veces (`RF_INTF_ACTIVATED`, ISO-DEP) y
  `Tag detected, notifying applications`. Si alguna unidad trajera SN220E habría que usar
  `_SN220E.conf`.
- **VoLTE (2026-11-22)** — `TelephonyOverlayMalmo` con
  `config_ims_mmtel_package=org.codeaurora.ims`: sin ese valor AOSP no enlaza ningún IMS y las
  llamadas caen a CS fallback 3G. Verificado con llamada real al buzón (`*86`):
  `DIALING → ALERTING → ACTIVE` sobre `ImsCall` con `networkType 13` (LTE) en ~1 s, **62 s activo en
  LTE sin CS fallback** (el 22-nov caía a 3G a los ~40 s).
- **VoWiFi** — el CarrierConfig de stock (85 operadores, con VoLTE/VoWiFi e iconos) se copia a
  `packages/apps/CarrierConfig/res/xml/vendor.xml` en cada build (2026-11-22 18:33) y el script
  post-build comprueba con `aapt2` que `carrier_wfc_ims_available_bool` esté presente. En el
  operador 334140 la config no incluye esa clave: **VoWiFi no disponible no es fallo de la ROM**.
- **Variante CN** — `cn-build/build-cn.sh` instala el CarrierConfig `mcc=460` (VoLTE on, WFC off) y
  compila `lineage-24.0-*-UNOFFICIAL-malmo-cn.zip`; `malmo-cn-diff/` compara ROM china vs global
  (boot, dtbo, init_boot, vendor_boot, fragmentos DTBO, props, GPT) con scripts propios
  (`cmp_dts.py`, `parse_dtbo.py`, `fragdiff.py`, `propdiff.py`, `gptdump.py`, 2026-11-22
  18:14–18:25).
- **Wi-Fi** — overlay con 5/6 GHz, softap hasta 32 clientes, WPA3-SAE/H2E, OWE, ACS, 802.11ax
  beamformer/beamformee, MAC randomization (STA y P2P), buffers TCP de 16 MB y `config_wifi_tcp_buffers`.
- **Telefonía/datos** — IWLAN de Qualcomm (`vendor.qti.iwlan`) como servicio de datos, red y
  «qualified networks»; buffers TCP por RAT (NR hasta 16 MB), `dsds`, eSIM no extraíble en slot 1
  (`non_removable_euicc_slots=[1]`), capacidades eUICC de stock, MMS UA de Android.
- **Bluetooth** — perfiles A2DP/AVRCP/BAS/GATT/HFP/MAP/OPP/PAN/PBAP, LE Audio con offload y
  SWB bidireccional, códecs SBC/aptX/aptX TWS/HD/Adaptive/LDAC, `class_of_device 90,2,12` y
  `config_bluetooth_operating_voltage_mv=3300` para estadísticas.
- **Propiedades de radio de stock** — `persist.vendor.radio.*` (SAR sensor, advanced scan,
  temp_dds, procedure_bytes SKIP, sib16), `ro.telephony.default_network=26,26` y
  `ril.subscription.types=NV,RUIM`.

## 8. Batería

- **Kernel panic al suspender** — con el USB desconectado, apagar la pantalla reiniciaba el teléfono
  (`reboot,hardware_reset` + `kernel_panic`) y luego se quedaba en el logo. Causa: carrera en
  `mmi_chrg_manager_probe` (drivers Motorola `MMI-W1UOS36H.35-39-7`): hace `goto cleanup` con
  `ret=0` si la fuente `battery` no existe todavía y queda enlazado **sin**
  `platform_set_drvdata()`; al suspender, `chip->suspended = true` escribe en NULL
  (`mmi_chrg_suspend+0xc/0x18 [mmi_parallel_charger_iio]`, addr `0x101`). El probe ocurre a los
  2,851 s y `smb5` registra la batería después. Stock lo evita con
  `/vendor_dlkm/lib/modules/modules.blocklist.malmo`, que `vendor_modprobe.sh` lee como
  `modules.blocklist.${ro.boot.device}`; la build solo instalaba `modules.blocklist`.
- **Fix (2026-11-20 19:32)** — `device.mk` instala `modules.blocklist.malmo` (17 módulos:
  `goodix_fod_mmi`, `anc_fps_mmi`, `qpnp_adaptive_charge`, `focaltech_v3_4`,
  `mmi-smbcharger-iio`, `mmi_parallel_charger_iio`, `aw_haptic_hv_v1_5`, …) en
  `vendor_dlkm/lib/modules/` y los scripts del árbol los cargan en orden (táctil en `on fs`,
  `mmi-smbcharger-iio` en `late-init`, cargador en `on boot`, huella desde
  `init.oem.fingerprint2.sh`).
- **Android no arrancaba tras un panic** — `init.mmi.rc` de stock para surfaceflinger, zygote y
  sensors cuando `ro.vendor.bootreason` es `kernel_panic`/`watchdog`/`pmic_watchdog`/`hw_warmreset`
  y lanza `apanic_save.sh`, que no está en la ROM → logo infinito. El parche quita esos 4 bloques;
  el volcado sigue en `/sys/fs/pstore` (comentario explícito en `init.mmi.rc`).
- **Prueba** — 6 suspensiones forzadas (`echo mem > /sys/power/state`, USB desconectado), 5
  completadas (la primera la abortó un evento de despertar): sin panic, `boot_id` sin cambios,
  `mmi_chrg_manager` registrado y su `resume` ejecutado 5 veces; huella operativa después.
- **Doze/DeviceIdle con valores de Motorola** — `device_idle_*` (light 60 s/300 s/900 s; deep
  180 s/120 s/60 s/60 s/600 s), `config_smart_battery_available=true`,
  `config_powerDecoupleAutoSuspendModeFromDisplay=true`,
  `config_powerDecoupleInteractiveModeFromDisplay=true`, doze tras apagar, AOD off, brillo de doze
  `17` y `config_minimumScreenOffTimeout=8000`.
- **Nota operativa** — justo después de borrar datos, apagar la pantalla no basta para suspender: el
  trabajo `WidevineProvisioner` de `com.android.rkpdapp` retiene wakelocks mientras aprovisiona
  claves. `wan`/`Widevine` no es un fallo de la ROM.

## 9. TWRP / recuperación

- **Imagen partida para caber en 128 MiB** — el bootloader solo arranca ramdisks lz4-legacy de
  hasta ~19,6 MB (20,4 MB ya no arranca; con gzip/zstd detrás del lz4 de `vendor_boot` tampoco).
  `recovery-erofs/dividir_recovery.py` parte ramdisk pequeño + **erofs en el offset 32 MiB**,
  reempaqueta con `--os_version 17.0.0`, `--os_patch_level` de la ROM y AVB hash footer
  (`--partition_size 134217728`).
- **Causa raíz del `/data` que no descifraba (la buena)** — el blob de `/metadata` (210 B) tiene
  `ROLLBACK_RESISTANCE=true` y está atado al app id de vold; para usarlo el TA de keymaster
  necesita el backend **RPMB**. En TWRP, `qseecomd` (uid 1000) no podía abrir el nodo UFS BSG
  `/dev/0:0:0:49476` porque devtmpfs lo crea `root:root 0600` →
  `rpmb_ufs: Unable to open … (error no: 13)` (EACCES) → `-67 ROLLBACK_RESISTANCE_UNAVAILABLE` para
  claves nuevas y `-8 INCOMPATIBLE_BLOCK_MODE` para el blob viejo. Fix en `on fs` de
  `init.recovery.qcom.rc`: `chown system system` + `chmod 0660` en
  `/dev/0:0:0:49456 /49476 /49488`, antes de `qseecomd`. Verificado en frío: nodo `system:system
  0660`, blob viejo `getKeyCharacteristics: OK`, variantes `rb`/`rb_ebo` completan el ciclo AES-GCM
  y `/data` monta (`/dev/block/dm-13`, f2fs rw, `/data/media/0` legible).
- **CE del usuario 0** — el `vold` A14 de TWRP verifica el patrón con **gatekeeper HIDL 1.0**
  (`android.hardware.gatekeeper@1.0::IGatekeeper/default`) y la ROM A17 solo trae el AIDL
  (`failed to get gatekeeper service`). Se aportan blobs de fogos (holi/SM6375): servicio e impl
  QTI, `libkeymasterdeviceutils`/`libqcbor` A12 en `/vendor/lib64/fogos`, `hwservicemanager` A14 en
  `/system/bin`, fragmento VINTF y dos servicios en `crypto.ready`/`vendor.sys.listeners.registered`.
  Con el patrón en la pantalla «Decrypt»: `Data successfully decrypted`, `/data/user/0` legible.
- **A17 libbinder vs servicemanager A14** — el AIDL `IServiceManager` de A17 metió `getService2`/
  `checkService2` antes de `addService` y desplazó los códigos de transacción; el keymint/gatekeeper
  AIDL QTI no registraba. Solución: libbinder A14 + stub `liba17compat.so`
  (`AIBinder_Class_setTransactionCodeToFunctionNameMap` no-op, `a17compat.c`) por `LD_PRELOAD`.
- **Vibración AW86927** — el motor no es `qpnp-vibrator-ldo` (su nodo está `disabled`) sino un
  Awinic **AW86927** en `i2c-1` (`haptic_hv_tmp@5A`, GPIO 88/89) con `aw_haptic_hv_v1_5.ko` de
  `vendor_dlkm`. En TWRP no vibraba: `Cannot find file /sys/class/timed_output/vibrator/enable`.
  Se añadió el módulo a `TW_LOAD_VENDOR_MODULES`, `haptic_ram.bin` a `/vendor/firmware/`, se quitó
  la variable equivocada `USE_QTI_AIDL_HAPTICS` (la correcta es `TW_SUPPORT_INPUT_AIDL_HAPTICS`) y
  se añadió `twrp-haptics-warmup` (arranca con `twrp.modules.loaded=true`, espera
  `ram_update` y escribe `1`): el driver tarda ~8 s tras el probe en subir el firmware RAM y hasta
  entonces `activate` responde `ram init failed, not allow to play!`. Verificado en el equipo
  (`aw8692x_play_mode: enter ram loop mode`). Imágenes: `twrp-malmo-…-haptics-erofs.img`
  (`rdmod/`, ramdisk 7 843 805 B) y `aera-malmo-…-haptics-erofs.img` (`aera-rdmod/`, 10,3 MB).
- **USB del recovery de la ROM** — `init.recovery.qcom.rc` esperaba `a600000.ssusb` por defecto;
  en blair el glue es **`4e00000.ssusb`**, así que `peripheral` nunca se escribía y no había adb ni
  sideload. Fix: default `4e00000.ssusb` respetando `androidboot.usb.dwc3_msm` si existiera.
- **Recovery sin módulos de `vendor_dlkm`** — con `fw_devlink.strict=1`, sin `sc8541_mmi_iio` la
  bomba `2-006a` no tiene driver y `qpnp-smb5` queda diferido para siempre: sin UDC (minadbd
  `FUNCTIONFS_BIND` en bucle → *Timeout waiting for messages from minadbd*), sin batería y sin
  táctil. Fix integrado: 10 módulos *stripped* en `recovery/modules/`, `cargar_modulos.sh`
  (orden cargador → táctil → `mmi-smbcharger-iio` → batería → `mmi_parallel_charger_iio`),
  `PRODUCT_COPY_FILES` al recovery y firmware del táctil. Verificado con imágenes reempaquetadas
  v6A/v6B: UDC `configured`, batería 100 %, `goodix_ts` y `double-tap` presentes.
- **Diagnóstico** — `twrpdiag.sh` escribe `/metadata/twrpdiag/arranque-N/` de forma atómica
  (`.tmp` + `mv`); `usbdiag.sh`/`usbrebind.sh` para el USB (reengancha el UDC si no queda
  `configured`).
- **MicroSD adoptada** — la tarjeta fue adoptada por el stock (p1 8 MiB + p2 ~29,3 GiB cifrada) y
  el `/data/system/storage.xml` que la mapeaba ya no existe: ni Android ni TWRP pueden montar los
  datos viejos. TWRP la lista como «Micro SDcard» (`/external_sd`, `mmcblk1p2`,
  `TW_INCLUDE_FUSE_EXFAT`); hay que formatearla como portable desde Wipe.
- **AERA 16** — build alternativa (`compilar-aera.sh`, `aera-device/`) que compila y arranca; en
  AERA **adb/MTP fallaron** (UDC `4e00000.dwc3` nunca apareció, probablemente por los módulos de
  charger/`vendor_dlkm`) y el descifrado no se probó.

## 10. Rendimiento

- **SurfaceFlinger afinado con valores de stock** — `debug.sf.scroll_boost_refreshrate=120`,
  `debug.sf.touch_boost_refreshrate=90` (verificados en el props de la build),
  `game_default_frame_rate_override=60`, `high_speed_scroll_factor=25`,
  `max_frame_buffer_acquired_buffers=4`, `set_touch_timer_ms=1000`, `enable_advanced_sf_phase_offset`,
  `use_phase_offsets_as_durations`, `latch_unsignaled=0`, `enable_gl_backpressure`,
  `force_cpuset_system_default`, `enable_hwc_vds=0` y duraciones early/late por fase.
- **Display para rendimiento** — `dpps_dynamic_fps=1`, `optimize_refresh=0`, `sdr_dimming=0`,
  `early_wakeup=1`, `async_powermode=1`, `hdr10_gpu_target=1`, `disable_3d_adaptive_tm=1`.
- **QSPM y perf HAL** — `ro.vendor.qspm.enable=true`,
  `ro.vendor.extension_library=libqti-perfd-client.so` y `vendor.audio.feature.kpi_optimize.enable=true`.
- **Kernel con configs de Motorola** — el merge OSS incluye `CONFIG_SCHED_MOTO_UNFAIR=m`,
  `CONFIG_UFSFEATURE`, `CONFIG_UFSHID`, `CONFIG_SCSI_SKHID`, `CONFIG_MICRON_UFSHID`,
  `CONFIG_BATT_THERMAL_100K_MALMO` y `CONFIG_I2C_MSM_GENI_GPIO_RECOVERY` (en los
  `*_malmo.config` de stock copiados al workspace y en el `moto-blair-malmo-oss.config`).
- **Parches de estabilidad de kernel preparados (2026-11-22 15:52–15:58)** —
  `binder: fix UAF caused by offsets overwrite` (FROMLIST), `dma-buf: heaps: Fix off-by-one in CMA
  heap fault handler`, `HID: core: zero-initialize the report buffer`, `scsi: ufs: core: Fix
  ufshcd_abort_one/clear_cmd racing issue`, `sch_multiq` OOB write, `uvcvideo` frame parsing,
  `sched/fair: Use all little CPUs for CPU-bound` y el de sedona de TDDI. `build_malmo_oss.sh` no
  aplica parches: **no están en el `Image` compilado**; quedan como trabajo pendiente.
- **Caveat de configuración** — `cfgdiff.txt` registra **322 líneas `CONFIG_*` distintas** entre el
  `stock.config` (Linux 6.1.145, clang 17) y la configuración usada en los intentos (clang 20,
  `ARCH_BLAIR`+`ARCH_HOLI`, `CORESIGHT*`/`ARM_SMMU`/`CFG80211` como módulos). Dado que el `Image`
  final no se comparó contra `kernel.stock` (§1), el impacto real de esas diferencias no está
  medido **(sin confirmar)**.

---

## 11. Huella: icono del bloqueo solo al tocar (25–26 nov)

El icono de huella (device entry icon) estaba **visible todo el tiempo** en la pantalla de bloqueo.

- **`UdfpsTouchState.kt` (nuevo)** — singleton con un `StateFlow<Boolean>` de "dedo en el sensor".
  Se escribe en `UdfpsController.onFingerDown`/`onFingerUp` (solo UDFPS óptico).
- **`DeviceEntryIconViewModel.kt`** — nuevo `udfpsIconTouchAlpha`: oculto por defecto, 1 al bajar
  el dedo y se mantiene **1,2 s** tras levantarlo (`UDFPS_ICON_LINGER_MS`).
- **`DeviceEntryIconViewBinder.kt`** — multiplica por ese alpha el icono **y** su círculo de fondo.
  No cambia el tipo de icono (`FINGERPRINT`), así que la interacción con el sensor sigue igual.
- **`lineage_config.xml`** — nuevo `config_udfpsIconOnTouchOnly` (default `false`).
- **`SystemUIOverlayMalmo/config.xml`** — `true` para malmo. Revertir = ponerlo en `false`.

**Verificado:** en el bloqueo ya **no aparece** el icono (captura 07:44). La parte de "aparece al
tocar" no se pudo medir por ADB: un `input tap` **no llega** al overlay UDFPS (`sys.udfps.touch`
se queda en 0); solo lo confirma un dedo real.

## 12. Refresco adaptativo 120↔60 (26 nov)

Síntoma: el panel se quedaba fijo (120 o 60 según el ajuste), nunca dinámico.

- **Causa del stock**: lo hacía **DPPS** (dynamic fps de Qualcomm). Aquí está habilitado
  (`vendor.display.enable_dpps_dynamic_fps=1`) pero muere con `-EOPNOTSUPP` porque el kernel OSS
  no trae `techpack/display` (SDE) y el `msm/dpu1` upstream no expone el histograma DSPP.
- **Implementación propia en el framework** (no depende del vendor):
  - `Vote.java`: nueva prioridad `PRIORITY_IDLE_REFRESH_RATE = 24`; `PRIORITY_UDFPS` pasa a 25.
  - `DisplayModeDirector.java`: `IdleRefreshRateObserver` vota `[min,min]` (60 Hz) tras
    `lineage_adaptive_refresh_idle_ms` sin interacción, y retira el voto al primer toque.
  - `PointerEventDispatcher.java` (WM): avisa en cada `ACTION_DOWN/MOVE/UP` (con throttle de
    100 ms dentro del observer).
- **Control en caliente, sin recompilar:**
  - `settings put global lineage_adaptive_refresh 1` (activar)
  - `settings put global lineage_adaptive_refresh_idle_ms 1200` (retardo)
  - `settings put global lineage_adaptive_refresh 0` (desactivar)
- **Iteración**: la primera versión usaba `InputManagerInternal.createInputChannel()`, que en
  Android 17 **no registra el canal como monitor** → nunca llegaban toques y el panel se quedaba
  en 60. Se cambió a `PointerEventDispatcher`, que ya recibe todos los toques del display.

**Verificado (`24.0-20261126`):** en reposo baja a **60 Hz** con el voto
`PRIORITY_IDLE_REFRESH_RATE → [60,60]`; con el flag a 0 el voto desaparece y vuelve a **120**.
El retorno a 120 al tocar requiere el build con `PointerEventDispatcher` (compilado 26-nov 07:54,
`super.img` pendiente de regenerar y flashear).

## Pendientes / riesgos abiertos

- **Cámara**: aplicar `camera-build-patch/` al device tree y compilar; decidir si se acepta perder
  Portrait/Night Vision con MCF off o se parchea la app (smali/Frida) para desactivar solo el
  postprocesado. Cámara lenta / vídeo frontal / timelapse / lanzamiento por CLI siguen roto
  (F2–F4). Las 4 libs de cámara de `cam-test/aplicar-fix-libs-camara.sh` siguen sin entrar en la
  build (el árbol estaba en `/home` ro).
- **Gralloc de stock**: parche listo, «falta compilar y probar en el teléfono»; sin él el vídeo sale
  verde.
- **Kernel OSS**: parches de `malmo-oss/patches/` sin aplicar; comparación con `kernel.stock`
  pendiente y `cfgdiff` sin revisar del todo.
- **Huella**: falta probar en **Enforcing** (hoy permisivo) y re-medir tasa de acierto sin forzar
  120 Hz.
- **VoWiFi**: depende del operador (334140 sin `carrier_wfc_ims_available_bool`), no de la ROM.
- **TWRP**: imagen de vibración `twrp-malmo-haptics-erofs.img` no llegó a flashearse (el teléfono
  dejó de aparecer en `adb`/`fastboot` antes); `aera-rdmod` igual. El recovery sigue en SELinux
  permisivo (los servicios del panel y `fodbridge` necesitan reglas para Enforcing).
- **Display**: `0002` (gralloc) y `0001` (allocator) son parches contra repos sincronizados
  (`hardware/qcom-caf/sm6375-6.1/display`): hay que **reaplicarlos tras cada `repo sync`**.
- **Aperture**: quedó fuera de la ROM a propósito; si se quiere cámara por defecto hay que decidir
  app (Moto Camera 4 o GCam).

## Evidencia

- Device tree: `/home/ivan/android/lineage/device/motorola/malmo` (mtimes 2026-10-20 → 2026-11-25),
  `fodbridge/`, `sepolicy/`, `overlay/`, `init/etc/`, `properties/`, `audio/`, `recovery/`.
- `git -C /home/ivan/android/lineage/frameworks/base diff`: 7 archivos, +355/−7
  (`UdfpsController.java`, `UdfpsControllerOverlay.kt`, `UdfpsHelper.kt`, `DozeSensors.java`,
  `DeviceEntryIconViewBinder.kt`, `DeviceEntryIconViewModel.kt`, `lineage_config.xml`) y
  `UdfpsTouchState.kt` nuevo. `frameworks/av`: `FrameDecoder.cpp` +15/−1. `frameworks/native`:
  sin cambios de código. `packages/apps/Settings`: sin cambios.
- Handoffs y reportes: `HANDOFF-IA-MALMO-EN.md`, `HANDOFF-IA-MALMO.md` (TWRP/FBE),
  `TWRP-MALMO-DOC.md`, `VIBRACION-TWRP.md`, `cam-test/REPORTE-CAMARA-MALMO.md`,
  `cam-test/HANDOFF-OPE-LTM-MALMO.md`.
- LEEMEs por área: `~/Descargas/LineageOS-24.0-Unofficial-Malmo/arreglos-malmo/{audio,camara,
  huella,systemui,suspension,pantalla,nfc,recovery,gestos,dolby}/LEEME.md` y el
  `LEEME.md` raíz (tabla síntoma/causa/estado).
- Parches: `arreglos-malmo/*/*.patch` (2026-11-20 02:48 → 2026-11-21 22:39),
  `~/malmo-kbuild/malmo-oss/patches/`, `camera-build-patch/`, `cam2phys/`, `motocam/`.
- Logs/props del equipo: `lineage-logs/` (dumpsys y logcat de cámara 0.5x/1x con MCF on/off,
  `props_lineage.txt` con `ro.build.date`, `va_aosp.support=1`, `nfc.config_file_name`,
  `camera.aux.packagelist`) y `logs-camara/` (capturas de logcat de las pruebas de cámara).

## Estado al 2026-11-26 (cierre de sesión)

- ROM instalada: **24.0-20261126** (`services.jar` 25.052.875, `SystemUI.apk` 44.074.681) con los
  parches 11 y la primera versión de 12.
- El arreglo de 12 con `PointerEventDispatcher` **está compilado** (`system.img` 07:54) pero
  **no flasheado**: faltaba regenerar `super.img`. Además el disco de build
  (`nvme1n1p2`, label `lineage`) quedó **desmontado**.
- Pendiente inmediato: montar el disco, `m superimage`, y flashear `super.img` por bootloader
  (`fastboot flash super super.img`), que fue el método que sí funcionó (84 s).
- Respaldos: `backup-systemui/` (SystemUI, overlay, `services.jar` + odex/vdex/art,
  `system-ORIGINAL.img`) y `parches/01-systemui-y-refresco.patch`.

### Bugs abiertos detectados al verificar

1. **Updater no abre** (`org.lineageos.updater` → SIGABRT en
   `libui.so GraphicBufferMapper::GraphicBufferMapper()`). Causa:
   `Gralloc4: mapper 4.x is not supported` + `GraphicBufferMapper: gralloc-mapper is missing`.
   Es del stack de gralloc, no del Updater; afecta a apps que inicializan HWUI por esa vía.
   Por eso no se pudo instalar el OTA como "actualización local".
2. **Dolby E-AC3/Atmos falla al primer intento tras arrancar**: `Failed to find matching codec
   c2.dolby.eac3.decoder.eac3`. El store Dolby arranca con 4-5 s de retraso por
   `zz-dolby-c2-delay.rc` (`on property:sys.boot_completed=1`), y `MediaCodec` lo pide antes.
3. **TWRP**: `adb shell` roto en `3.7.1_14-malmo-20261124`
   (`exec '/system/bin/sh' failed: Too many symbolic links encountered`), lo que impide flashear
   por esa vía.
