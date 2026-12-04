# HANDOFF — Dolby (E-AC-3 / Atmos) no reproduce en moto g85 5G con LineageOS 24 (A17)

Documento autónomo para que otro agente/ingeniero pueda retomar el problema sin acceso a la
conversación original. Fecha: 2026-11-25. Todos los datos son verificados en el dispositivo
salvo donde se marca como hipótesis.

---

## 0. TL;DR

- El archivo Dolby es **E-AC-3 JOC (Dolby Digital Plus + Atmos), 5.1, 48 kHz, 768 kbps** en `.m4a`.
- El framework busca el store `android.hardware.media.c2@1.0::IComponentStore/default1`.
- Con la ROM tal cual, **ese store no se registra**: el servicio Dolby (`/vendor/bin/hw/vendor.dolby.media.c2@1.0-service`)
  crashea con SIGSEGV (null deref) al llamar `registerAsService`, porque
  `GetCodec2DolbyComponentStore()` devuelve null.
- **Causa raíz nº1 encontrada:** el `libcodec2_store_dolby.so` del port, al cargarse, arrastra
  `/system/lib64/libmedia.so`, que necesita `android::PermissionCache::checkPermission()`. En el
  namespace de vendor se resuelve `/vendor/lib64/libbinder.so` (viejo, A15), que **no define ese
  símbolo** → `dlopen` falla → store null → crash.
  - Comprobado: `md5 /vendor/lib64/libbinder.so = d5ea33d0cf841dece35f311b14d9d75b` (sin el símbolo)
    vs `/system/lib64/libbinder.so = e478baf7491a59e5cd0135660e167e5c` (con el símbolo).
  - Forzando el libbinder de A17 (`LD_LIBRARY_PATH=/system/lib64:/vendor/lib64:/apex/com.android.i18n/lib64`)
    el store **sí se registra** (`lshal` muestra `IComponentStore/default1`) y el framework
    **crea** el decodificador (`c2.dolby.eac3.decoder.eac3-joc`).
- **Causa raíz nº2 (bloqueante actual):** al configurar el decoder, el framework envía un
  `C2GlobalParam<C2Tuning, C2SimpleArrayStruct<unsigned int>, 2068, void>` y el plugin Dolby
  crashea con SIGSEGV en `C2InterfaceHelper::Field<unsigned int>::Field` (FieldHelper nulo).
  Backtrace en §6.4. Es un desajuste de registro de parámetros entre los prebuilts del port y el
  `libcodec2_hidl@1.0` que compila esta ROM.
  - Ya verificado: el param 2068 es `output.subscribed-indices` (`C2SubscribedParamIndicesTuning`),
    que CCodec envía al suscribirse; no es un tuning de Dolby.
  - Hipótesis de doble `C2InterfaceHelper` (vndk vs vndk-aidl) **descartada**: se probó la misma
    implementación bajo ambos SONAME y el crash persiste (§12).
- **La ruta AIDL no existe** en este port: los dos binarios Dolby (`vendor.dolby.media.c2@1.0-service`
  y `dolbycodec2`) registran por **HIDL** (`IComponentStore::registerAsService`).
- El stack Dolby **stock de malmo (A15)** no es una alternativa ligera: arrastra el media/graphics
  stack A15 (`bufferpool2-V1`, `libstagefright_bufferqueue_helper`, `libui`…) que A17 ya no tiene.
- **Workaround funcional hoy:** VLC (decodifica con su propio ffmpeg) y archivos convertidos a AAC.

---

## 1. Dispositivo y entorno

| Dato | Valor |
|---|---|
| Modelo | moto g85 5G (`malmo`, XT2427-4 RETCN) |
| SoC | Qualcomm SM6375 "blair" |
| ROM | **LineageOS 24.0-20261124-UNOFFICIAL-malmo** (Android **17**, SDK 37) |
| Fingerprint | `motorola/malmo_g/msi:16/W1UOS36M-W1-ST31/c4123:user/release-keys` |
| Kernel | `6.1.145-Mantecado` |
| ABI | arm64-v8a |
| SELinux | **Permissive** |
| Root | **No disponible**: `adb root` responde "ADB Root access is disabled by system setting" aunque `settings global adb_root_enabled=1`. Sin Magisk/KernelSU. |
| adb | `adb -s ZY22K6KRKT` (¡a veces también aparece una tablet Samsung SM-T210 en recovery; usar `-s`!) |
| A/B | sí, slot `_b` |

**Árbol de compilación:** `~/android/lineage` (LineageOS 24, Android 17). `out/` es un symlink a
`/run/media/ivan/lineage/out` (ext4). Script de compilación:
`~/Descargas/LineageOS-24.0-Unofficial-Malmo/compilar-malmo.sh` (usa `systemd-run --user` con
`MemoryHigh=8G`; tarda ~31 min por módulo en esta máquina de 14 GB RAM + 110 GB swap).

**Firmware stock disponible en disco:**
`~/Descargas/XT2427-4_MALMO_RETCN_15_V1UOC35H.50-15-11_subsidy-DEFAULT_regulatory-DEFAULT_CFC.xml.zip`
(A15, `super.img` en 17 sparsechunks; cada chunk es una sparse image de espacio completo con SKIP,
hay que fusionarlas por bloques, no concatenarlas).

