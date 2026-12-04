# HANDOFF — TWRP malmo (Moto G85 5G) y descifrado FBE de /data

Documento de traspaso para otra IA. Fecha: 22-nov-2026. Todo en español.
Objetivo: que otra IA pueda continuar sin el historial de la conversación.

---

## 1. Resumen ejecutivo

- Dispositivo: **Motorola malmo** (Moto G85 5G), SoC **Qualcomm SM6375 "blair"**, A/B,
  partición de recovery de 128 MiB, cabecera boot v4, sin kernel en recovery (usa el de boot).
- ROM: **LineageOS 24.0 no oficial (base Android 17)**. Recovery: **TWRP 14.1** (base Android 14),
  producto `twrp_malmo`, proyecto en `~/Descargas/LineageOS-24.0-Unofficial-Malmo/twrp-malmo`.
- Objetivo: que TWRP descifre `/data` (FBE con metadata cifrada, `dm-default-key`,
  `aes-256-xts:wrappedkey_v0`, keystore2/KeyMint AIDL QTI).
- Estado: **TWRP arranca, adb/MTP funcionan, pero /data NO se descifra**. El fallo es
  `keystore2: Error::Km(r#INCOMPATIBLE_BLOCK_MODE)` → `read_key failed in mountFstab`.
- Hallazgo clave: **el blob de /metadata es válido** (en Android, el mismo probe da
  `getKeyCharacteristics: OK`); en TWRP el KeyMint devuelve `-8`. En frío el keymint carga el
  **TA 4.1**; si se monta el firmware del módem y se reinicia keymint en caliente, carga el
  **TA 5.3**. Aun con TA 5.3 el probe sigue dando `-8` → hay un **segundo bloqueo** en el
  contexto de la clave dentro del TA (app ID/ROT/SSD), no resuelto.
- Se han descartado: blob/appId, binder A14/A17, HIDL vs AIDL, UID/GID, dominio SELinux,
  props (sdk/API/boot_level/desede), ssgtzd/SSG, firmware QSEE/zap, orden de arranque,
  montaje ext4 del módem, montaje de /vendor, TA 4.1/5.3, keystore2 A14/A17.

---

## 2. Hardware / particiones (datos verificados en el teléfono)

- `metadata`: `/dev/block/sde9` (f2fs), contiene `/metadata/vold/metadata_encryption/key/` con
  `encrypted_key` (246 B), `keymaster_key_blob` (210 B), `secdiscardable` (16384 B), `version`="1".
- `userdata`: `/dev/block/sde28` (f2fs).
- `modem`: **ext4** (¡no vfat!), symlink `modem -> modem_b -> /dev/block/sdf14`.
  Montarlo en `/vendor/firmware_mnt` con **ext4** (con vfat da EINVAL).
- `persist`: ext4.
- Slot actual: `_b`.
- Bootloader: límite empírico del ramdisk de recovery **lz4 legacy ~19,6 MB** (20,4 MB ya no
  arranca). Por eso el proyecto parte la imagen en **ramdisk pequeño + erofs** en offset 32 MiB
  dentro de la partición de 128 MiB (ver `recovery-erofs/dividir_recovery.py`).
- Kernel cmdline incluye `firmware_class.path=/vendor/firmware_mnt/image`.

---

## 3. Stack software / el problema A14 vs A17

- TWRP 14.1 = userspace **A14**: `servicemanager`, `vold`, `libbinder`, `libbinder_ndk`,
  `keystore2` A14.
- ROM = **A17**: `keymint` AIDL V3 QTI, `keystore2` A17, `vold` A17.
- El AIDL `IServiceManager` de A17 insertó `getService2`/`checkService2` antes de `addService`,
  desplazando los códigos de transacción. Un `libbinder` A17 no puede registrar servicios contra
  el `servicemanager` A14 (el keymint QTI A17 falla en `addService`).