**Entorno del agente:** el sandbox de DSH monta todo `/` en solo lectura (`bwrap --ro-bind / /`),
así que para compilar/escribir en `~/android/lineage` o `/run/media/...` hace falta ejecutar con
`sandbox_permissions: danger-full-access`. Los comandos "normales" fallan con EROFS y parece un
disco ro, pero **es el sandbox**.

---

## 2. El problema

El usuario no puede reproducir música Dolby desde el teléfono con el reproductor local
(PixelPlayer `com.theveloper.pixelplay`, y también Twelve `org.lineageos.twelve`). Los archivos
normales (MP3/AAC) suenan bien. El archivo Dolby se queda en silencio/buffering, o el reproductor
muestra error de decoder.

No es un problema de altavoz ni de la app: el teléfono (stock) sí soporta Dolby Atmos. El problema
es la ROM: el stack Dolby del port no funciona en este build.

---

## 3. Archivo de prueba

`/sdcard/Download/Manchild_091619.m4a` — "Manchild" de Sabrina Carpenter (descarga Dolby/Atmos).

```
codec_name=eac3
codec_long_name=ATSC A/52B (AC-3, E-AC-3)
profile=Dolby Digital Plus + Dolby Atmos
sample_rate=48000
channels=6
channel_layout=5.1(side)
bit_rate=768000
duration=213.7 s
```

---

## 4. Arquitectura Dolby en esta ROM

El Dolby viene del port **swiitch-OFF-Lab/hardware_dolby**, rama **moto-A17**, commit `3aee21c`
("dolby: Remove Head Tracking"). Se hereda con `$(call inherit-product, hardware/dolby/dolby.mk)`
en `device/motorola/malmo/device.mk`. La app es `packages/apps/DolbyUI` (rama `aa`) + `DolbyAtmos`.

Piezas relevantes en `/vendor`:

| Archivo | Origen | Notas |
|---|---|---|
| `bin/hw/vendor.dolby.media.c2@1.0-service` | port (prebuilt, 526 KB) | servicio C2 **HIDL**; registra `IComponentStore/default1` |
| `lib64/libcodec2_store_dolby.so` (273 KB) | port | store; hace `dlopen` de los plugins |
| `lib64/libcodec2_soft_dolby.so` (471 KB) | port | **NO exporta `CreateCodec2Factory`** (no es plugin C2 estándar) |
| `lib64/libcodec2_soft_ddpdec.so` (3.4 MB) | port | decodificador real; **sí** exporta `CreateCodec2Factory` |
| `lib64/libcodec2_soft_ac4dec.so` (3.5 MB) | port | decodificador AC-4; **sí** exporta `CreateCodec2Factory` |
| `lib64/libcodec2_vndk-aidl.so`, `libcodec2_aidl-dolby.so`, `libcodec2_hal_common-aidl.so`, `libcodec2_hidl_plugin-dolby.so`, `libdlbdsservice.so`, `libdeccfg.so`, `libstagefright_foundation-dolby.so` | port | cadena de dependencias |
| `bin/hw/dolbycodec2` | port (solo `TARGET_INCLUDES_DolbyVision=true`) | **también HIDL**; no instalado en este build |
| `etc/media_codecs_dolby_audio.xml` | port | declara `c2.dolby.eac3.decoder` (tipos ac3/eac3/eac3-joc) y `c2.dolby.ac4.decoder` |
| `etc/vintf/manifest/vendor.dolby.media.c2.xml` | port | declara **`IComponentStore/default1`** |
| `etc/init/vendor.dolby.media.c2@1.0-service.rc` | port | `class hal`, user mediacodec |
| `etc/init/zz-dolby-c2-delay.rc` | device tree (parche manual) | intento previo de arrancar el servicio tarde (`on property:sys.boot_completed=1`); **no arregla el crash** |

También hay `vendor.dolby.hardware.dms@2.0-service` (HIDL DMS, pid ~1309) y la app `co.aospa.dolby`.

VINTF del dispositivo (verificado): `IComponentStore/default1` declarada, pero `lshal` **no** mostraba
esa instancia con la ROM tal cual.

---

## 5. Cronología del diagnóstico (con evidencia)

### 5.1 El framework busca `default1` y no está

Al reproducir con Twelve/PixelPlayer:

```
I/hwservicemanager: Since android.hardware.media.c2@1.0::IComponentStore/default1 is not registered,
                     trying to start it as a lazy HAL ...
I/hwservicemanager: Tried to start ... as a lazy service, but was unable to.
D/CCodec: allocate(c2.dolby.eac3.decoder.eac3-joc)
D/CCodec: previous call to allocate exceeded timeout and the component is already released
```

Con la ROM original: `E/CCodec: Codec2 component "c2.dolby.eac3.decoder" died.`,
`E/MediaCodec: DEAD_OBJECT 0xffffffe0`, `MediaCodecRenderer: Failed to initialize decoder`.
Reproducido idéntico en **Twelve** (reproductor de LineageOS) y **PixelPlayer**: no es la app.

`lshal` mostraba solo:
```
android.hardware.media.c2@1.0::IComponentStore/default    (QTI, pid 4350)
android.hardware.media.c2@1.0::IComponentStore/default2   (QTI audio, pid 1322)
android.hardware.media.c2@1.0/1.1/1.2::IComponentStore/software (media.swcodec, pid 1677)
```

### 5.2 Por qué no se registra: el store devuelve null

Ejecutando el servicio a mano (`/vendor/bin/hw/vendor.dolby.media.c2@1.0-service`) **siempre** crashea:

```
D/vendor.dolby.media.c2@1.0-service: vendor.dolby.media.c2@1.0-service starting...
D/vendor.dolby.media.c2@1.0-service: Instantiating Dolby Codec2's IComponentStore service...
Fatal signal 11 (SIGSEGV), code 1 (SEGV_MAPERR), fault addr 0x4
backtrace:
  #01 android::RefBase::incStrong(void const*) const
  #02 std::__1::__function::__func<...static_constructor()::$_0, sp<IBinder>(void*)>::operator()
  #03 android::hardware::getOrCreateCachedBinder(android::hidl::base::V1_0::IBase*)
  #04 BpHwServiceManager::_hidl_addWithChain(...)
  #06 IComponentStore::interfaceChain(...)
  #07 android::hardware::details::registerAsServiceInternal(...)
  #08 IComponentStore::registerAsService(...)
  #09 main+388
```

Interpretación: `GetCodec2DolbyComponentStore()` devolvió null; `registerAsService()` se llama sobre
un `sp` nulo y el callback HIDL hace `incStrong(null)`.

### 5.3 VLC sí reproduce

VLC para Android (3.7.1 oficial arm64, instalado con `adb install`) usa su propio libvlc/ffmpeg:
decodifica E-AC-3 + downmix a estéreo **sin usar MediaCodec**. Confirmado que suena.

### 5.4 El stack stock A15 no es viable

Se extrajo el `vendor` y el `system` del firmware A15. El stock de malmo usa **otra arquitectura
Dolby**: store software (`libcodec2_store_dolby.so` 137 KB, sin DMS/DSP) + `libcodec2_hidl_plugin.so`
+ `libcodec2_soft_ddpdec/ac4dec`, y registra **`default9`** (su VINTF lo declara).

Probado en vivo en `/data/local/tmp/a15` con la cadena A15 completa: aparece un rosario de
incompatibilidades A15→A17:

```
library "android.hardware.media.bufferpool2-V1-ndk.so" not found
cannot locate symbol "android::GraphicBufferSource::getHGraphicBufferProducer()"   (libstagefright_bufferqueue_helper A15)
cannot locate symbol "android::GraphicBufferMapper::lock(...)"                     (libui A15)
...
```

Conclusión: portar el stock A15 obliga a arrastrar el media/graphics stack A15 completo (namespace,
Soong, sepolicy). **Descartado.**

### 5.5 Descubrimiento clave: `libbinder` de vendor tapa al de A17

Se creó un binario de diagnóstico (§9) que hace `dlopen("libcodec2_store_dolby.so")` y llama
`android::GetCodec2DolbyComponentStore()`:

```
RESULT: dlopen(libcodec2_store_dolby.so) FAILED: cannot locate symbol
  "_ZN7android15PermissionCache15checkPermissionERKNS_8String16Eij"
  referenced by "/system/lib64/libmedia.so"
```

Causa: `libmedia.so` (A17, /system) depende de un símbolo nuevo de `libbinder` A17, pero en el
namespace de vendor se carga `/vendor/lib64/libbinder.so` (viejo) que no lo tiene.

Verificación:
```
md5 /vendor/lib64/libbinder.so = d5ea33d0cf841dece35f311b14d9d75b   (0 ocurrencias del símbolo)
md5 /system/lib64/libbinder.so = e478baf7491a59e5cd0135660e167e5c   (1 ocurrencia)
```

Forzando el libbinder A17:
```
LD_LIBRARY_PATH=/system/lib64:/vendor/lib64 ./dolby-c2-diag
  RESULT: dlopen OK
  RESULT: store=0xb400007950e1aa48
  RESULT: STORE OK
```

**Hito:** con
```
LD_LIBRARY_PATH=/system/lib64:/vendor/lib64:/apex/com.android.i18n/lib64 \
  /vendor/bin/hw/vendor.dolby.media.c2@1.0-service
```
- `lshal` muestra `android.hardware.media.c2@1.0::IComponentStore/default1  (pid 20283)`.
- Reproduciendo el archivo: `D/CCodec: Created component [c2.dolby.eac3.decoder] for
  [c2.dolby.eac3.decoder.eac3-joc]` y empiezan los logs `DlbDecParamCache`/`DlbDecParamArray`.
- O sea: **el store y el decoder ya se crean**; el problema nº1 está resuelto.

(Nota: el path del apex de i18n hace falta porque el binario de vendor no ve `libandroidicu.so`, que
solo vive en `/apex/com.android.i18n/lib64/`.)

### 5.6 Crash nº2: `C2Tuning` (bloqueante actual)

Inmediatamente después de crear el componente, al configurarlo, el servicio muere:

```
Fatal signal 11 (SIGSEGV), code 1 (SEGV_MAPERR), fault addr 0x8 (read)
Cause: null pointer dereference
  #00 C2InterfaceHelper::Field<unsigned int>::Field(std::shared_ptr<C2InterfaceHelper::FieldHelper>,
                                                     C2Param::Index)
      /vendor/lib64/libcodec2_vndk-aidl.so
  #01 C2InterfaceHelper::Param<C2GlobalParam<C2Tuning, C2SimpleArrayStruct<unsigned int>, 2068, void>>
        ::F<unsigned int const>(unsigned int const&)
      /vendor/lib64/libcodec2_soft_dolby.so
  #02 android::Setter<C2GlobalParam<C2Tuning, C2SimpleArrayStruct<unsigned int>, 2068, void>>
        ::NonStrictValuesWithNoDeps(bool, C2InterfaceHelper::Param<...>&)
      /vendor/lib64/libcodec2_soft_dolby.so
  #03 C2InterfaceHelper::ParamBuilder<...>::withSetter<>(...)::lambda
  #04 C2InterfaceHelper::ParamHelper::Impl::trySet(...)
      /vendor/lib64/libcodec2_vndk-aidl.so
  #05 C2InterfaceHelper::config(...)
  #06 libcodec2_hidl@1.0.so ... CompIntf::config(...)
  #07 CachedConfigurable::config(...)
  #08 /system/lib64/android.hardware.media.c2@1.0.so ... _hidl_config
  #10 /system/lib64/libhidlbase.so ...
```

Log previo del cliente:
```
I/CCodecConfig: query failed after returning 0 values (CORRUPTED)
W/MediaCodecRenderer: Failed to initialize decoder: c2.dolby.eac3.decoder.eac3-joc (0xffffffe0)
E/MediaCodecAudioRenderer: Decoder init failed ...
D/CCodec: allocate(c2.dolby.eac3.decoder.eac3)   ← reintento sin JOC, el store ya murió
E/Codec2Client: createComponent(c2.dolby.eac3.decoder) -- transaction failed.
```

Hipótesis principal: el framework A17 manda un parámetro de tuning global (índice 2068) que el
plugin registra con otro layout/registro; el `FieldHelper` sale nulo y el setter revienta. Es el
segundo "blob mal emparejado": el plugin del port contra el `libcodec2_hidl@1.0`/`libcodec2_vndk-aidl`
de este build.

### 5.7 La ruta AIDL no existe

Se comprobó con `strings` que **`dolbycodec2` también registra por HIDL**
(`IComponentStore::registerAsService`). No hay store AIDL en el port; `libcodec2_aidl-dolby.so` es
solo una librería de soporte (param types / hal común), no un servicio AIDL.

---

## 6. Evidencia cruda

### 6.1 Estado del store antes (ROM tal cual)
```
lshal | grep media.c2
  IComponentStore/default     4350
  IComponentStore/default2    1322
  IComponentStore/software    1677
```
Sin `default1`.

### 6.2 Tombstone del crash inicial (registerAsService)
Ver §5.2 (fault addr 0x4, `incStrong` → `getOrCreateCachedBinder(null)`).

### 6.3 Tras forzar libbinder A17
```
lshal | grep default1
  android.hardware.media.c2@1.0::IComponentStore/default1   20283
  android.hidl.base@1.0::IBase/default1                     20283
```

### 6.4 Tombstone del crash de configuración (C2Tuning)
Ver §5.6.

### 6.5 md5 relevantes
```
/vendor/lib64/libbinder.so   d5ea33d0cf841dece35f311b14d9d75b   (sin PermissionCache::checkPermission)
/system/lib64/libbinder.so   e478baf7491a59e5cd0135660e167e5c   (con el símbolo)
/vendor/lib64/libhidlbase.so d9bed94f8c45f046fdceb6d9dbb11566   (= out/target/product/malmo/vendor/lib64)
/vendor/lib64/android.hardware.media.c2@1.0.so 4f838495ed601688caf88c2a9f370433
```

### 6.6 Ubicación del símbolo que falta
Definido en `/system/lib64/libbinder.so`; también aparece en `libgui.so`, `libmedia.so`,
`libstagefright.so`, `libmediautils.so`, `libgpuwork.so`, `/vendor/lib64/libbinder_shim.so`.
`libandroidicu.so` solo existe en `/apex/com.android.i18n/lib64/`.

---

## 7. Hipótesis abiertas (para el segundo agente)

1. **Desajuste de versión del wrapper HIDL.** El port `moto-A17` se compiló contra un árbol AOSP
   concreto; `libcodec2_hidl@1.0`/`libcodec2_vndk-aidl` de este build serializan el param 2068 de otra
   forma. ¿Existe en el repo de swiitch una revisión de AOSP/A17 esperada (manifests, `repo init`)?
   ¿El maintainer publica los prebuilts con su `libcodec2_hidl` correspondiente?
2. **Evitar el param problemático.** ¿De dónde sale el `C2Tuning` global 2068? Si lo envía el cliente
   (CCodec) al configurar, ¿se puede evitar con un patch en `frameworks/av/media/codec2/sfplugin`
   (p. ej. no enviar tuning params no soportados, o tratar CORRUPTED como no-op)? Sería un hack de ROM.
3. **Reemplazar el wrapper.** ¿Se puede compilar `libcodec2_hidl@1.0` desde el árbol del port (fuente)
   en vez de usar el de AOSP? El repo solo trae prebuilts.