- Solución usada: arrancar el keymint/gatekeeper A17 con el **libbinder A14** + un stub
  `liba17compat.so` (no-op de `AIBinder_Class_setTransactionCodeToFunctionNameMap`) por
  `LD_PRELOAD`. Con eso el keymint AIDL QTI registra contra el servicemanager A14 y funciona.
- También se compiló un **libbinder A17 parcheado** (movido `getService2/checkService2` al final
  del AIDL) en `~/android/lineage`; el `keystore2` A17 registra con él, pero el TA sigue igual.
  ⚠ El árbol `~/android/lineage/frameworks/native` quedó **modificado**:
  `libs/binder/BackendUnifiedServiceManager.cpp` y `libs/binder/aidl/android/os/IServiceManager.aidl`.
  **Revertir con `git checkout` antes de compilar la ROM.**
- El keystore2 A17 es **AIDL-only por compilación**: con el keymint AIDL parado y HIDL keymaster
  4.0/4.1 declarado, sigue diciendo "Skipping keymaster compat, this system is AIDL only" y se
  queda esperando el AIDL. No se puede forzar el path HIDL.

---

## 4. Estructura del proyecto y flujo de compilación

### Rutas
- Proyecto: `~/Descargas/LineageOS-24.0-Unofficial-Malmo/twrp-malmo/`
- Fuente TWRP: `~/android/twrp/` (manifest mínimo twrp-14.1)
- Fuente Lineage (ROM/blobs/kernel): `~/android/lineage/`
- AERA 16.0 (alternativa): `~/android/AERA_16.0/` (manifest `aera-16.0`)
- Logs FBE: `~/Descargas/LineageOS-24.0-Unofficial-Malmo/logs-fbe/`

### `compilar-twrp.sh`
1. rsync de `device/motorola/malmo/` al árbol TWRP.
2. Aplica `parches/<ruta-repo>/*.patch` (solo si no están ya aplicados; tolera solapados).
3. `preparar-blobs.sh` (copia blobs de la ROM al device tree; **hace `rm -rf $ROOT/vendor`**, así
   que cualquier fichero nuevo en `vendor/` debe instalarse desde este script).
4. `m recoveryimage` (cgroup MemoryHigh).
5. Desempaqueta con `system/tools/mkbootimg/unpack_bootimg.py`, reempaqueta con
   `--os_version 17.0.0 --os_patch_level <parche ROM>`, añade AVB hash footer
   (`avbtool add_hash_footer --partition_size 134217728 --algorithm NONE`).
6. Con `TWRP_MALMO_EROFS=1` parte en ramdisk + erofs con
   `recovery-erofs/dividir_recovery.py` (offset 33554432, `--limite 19650000`,
   `--mantener system/bin/twrpdiag.sh` y, ahora, el firmware QSEE).
7. Salida: `out/twrp-malmo-AAAAMMDD-HHMM-erofs.img`.

### Parches existentes
- `parches/bootable/recovery/0001-twrp-14.1-arreglos-compilacion-FBE.patch` (compilación FBE).
- `0002-partitionmanager-zoned-device.patch`: pasa `""` como `zoned_device` y el fstab adicional
  como 7.º argumento. Sin él, vold lee `<keydir>/default/key` en vez de `<keydir>/key`.
- `0003-montar-persist-firmware-antes-descifrar.patch`: monta persist y firmware antes del
  metadata decrypt (idea de tucana).
- `parches/device/qcom/twrp-common/0001-qseecomd-ld-preload-a17compat.patch`: añade
  `LD_PRELOAD liba17compat.so` a qseecomd.
- `0002-prepdecrypt-esperar-firmware.patch`: prepdecrypt espera a `property:twrp.fw_mnt=1`.
- `parches/vendor/twrp/0001-kernel.mk-depmod-dentro-de-la-regla.patch`.

### Device tree (`device/motorola/malmo`)
- `BoardConfig.mk`: TW_INCLUDE_CRYPTO/FBE/metadata, fscrypt policy 2, RGBX_8888, prebuilt kernel,
  `TW_LOAD_VENDOR_MODULES` (charger/touch), `TW_EXCLUDE_DEFAULT_USB_INIT`, AVB, etc.