4. **`libbinder` en vendor.** ¿Es seguro para esta ROM reemplazar `/vendor/lib64/libbinder.so` por el
   de A17 (o usar un wrapper/`LD_PRELOAD` por servicio)? El hallazgo sugiere que **cualquier** blob de
   vendor que cargue libs de sistema A17 (libmedia) fallará igual. ¿Afecta a otros HALs?
5. **`default9` vs `default1`.** El stock usa `default9`; el port `default1`. Si algún día se usa el
   stack stock, hay que alinear VINTF.
6. **¿El crash de `C2Tuning` es de la ruta HIDL o del plugin?** Se podría probar el plugin
   `libcodec2_soft_ddpdec.so` directamente con un store propio (Opción B del handoff anterior) para
   ver si el fallo es del wrapper o del decoder.

---

## 8. Qué se probó y qué no

**Probado (sin flashear, en `/data/local/tmp`):**
- Reproducción con Twelve y PixelPlayer (falla igual, no es la app).
- Servicio Dolby a mano (crash reproducido).
- Diagnóstico `dlopen` + `GetCodec2DolbyComponentStore()` (null → causa libbinder).
- Stack A15 completo (incompatibilidades en cascada).
- Servicio Dolby con libbinder A17 (store registra, decoder se crea, crash en configure).
- `dolbycodec2` (es HIDL, no AIDL).

**No probado / pendiente:**
- Flash de una ROM parcheada (todo lo anterior fue en runtime).
- Parche en `CCodec` para evitar el tuning param.
- Store propio en vendor con `ddpdec/ac4dec` (Opción B) — descartado de momento porque usaría el
  mismo wrapper.
- Sustituir `/vendor/lib64/libbinder.so` por el A17.

---

## 9. Cómo reproducir

### 9.1 Reproducir el fallo original
```bash
adb -s ZY22K6KRKT logcat -c
adb -s ZY22K6KRKT shell am force-stop com.theveloper.pixelplay
adb -s ZY22K6KRKT shell am start -n com.theveloper.pixelplay/.ExternalPlayerActivity \
  -a android.intent.action.VIEW \
  -d "content://media/external/audio/media/76" -t "audio/mp4" --grant-read-uri-permission
sleep 12
adb -s ZY22K6KRKT logcat -d -v time | grep -iE "eac3|DEAD_OBJECT|Decoder init|CCodec"
```
(el id 76 corresponde a `Manchild_091619.m4a`; se puede obtener con `content query`).

### 9.2 Reproducir el store OK + crash de config
```bash
adb -s ZY22K6KRKT shell "logcat -c; \
  LD_LIBRARY_PATH=/system/lib64:/vendor/lib64:/apex/com.android.i18n/lib64 \
  timeout 90 /vendor/bin/hw/vendor.dolby.media.c2@1.0-service" &
sleep 4
adb -s ZY22K6KRKT shell "lshal | grep default1"     # debe aparecer
# reproducir el archivo (9.1) y ver el tombstone de C2Tuning
```

### 9.3 Diagnóstico (`dolby-c2-diag`)
Módulo creado en el árbol: `device/motorola/malmo/dolby-diag/` (Android.bp + diag.cpp).
Compilar:
```bash
cd ~/android/lineage && source build/envsetup.sh && breakfast malmo userdebug
m -j8 dolby-c2-diag
adb push out/target/product/malmo/vendor/bin/hw/dolby-c2-diag /data/local/tmp/
adb shell chmod 755 /data/local/tmp/dolby-c2-diag
# falla (libbinder viejo):
adb shell "cd /data/local/tmp && LD_LIBRARY_PATH=/vendor/lib64:/system/lib64 ./dolby-c2-diag"
# funciona (libbinder A17):
adb shell "cd /data/local/tmp && LD_LIBRARY_PATH=/system/lib64:/vendor/lib64 ./dolby-c2-diag"
```
Salida esperada del segundo: `RESULT: STORE OK` (y un abort benigno al salir por
`pthread_mutex_destroy`).

---

## 10. Estado del árbol y del teléfono

- **Teléfono:** intacto salvo VLC instalado y archivos de prueba. No se flasheó nada. Los binarios
  de prueba en `/data/local/tmp` ya se borraron; no queda nada modificado en el dispositivo.
- **Árbol:** se agregó `device/motorola/malmo/dolby-diag/` (módulo de diagnóstico, compila bien).
  No se modificó `frameworks/av` ni `hardware/dolby` todavía.
- **Workaround activo:** VLC 3.7.1 (`org.videolan.vlc`) + `Manchild_AAC_stereo.m4a` (AAC 256k estéreo).
- Logs crudos en el workspace del agente: `pixelplay2.log`, `twelve2.log`, `play3.log`…`play6.log`,
  `twelve.log`, `pixelplayer.log`.

---

## 11. Preguntas concretas para el segundo agente

1. ¿El crash de `C2GlobalParam<C2Tuning,2068>` es evitable sin tocar los prebuilts, y desde dónde se
   envía ese param (CCodec, `C2PlatformComponentStore`, o el propio plugin)?