- `recovery/root/`:
  - `init.recovery.qcom.rc`: importa `/init.recovery.qcom_decrypt.rc`; `on fs` monta el módem
    **ext4** en `/vendor/firmware_mnt`, crea `/firmware` (symlink), chown/chmod de
    `/dev/dma_heap/qcom,*`, `/dev/qseecom`, `/dev/smcinvoke`; servicios keymint/gatekeeper AIDL
    (`user system`, `group system drmrpc`, `LD_PRELOAD liba17compat`, `seclabel`), qseecomd
    (twrp-common), ssgtzd, twrpdiag, usb_tardio.
  - `system/etc/recovery.fstab` + `twrp.flags`.
  - `system/bin/`: qseecomd, keymint AIDL QTI, gatekeeper AIDL QTI, blobs, `liba17compat.so`,
    `bootstrap/linker64 -> ../linker64`, `montar_extra.sh`, `twrpdiag.sh`, `usb_tardio.sh`.
  - `vendor/lib64/`: libs del keymint (libqtikeymint, libkeymasterdeviceutils, etc. — idénticas a
    las de la ROM), liba17compat, y (en la 1353) ssgtzd + libs QMI + A17 en `vendor/lib64/a17/`.
  - `vendor/firmware_mnt/image/` (en la 1353): TAs pequeños copiados del módem
    (`soter64.*`, `ic5.*`, `smplap64.*`, `eseservice.*`, `ancapp64.*`, 14 MB) + configs SSG.
  - `vendor/etc/ssg/{ta_config.json,tz_whitelist.json}` y `vendor/etc/gpfspath_oem_config.xml`.
- `prebuilt/kernel` (kernel de Lineage), `prebuilt/firmware_mnt/image` (TAs 14 MB),
  `prebuilt/etc/ssg/*`.

### `preparar-blobs.sh`
- Hace `rm -rf "$ROOT/vendor"` y reinstala: firmware touch, libs de qseecomd (dlopen:
  librpmb, libdrmtime, libtime_genoff, libGPreqcancel(_svc), libops, libqisl, libspl, libssd,
  libdrm, display.config-V7-ndk, common-V2-ndk), `liba17compat.so` (compilada con clang de
  Lineage), `vendor/etc/vintf` (device manifest v1.0 vacío + fragmentos), y (1353) TAs, SSG,
  ssgtzd y libs.
- Al final instala:
  `prebuilt/firmware_mnt/image/*` → `vendor/firmware_mnt/image/`,
  `prebuilt/etc/*` → `vendor/etc/`,
  `ssgtzd` + 24 libs QMI → `vendor/bin`, `vendor/lib64/`,
  A17 `libssl/libcrypto/libc++/libc++abi` → `vendor/lib64/a17/`,
  `libnetutils` → `system/lib64/`.

### `compilar-aera.sh`
- Compila AERA 16.0 (`lunch twrp_malmo-bp2a-eng`), usa el device tree adaptado en
  `aera-device/motorola/malmo` (Android 16, AERA flags `AERA_*`), reempaqueta y parte con el
  mismo `dividir_recovery.py`.
- La build AERA salió bien (`AERA-R1.0-Stable-Unofficial-malmo.img`), y se partió a
  `out/aera-malmo-erofs.img` (ramdisk 10,3 MB + erofs 51,6 MB, sha256
  `1cd1ba72a030e6b8c26231464d6aed590ba7d867e339f8995f6b189267daf3e3`).
- En AERA **adb/MTP no funcionaron** (el UDC `4e00000.dwc3` no aparecía; probablemente no carga
  los módulos del charger/vendor_dlkm). No se llegó a probar el descifrado en AERA.
- El árbol AERA (`aera-device`) está adaptado a AERA 16 (AndroidProducts, twrp_malmo.mk,
  device.mk, BoardConfig con AERA_*), pero **no tiene** los últimos arreglos (dma_heap, keymint
  system, TAs, SSG, ssgtzd, twrpdiag atómico).