2. ¿Merece la pena el parche en `CCodec` para no enviar tuning params no soportados, o es mejor
   conseguir un `libcodec2_hidl@1.0` compilado contra el árbol del port?
3. ¿El desajuste de `libbinder` puede explicar otros fallos del ROM (más allá de Dolby)?
4. ¿Existe una forma de que un proceso de vendor vea `libandroidicu.so` y el `libbinder` A17 sin
   `LD_LIBRARY_PATH` (p. ej. `android_namespace`, `ld.config.txt` del ROM, o mover libs)?
5. ¿Alguna versión/rama de `hardware_dolby` (A16/A17) trae el stack AIDL o un `libcodec2_hidl`
   compatible que evite el problema?

---

---

## 12. Anexo — Ronda tras la segunda opinión (2026-11-25, noche)

Un segundo agente leyó el handoff y los logs y aportó una hipótesis clave: el param **2068 no es
un tuning de Dolby**, es `C2SubscribedParamIndicesTuning` (`C2_PARAMKEY_SUBSCRIBED_PARAM_INDICES`,
"output.subscribed-indices"), que CCodec envía al suscribirse a cambios de configuración. Se
verificó en el log:

```
D/ReflectedParamUpdater: extent() != 1 for single value type: output.subscribed-indices.values
...
D/CCodecConfig: Failed to subscribe to parameters => CORRUPTED
```

Consecuencias: el crash ocurre en **cualquier** componente/archivo, antes de decodificar audio; no
es E-AC-3. Y el crash está dentro de `libcodec2_soft_dolby.so` (capa de interfaz del plugin), no en
el wrapper HIDL. Descartado el parche en CCodec: sin la suscripción no llegan los cambios de
formato de salida (canales/sample rate).

### 12.1 Hipótesis 1 (dos implementaciones de `C2InterfaceHelper`) — DESCARTADA

Comprobaciones:

- `libcodec2_vndk.so` y `libcodec2_vndk-aidl.so` son **gemelas**: ambas exportan 99 símbolos
  `C2InterfaceHelper` y 2 constructores `Field<unsigned int>`.
- Mapas de memoria del proceso que crashea (servicio arrancado a mano, mismo uid shell):
  se cargan **a la vez** `/system/lib64/libcodec2_vndk.so` y `/vendor/lib64/libcodec2_vndk-aidl.so`
  (además de `/vendor/lib64/libcodec2_hidl@1.0.so`, `libcodec2_hal_common-aidl.so`,
  `libstagefright_foundation-atmos.so`, y varias libs de sistema `libstagefright_*`, `libui.so`).

Experimento: se puso la **misma implementación bajo ambos SONAME** (copia de `vndk-aidl` con el
SONAME parcheado in-place a `libcodec2_vndk.so`, sintaxis: reemplazo de bytes de igual longitud en
`.dynstr`), y se lanzó el servicio con
`LD_LIBRARY_PATH=/data/local/tmp/dtest:/system/lib64:/vendor/lib64:/apex/com.android.i18n/lib64`.

Resultado: el store registra (`IComponentStore/default1`), el componente se crea, y **el crash del
`C2Tuning` persiste idéntico** (fault 0x8, mismo backtrace). Por tanto la interposición de símbolos
entre las dos vndk **no** es la causa.

### 12.2 Lectura del backtrace

El camino real es:

```
Cliente CCodec (A17, /system)
  → IComponentStore/config (HIDL)
    → libcodec2_hidl@1.0.so  CompIntf::config / CachedConfigurable::config
      → C2InterfaceHelper::config      (libcodec2_vndk-aidl.so)
        → ParamHelper::Impl::trySet    (libcodec2_vndk-aidl.so)
          → Setter<C2GlobalParam<C2Tuning,...,2068>>::NonStrictValuesWithNoDeps   (libcodec2_soft_dolby.so)
            → Param<...>::F<unsigned int const>                                   (libcodec2_soft_dolby.so)
              → Field<unsigned int>::Field(shared_ptr<FieldHelper>, Index)        (libcodec2_vndk-aidl.so)
                → lee [helper+8] con helper = nullptr → SIGSEGV
```

Es decir: el **plugin** no encuentra el `FieldHelper` del parámetro que él mismo debería haber
registrado con `withFields` (o lo registró con un layout/versión distinta). Es un fallo de la
capa de interfaz del prebuilt, no del decoder ni del transporte HIDL.

### 12.3 Pista de versión (importante)

- Las ramas del repo `swiitch-OFF-Lab/hardware_dolby` traen `libcodec2_soft_dolby.so` de tamaños
  distintos: `A13` 147 968 B; `Dolby-Vision-1.x` 151 608 B; `Dolby-Vision-2.0` **470 897 B**
  (= el actual `moto-A17`); `Dolby-Vision-2.1` 470 537 B; `Dolby-Vision-2.2/2.3/2.4` ~212–213 KB.
- El fingerprint del dispositivo es `motorola/malmo_g/msi:**16**/…`: el vendor es de **A16**,
  mientras la ROM es **A17** (LineageOS 24). El port `moto-A17` parece construido contra un árbol
  AOSP anterior (A16), y el cliente A17 le manda `subscribed-indices` en una forma que su
  `C2InterfaceHelper` no maneja.
- En una de las corridas apareció un `cannot locate symbol CreateCodec2BlockPool` (referenciado por
  `libcodec2_hidl@1.0`); no reproducible de forma consistente (ambas vndk definen el símbolo), pero
  apunta en la misma dirección: prebuilts del port ≠ árbol A17 de esta ROM.

### 12.4 Qué significa

- La causa nº1 (`libbinder`) es real y está resuelta: con el libbinder A17 el store se registra.
- La causa nº2 es **incompatibilidad de versión del plugin Dolby con el cliente A17**; no se
  arregla con configuración, ni unificando vndk, ni con un store propio (usaría el mismo plugin).
- Opciones reales: (a) que el port publique prebuilts compilados contra este árbol A17 (o el
  `libcodec2_hidl`/`vndk` correspondientes); (b) probar el `libcodec2_soft_dolby.so` de otra rama
  del repo (p. ej. `Dolby-Vision-2.1`) junto con su `libcodec2_store_dolby` y sus libs a juego —
  experimento barato en `/data/local/tmp`, aunque las ramas Dolby-Vision son de vídeo;
  (c) hack en CCodec para no suscribirse (desaconsejado por pérdida de updates de formato).

### 12.5 Diag en proceso ampliado (2ª ronda) — el plugin directo NO crashea

Se reescribió `device/motorola/malmo/dolby-diag/diag.cpp` con 10 pruebas (fork por prueba) y se
enlazó con `header_libs: ["libcodec2_headers"]` + `shared_libs: ["libcodec2"]`. Resultados en
`diag-results.txt` (workspace). Ejecución:

```bash
adb shell "cd /data/local/tmp && \
  LD_LIBRARY_PATH=/system/lib64:/vendor/lib64:/apex/com.android.i18n/lib64 ./dolby-c2-diag"
```

| # | Prueba | Resultado |
|---|---|---|
| 0 | maps del proceso de prueba | solo `/system/lib64/libcodec2.so` (la prueba no carga el store) |
| 1 | `store->getParamReflector()->describe(0x814 / 0x10814)` | **null** (el reflector del store no describe el struct; no hay reflector público en la interfaz) |
| 2 | `querySupportedParams_nb` | 33 params, incluye `0x60010814 output.subscribed-indices` |
| 3 | `config_vb` subscribed-indices con **0** elementos | **C2_OK** |
| 4 | `config_vb` con **1** elemento (`0x10814`) | **C2_OK** |
| 5 | `query_vb` del param | **C2_OK**, 1 devuelto |
| 6 | `config_vb` con 1 elemento `raw.sample-rate` (0xd2003000) | **C2_OK** |
| 7 | `config_vb` con 1 elemento `raw.channel-count` (0xd2003001) | **C2_OK** |
| 8 | `config_vb` con 1 elemento `output.media-type` (0x9001080c) | **C2_OK** |
| 9 | `config_vb` con 1 elemento `output.stream-count` (0x50010813) | **C2_OK** |
| 10 | `createComponent` + `comp->intf()->config_vb` con **0** elementos | **C2_OK** |
| 11 | `createComponent` + `comp->intf()->config_vb` con **1** elemento (`raw.sample-rate`) | **C2_OK** |

**Conclusión clave:** el plugin, llamado directamente con params construidos con sus propios
headers — tanto en la interfaz suelta (`createInterface`) como en la interfaz **del componente**
(`createComponent` → `comp->intf()`), que es la que usa el wrapper HIDL — procesa
`subscribed-indices` sin problema (vacío y con índices reales). El SIGSEGV aparece **solo** cuando
el param llega por el wrapper HIDL: el blob se parsea en `parseParamsBlob`
(`frameworks/av/media/codec2/hal/aidl/ParamTypes.cpp` → `::android::parseParamsBlob`), que
reconstruye el `C2Param` a partir del header serializado por el cliente A17; ese objeto
reconstruido es el que hace fallar al setter. La hipótesis "campo no registrado en el plugin" (3)
queda descartada: el param está registrado (0x60010814) y el setter funciona con objetos bien
construidos.

Siguiente paso lógico: reproducir el camino HIDL en proceso (enlazar `libcodec2_hidl@1.0` +
`android.hardware.media.c2@1.0`, envolver el store en `codec2::hidl::1.0::utils::ComponentStore` y
llamar su `config` con el blob serializado), o instrumentar `CompIntf::config` para volcar
tipo/tamaño/flexCount del param que llega. Eso confirma si el cliente A17 serializa el param con un
header distinto del que espera el prebuilt A16.

### 12.6 CAUSA RAÍZ DEFINITIVA — el setter del plugin con ≥2 índices

Reproducido en un binario propio, con y sin HIDL:

| Prueba | Caso | Resultado |
|---|---|---|
| 3, 4, 6–9 | `config_vb` directo, 0 o 1 elemento | OK |
| 10, 11 | `createComponent` + interfaz del componente, 0/1 elemento | OK |
| **16, 17** | **`config_vb` directo con 2 elementos** | **SIGSEGV** |
| 12, 18–20 | HIDL `IConfigurable::config` con 1 elemento | error (`st=0x80000000`), sin crash |
| 13 | HIDL con 0 elementos | OK |
| **14, 15** | **HIDL con 2 y 4 elementos** | **SIGSEGV** |