---

## 5. Lo que SÍ funciona (verificado)

- TWRP arranca con la partición partida (ramdisk pequeño + erofs en offset 32 MiB).
- El overlay erofs monta `/system/bin`, `/system/lib64`, `/twres`, `/vendor/firmware`,
  `/vendor/lib`, `/vendor/lib64`.
- adb y MTP funcionan en TWRP (USB configfs, `usb_tardio.sh`).
- `/metadata` monta y `read_key` lee `.../metadata_encryption/key` (gracias al parche 0002).
- El keymint AIDL QTI registra contra el `servicemanager` A14 con el libbinder A14 +
  `liba17compat.so` (LD_PRELOAD), y el gatekeeper también.
- El probe `keymint_probe` en **Android** (adb root) da:
  `getKeyCharacteristics: OK`; `GCM begin: -9`; CBC/CTR/ECB: -8; `upgradeKey: OK` (0 bytes).
  → el blob y el appId del probe son correctos.
- `qseecomd` registra los listeners (RPMB, SSD, FS, GPFS, qisl, GPreqcancel) tras el arreglo de
  permisos de `/dev/dma_heap/qcom,*` (`chown system:system` + `chmod 0444`).
- El módem es **ext4**; montarlo en `/vendor/firmware_mnt` y **reiniciar keymint en caliente**
  hace que cargue **TA 5.3** (en frío carga 4.1).
- `ssgtzd` arranca con las libs A17 (se probó en caliente y luego integrado en la 1353).

---

## 6. Lo que falla (errores exactos)

En TWRP, al intentar montar /data:

```
recovery: Key exists, using: /metadata/vold/metadata_encryption/key
recovery: Retrieving key from keymaster
KeymasterUtils: TA API Major Version: 4      <-- en frío (4.1)
KeymasterUtils: TA API Minor Version: 1
keystore2:     2: Error::Km(r#INCOMPATIBLE_BLOCK_MODE)
recovery: decryptWithKeystoreKey failed
recovery: read_key failed in mountFstab
```

En caliente (tras montar el módem ext4 y reiniciar keymint):

```
KeymasterUtils: TA API Major Version: 5      <-- 5.3
KeymasterUtils: TA API Minor Version: 3
/system/bin/keymint_probe:
  getKeyCharacteristics: -8
  GCM/32 begin: -8 ; CBC/2: -8 ; CTR/3: -8 ; ECB/1: -8
  upgradeKey: OK ; upgraded=0 bytes
```

Es decir: **con TA 5.3 también falla** el probe (`-8`). El `-8` no es solo la versión del TA.

---

## 7. Hipótesis evaluadas y descartadas (con evidencia)

1. **Blob/appId incorrectos**: el probe con el prefijo `"Android secdiscardable SHA512"`
   rellenado a `SHA512_CBLOCK=128` + `secdiscardable` da **OK en Android** (`getKeyCharacteristics`),
   así que el appId es correcto. (Antes daba -33 por no rellenar el prefijo.)
2. **Binder A14 vs A17**: se probó A14 libbinder + stub (funciona el registro), y un A17 libbinder
   parcheado (el keystore2 A17 registra); el keymint TA sigue igual.
3. **HIDL vs AIDL**: se probó keymaster HIDL 4.0/4.1 (servicio `android.hardware.keymaster@4.0-service-qti`
   registrado con hwservicemanager + fragmento VINTF). El keystore2 A17 dice "AIDL only" y lo
   ignora; el probe HIDL 4.0 `begin` también da -8.
4. **keystore2 A14 vs A17**: ambos fallan en `createOperation` con el mismo -8; el A17 es AIDL-only.
5. **UID/GID**: keymint/gatekeeper pasaron de `root:root` a `system:system,drmrpc`; sin cambio
   (comprobado `/proc/<pid>/status`: Uid 1000, Groups 1026).
6. **Dominio SELinux**: se intentó `hal_keymint` (no existe como dominio en la política de
   recovery de TWRP; duplicado en la vendor -> fallo de build). Se probó `u:r:shell:s0` (válido)
   para el servicio; sin cambio.
7. **Props**: `keystore.boot_level=1000000000`, `ro.hardware.keystore_desede=true`,
   `ro.product.first_api_level=35`, `ro.board.first_api_level=34`, `ro.board.api_level=202604`,
   `ro.vendor.api_level=202404`, `ro.build.version.sdk=37` (resetprop + reinicio keymint): sin
   cambio. Las props `ro.board.platform=blair`, `ro.hardware=qcom`, `ro.product.board=malmo` ya
   coinciden con Android.
8. **ssgtzd/SSG**: `ssgtzd` arranca (con libs A17); en la 1353 se añadieron los configs
   `vendor/etc/ssg/ta_config.json`, `tz_whitelist.json` y `gpfspath_oem_config.xml`; el probe
   sigue -8.
9. **Firmware QSEE/ZAP** (`a630_sqe.fw`, `gen6_3_25_0_zap.*`): se metieron en la erofs y en el
   ramdisk; el TA en frío sigue 4.1.
10. **Montaje ext4 del módem**: en caliente da TA 5.3; en frío (montaje en `on fs`, gate
    `twrp.fw_mnt`, restart en los triggers) sigue 4.1.
11. **TAs del módem en el recovery** (estilo spring): se copiaron `soter64`, `ic5`, `smplap64`,
    `eseservice`, `ancapp64` (14 MB) a `vendor/firmware_mnt/image` y se añadió
    `vendor/firmware_mnt` al `MOVER` del splitter (a la erofs). En frío sigue TA 4.1.
    (`secauth` del repo spring **no existe** en el módem de malmo.)
12. **Mount de /vendor**: no es necesario; las libs del keymint están en el ramdisk.
13. **Versión de TA**: 4.1 en frío, 5.3 en caliente; con 5.3 el probe sigue -8.

---

## 8. Repositorios revisados (para no repetir)

- `LIECOTI/tucana-orangefox` (fox_12.1, Android 12): parche de UI + montar persist/firmware;
  no aplica (ya se probó; el persist no cambia nada). El rewrite by-name no hace falta en malmo.
- `AERA-Recovery` (AERA 16.0, Android 16): el proyecto alternativo. Build OK; su `system/vold`
  A16 es más cercano al de la ROM. Se adaptó el device tree (`compilar-aera.sh`,
  `aera-device/`). En AERA adb/MTP fallaron (UDC no aparece; probable falta cargar los módulos
  del charger/vendor_dlkm). No se probó el descifrado.
- `crabcakes97/moto_G_Play_2026_TWRP` (mt6835, MediaTek + Trustonic): **no aplica**.
- `chkndrp/device_xiaomi_spring-recovery` (Xiaomi spring, **blair SM6375**, OFox 14.1): el más
  cercano. Su truco: llevar el firmware del módem en `vendor/firmware_mnt/image` dentro del
  recovery + `ssgtzd` + configs SSG + arrancar qseecomd con `twrp.firmware.mounted` y
  ssgtzd/keymint con `vendor.sys.listeners.registered`. Se copió el enfoque (1353); no arregló
  el -8. Su TA de keymaster es `secauth`, que malmo no tiene.
- `MondayNitro/android_device_motorola_fogos-twrp` (Moto G34, holi SM6375, TWRP 12.1):
  usa **keymaster HIDL 4.1** + gatekeeper 1.0 y su blob es compatible con 4.1. No aplica a un
  blob 5.3 (A17). Su `mount_vendor.sh` (montar /vendor a mano) es solo para ese stack HIDL.

---

## 9. Estado actual del teléfono / imágenes

- Última imagen flasheada: **`twrp-malmo-20261122-1353-erofs.img`**
  sha256 `e6d0f719053dcc7c04ff21238493482b76e638e3f65334c1820da2d51adb84d2`
  (spring-style: TAs en `vendor/firmware_mnt/image`, configs SSG, ssgtzd, keymint en dominio
  `shell`, módem ext4 en on fs, gate `twrp.fw_mnt`).
  Resultado en frío: TA 4.1, `/data` NO monta (`INCOMPATIBLE_BLOCK_MODE`).