El stack del crash (idéntico al del servicio, ahora reproducible):

```
#00 C2InterfaceHelper::Field<unsigned int>::Field(shared_ptr<FieldHelper>, Index)  vndk-aidl
#01 C2InterfaceHelper::Param<C2GlobalParam<C2Tuning,...,2068>>::F<unsigned int const>(const unsigned int&)
#02 android::Setter<...>::NonStrictValuesWithNoDeps(bool, Param<...>&)   libcodec2_soft_dolby.so
#03 ParamBuilder<...>::withSetter<>(...)::lambda
#04 ParamHelper::Impl::trySet(...)                                       vndk-aidl
#05 C2InterfaceHelper::config(...)                                       vndk-aidl
```

El código de AOSP (`frameworks/av/media/codec2/components/base/include/SimpleC2Interface.h:213`):

```cpp
static C2R NonStrictValuesWithNoDeps(bool, C2InterfaceHelper::C2P<type> &me) {
    C2R res = C2R::Ok();
    for (size_t ix = 0; ix < me.v.flexCount(); ++ix) {
        res.plus(me.F(me.v.m.values[ix]).validatePossible(me.v.m.values[ix]));
    }
    return res;
}
```

y `C2InterfaceHelper::Param::F` (`vndk/include/util/C2InterfaceHelper.h:396`):

```cpp
template<typename S>
FieldType<S> F(S &field) {
    size_t offs = (uintptr_t)&field - (uintptr_t)&get();
    size_t baseOffs = GetBaseOffset(_mReflector, T::CORE_INDEX, offs - sizeof(C2Param));
    std::shared_ptr<FieldHelper> helper = _mHelper->findField(baseOffs, sizeof(...));
    return FieldType<S>(helper, ...);   // helper == null para values[1..]
}
```

El param registra dos campos (`m.values[0]` y `m.values`); `F(&values[0])` encuentra helper,
pero `F(&values[1])` calcula un offset que `findField` no resuelve → `helper == nullptr` → el
constructor de `Field` lee `[helper+8]` → SIGSEGV.

**Disparador real:** CCodec, al inicializar el decoder, envía `output.subscribed-indices` con
**varios** índices (sample-rate, channel-count, …) en un solo `config`. Cualquier reproducción con
este codec crashea el servicio Dolby. No es E-AC-3, ni el blob, ni HIDL.

**Opciones de arreglo:**

1. **Upstream:** el port debe reconstruirse con un `C2InterfaceHelper`/`SimpleC2Interface` donde
   `F()`/`findField` resuelva elementos de arrays flexibles (o el setter use el campo array). No se
   puede arreglar con configuración ni sustituyendo libs prebuilt.
2. **Workaround de ROM (frameworks/av):** en `CCodecConfig::subscribeToConfigUpdate`, enviar los
   índices **de uno en uno** (config con n=1) y tratar el fallo como no fatal. Evita el crash; se
   pierden actualizaciones dinámicas de formato (irrelevante para E-AC-3 48 kHz 5.1).
3. **Workaround más agresivo:** no suscribirse a cambios de configuración para este codec.

La opción 2 es la única que puede hacerse en el árbol sin los fuentes del port; requiere build de
`frameworks/av` + flash de system.

**Artefactos entregados (sin compilar):**
- `patches/0001-malmo-CCodecConfig-subscribe-one-at-a-time.patch` — workaround aplicado ya en
  `frameworks/av/media/codec2/sfplugin/CCodecConfig.cpp` (sustituye el config único por uno por
  índice **solo para componentes `c2.dolby.*`**; el resto de codecs mantiene el comportamiento
  estándar). No se compiló.
- `REPORT-UPSTREAM-DOLBY-C2.md` — reporte en inglés para swiitch-OFF-Lab/hardware_dolby con la
  causa raíz, el reproducer y las dos correcciones propuestas (rebuild contra AOSP actual, o
  backport de la reducción de arrays flexibles en `GetBaseOffset`).
- `device/motorola/malmo/dolby-diag/` — módulo del reproducer (buildable; ver §12.5).

### 12.7 Próxima sesión (plan)

1. **Compilar con el workaround:** `KERNEL_OSS=0 compilar-malmo.sh systemimage` (o `bacon` si se
   quiere el OTA completo). `frameworks/av` ya está parcheado; no requiere más cambios.
2. **Flashear system** y probar `Manchild_091619.m4a` con Twelve y PixelPlayer. Comprobar en logcat
   que ya no aparece el SIGSEGV de `C2InterfaceHelper::Field` y que el decoder llega a `PLAYING`.
3. **Si funciona:** dejarlo hasta que el port publique el rebuild. Si algo del resto del stack de
   media se resiente, revertir el parche (es el único cambio de `frameworks/av` atribuible a este
   trabajo; `FrameDecoder.cpp` ya estaba modificado antes).
4. **Upstream:** enviar `REPORT-UPSTREAM-DOLBY-C2.md` como issue/PR en
   `swiitch-OFF-Lab/hardware_dolby` (rama `moto-A17`).
5. **Cuando haya fix upstream:** revertir el parche de `CCodecConfig`, recompilar y repetir la
   prueba del E-AC-3.

*Fin del handoff.*