- Imágenes anteriores en `out/`:
  - `twrp-malmo-20261122-0931-erofs.img` sha256 `526d83ba...7673f6` (endurecimiento
    persist/firmware; **la que arrancaba bien**).
  - 0218 (la base que arrancaba; usada en los análisis), 1110, 1240, 1252, 1257, 1305 (ext4),
    1318 (shell), 1325, 1329 (gate), 1333 (restart), 1339 (installclean), 1353.
- Flashear en los dos slots:
  `fastboot flash recovery_a out/<img>` y `fastboot flash recovery_b out/<img>`;
  `fastboot reboot recovery` (funciona en malmo; `adb reboot recovery` a veces arranca Android).
- Diagnóstico: `diagnostico-fbe.sh` (modos android|lineage|twrp|comparar; guarda en `logs-fbe/`).
- `twrpdiag.sh` en el ramdisk escribe en `/metadata/twrpdiag/arranque-N/` (dmesg, recovery.log,
  props, ps, logcat, mounts). Ahora escribe con `.tmp` + `mv` (atómico).
- `/metadata/recovery-erofs/arranque-N/` lo escribe `montar_extra.sh` (log del montaje del erofs).
- Probe: `~/android/twrp/out/target/product/malmo/system/bin/keymint_probe` (A14). ⚠ Su
  `upgradeKey` escribe `keymaster_key_blob_upgraded` en `/metadata` si tiene éxito; **no
  ejecutarlo con /metadata rw** o quitar esa escritura del fuente
  (`~/android/twrp/device/motorola/malmo/keymint_probe.cpp`, que se borra con el rsync de la
  build; recrearlo si hace falta).

---

## 10. Qué probar a continuación (para la siguiente IA)

Prioridad alta (no repetir lo descartado):

1. **Identificar el TA exacto que carga el keymint QTI**: el `libqtikeymint.so` no expone el
   nombre en `strings`; el `qseecom_load_app` no lo loguea para keymaster. Buscar el nombre en
   el binario (`strings -el`, `libkeymasterdeviceutils.so`, el `.so` del HAL), o en el código
   QTI (KeymasterDevice/TA name). Con el nombre, copiar **solo ese TA** (y sus `.b0x`/`.mdt`) a
   `vendor/firmware_mnt/image/` y comprobar que en frío el keymint carga 5.3.
   Los TAs pequeños del módem (soter64/ic5/smplap64/eseservice/ancapp64) no bastaron.
2. **Root of Trust (ROT)**: el HAL QTI llama a `SetRot`/`LegacySetRot` con el ROT. Comparar en
   Android y TWRP los valores que lee (vbmeta digest, verifiedbootstate, device_state, os
   version/patch, vendor patch, boot level). En los bootconfigs no aparece
   `androidboot.vbmeta.digest` en ninguno, pero el HAL puede obtenerlo de otra fuente. Ver si el
   TA liga la clave al ROT (generar una clave con attestation en Android y en TWRP y comparar
   el RootOfTrust del certificado es la prueba propuesta en la revisión).
3. **Contexto de la clave en el TA (app ID/SSD)**: el blob lo creó el keymint de Android. Probar
   a **usar el keystore2/keymint A17 de la ROM en TWRP** (ya se hizo con el libbinder parcheado;
   el TA seguía 4.1/-8). Probar con el **keystore2 A17 + el TA 5.3 + el firmware** en frío.
4. **AERA 16**: arreglar adb/MTP (UDC `4e00000.dwc3`: cargar los módulos del charger de
   vendor_dlkm antes de `usb_tardio`, o montar vendor_dlkm en el rc) y probar el descifrado con
   su `system/vold`/`keystore2` A16. Es la vía con más posibilidades si el problema es la
   diferencia A14/A17 del vold/keystore2.
5. **Usar el recovery de Lineage (A17)** como referencia si existe y descifra: comprobar en el
   log si el keymint AIDL de la ROM funciona en *su* recovery (el `init.recovery.qcom_decrypt`
   de lineage). Si descifra, comparar su rc/keys/orden exactos.

Cosas a evitar:
- No reiniciar keymint/keystore2 en caliente para "probar" el TA: el TA se configura una vez por
  arranque; un resultado en caliente no demuestra el comportamiento en frío.
- No dejar el probe con `upgradeKey` escribiendo en `/metadata`.
- No compilar la ROM de Lineage con el árbol `frameworks/native` parcheado.
- El security patch de TWRP (17.0.0 / 2026-11) no debe ser mayor que el de la ROM (usar el de la
  build de Lineage; `compilar-twrp.sh` ya lo lee).

---

## 11. Comandos útiles

```bash
# Compilar TWRP (con erofs)
cd ~/Descargas/LineageOS-24.0-Unofficial-Malmo/twrp-malmo
TWRP_MALMO_EROFS=1 ./compilar-twrp.sh

# Compilar AERA 16 (si se decide)
./compilar-aera.sh          # o ./compilar-aera.sh sync

# Flashear
fastboot flash recovery_a out/<img>
fastboot flash recovery_b out/<img>
fastboot reboot recovery

# Diagnóstico FBE (desde el proyecto)
./diagnostico-fbe.sh twrp     # o android / lineage / comparar

# Logs
adb shell 'dmesg | grep -iE "qsee|keymaster|keymint|dma_heap|firmware"'
adb shell 'logcat -d -b all | grep -iE "TA API|read_key|decryptWith|INCOMPATIBLE"'
adb shell 'cat /proc/mounts | grep -E "firmware_mnt|/data|/metadata"'
adb shell 'cat /proc/$(pidof android.hardware.security.keymint-service-qti)/attr/current'
adb shell 'grep -E "Uid|Gid|Groups" /proc/$(pidof android.hardware.security.keymint-service-qti)/status'
adb shell 'ls -la /vendor/firmware_mnt/image | head'
```

---

## 12. Referencias

- AOSP KeyMint AIDL: `hardware/interfaces/security/keymint/aidl/`
- AOSP keystore2: `system/security/keystore2` (buscar `upgrade_keyblob_if_required_with`,
  `is_aidl_only`, `shared_secret_negotiation`)
- AOSP vold: `system/vold` (`KeyStorage.cpp`, `Keystore.cpp`; el fork TWRP tiene el parche
  `/tmp/keymaster_key_blob/` y `createOperation(..., false, ...)`)
- Repos revisados (sección 8).
- Documentos del proyecto: `CAMBIOS-TWRP-20261122.txt`, `REVISION-FBE-20261122.txt`,
  `logs-fbe/comparacion-20261122-1024.txt`, `logs-fbe/twrp-20261122-1024/`,
  `logs-fbe/twrp-props-arranque9/`.
- Imágenes: `out/` del proyecto.

---

## 13. Conclusión para el siguiente

El problema no está demostrado que sea el blob (en Android funciona). Los dos bloqueos reales
son:
(a) en frío el keymint carga el **TA 4.1** (no el 5.3) porque el TA se carga antes de que el
    firmware del módem esté disponible/resuelto; el hot restart lo arregla, pero el arranque no;
(b) incluso con TA 5.3 el probe/keys da **-8**, lo que apunta al **contexto de la clave en el TA**
    (ROT/app ID/SSD) o a una diferencia del propio keymint/keystore2 de Android (A17).

La vía más prometedora que queda es **AERA 16** (userspace A16 más cercano al de la ROM) con el
firmware del módem disponible y, si hace falta, el stack de keystore2/vold A16. La alternativa
es obtener de Motorola/Qualcomm el nombre/versión exactos del TA de KeyMint de malmo y forzar
su carga desde el ramdisk antes de que arranque el HAL.
