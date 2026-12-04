# TWRP for Motorola malmo (Moto G85 5G) — final documentation

Unofficial TWRP 14.1 recovery for the **Motorola malmo** (Moto G85 5G, Qualcomm SM6375
"blair"), built on LineageOS 24.0 (Android 17 base). The recovery **decrypts and mounts
`/data` completely**: the metadata-encrypted partition and the user-0 CE (with the lock
pattern), so `/data/media` and `/data/user/0` are readable and supports adb, MTP, backups and the usual TWRP
features. This document is the final, self-contained reference: status, root cause, fix,
verification, build instructions and diagnostics.

---

## 1. Status / deliverables

- Working image: **`twrp-malmo-20261122-1741-erofs.img`**
  sha256 `c5333a4b78fef2fa27bb5cec03ad0679e9fc1e166413f13b3dc577b2dae409a7`
- Vibración (AW86927) arreglada: imagen **`twrp-malmo-haptics-erofs.img`**
  sha256 `df98db3bfad5e46206e312a208dd9223da8a66d6fe5e264323ce8e37c9220044`
  (ramdisk del build 2028 + `haptic_ram.bin`, `haptics_warmup.sh` y el servicio de init; se
  repackeó a mano porque el build completo se quedó sin memoria en soong bootstrap). La
  mecánica se verificó en el dispositivo: `insmod` del módulo, firmware en `/vendor/firmware`,
  `ram_update` y `duration/activate` reproducen (`ram loop mode` en dmesg).
- The image is split to fit the malmo recovery partition: a small lz4-legacy ramdisk plus an
  **erofs** image at offset 32 MiB inside the 128 MiB recovery partition
  (bootloader limit for the legacy lz4 ramdisk is ~19.6 MB).
- Verified on the device: `/data` mounts decrypted (`/dev/block/dm-13`, f2fs rw,
  `/data/media/0` readable), the old `/metadata` key blob returns
  `getKeyCharacteristics: OK`, and new `ROLLBACK_RESISTANCE` keys complete a full AES-GCM
  encrypt/decrypt cycle.
- Detailed investigation history: `HANDOFF-IA-MALMO-EN.md` (sections 1–17).
- Probes, scripts, logs and captured outputs: `diagnostico/` and `logs-fbe/`.

## 2. Quick start (flash and verify)

```bash
# from the project root
fastboot flash recovery_a out/twrp-malmo-20261122-1741-erofs.img
fastboot flash recovery_b out/twrp-malmo-20261122-1741-erofs.img
fastboot reboot recovery
```

Both slots must be flashed on malmo (the bootloader may boot either one).

Verify from the PC:

```bash
adb shell 'cat /proc/mounts | grep " /data "; ls /data/media/0 | head'
# expected: /dev/block/dm-13 /data f2fs rw ... and the user's files

adb shell 'ls -la /dev/0:0:0:49476'
# expected: crw-rw---- ... system system ... /dev/0:0:0:49476
```

If `/data` does not mount, read `/tmp/recovery.log` and the TWRP log in
`/metadata/twrpdiag/`, and check that `qseecomd` and the keymint service are running:

```bash
adb shell 'getprop init.svc.qseecomd; getprop init.svc.vendor.keymint-qti-twrp'
adb shell 'logcat -d -b all | grep -iE "rpmb_ufs|read_key|INCOMPATIBLE"'
```

## 3. Root cause and fix

The metadata-encryption key stored in `/metadata/vold/metadata_encryption/key/` is a
KeyMint/QTI key blob (210 bytes) created by Android's vold. Its characteristics include
`ROLLBACK_RESISTANCE=true` and it is bound to the vold application id (SHA-512 of the
`secdiscardable` file with the `Android secdiscardable SHA512` prefix, padded to
`SHA512_CBLOCK`).

To use such a key, the TEE keymaster TA needs the **RPMB backend**. In TWRP the chain was
broken at the first userspace step:

1. `qseecomd` loads its `librpmb` helper; for UFS RPMB it opens the **UFS BSG** character
   device, e.g. `/dev/0:0:0:49476`.
2. TWRP's devtmpfs creates that node as `root:root 0600`. `qseecomd` runs as uid 1000
   (`system`) and gets **EACCES** — visible as
   `rpmb_ufs: Unable to open /dev/0:0:0:49476 (error no: 13)`.
3. Without RPMB the TA answers `ROLLBACK_RESISTANCE_UNAVAILABLE` (`-67`) for new RB keys, and
   `-8` (`INCOMPATIBLE_BLOCK_MODE`, a generic error) for the old RB blob, so vold's
   `read_key` fails and `/data` stays unmounted.

Android's `ueventd` creates the BSG nodes accessible to its `qseecomd`; TWRP's devtmpfs does
not. The fix is to apply the same ownership and mode in the recovery init, **before**
`qseecomd` starts.

In `device/motorola/malmo/recovery/root/init.recovery.qcom.rc`, inside `on fs` (together with
the existing `/dev/qseecom`, `/dev/smcinvoke` and `/dev/dma_heap/qcom,*` fixes):

```rc
    # UFS BSG (RPMB transport)
    chown system system /dev/0:0:0:49456
    chmod 0660 /dev/0:0:0:49456
    chown system system /dev/0:0:0:49476
    chmod 0660 /dev/0:0:0:49476
    chown system system /dev/0:0:0:49488
    chmod 0660 /dev/0:0:0:49488
```

`49476` is the node used for RPMB in this platform; the other two UFS BSG nodes are handled
too for safety. The `on fs` action runs after the block-device `wait` and before the
crypto/keymint services, so the permissions are in place when `qseecomd` starts.

### The user-0 CE (gatekeeper HIDL 1.0)

The metadata fix above mounts `/data`, but the **user-0 CE** (app data) still failed: TWRP's A14
vold verifies the lock pattern through the **HIDL gatekeeper 1.0**
(`android.hardware.gatekeeper@1.0::IGatekeeper/default`), while the A17 ROM ships only the
**AIDL** gatekeeper (used by keystore2). The recovery log said `failed to get gatekeeper
service`.

Fix (blobs from the fogos TWRP 12.1 tree, same holi/SM6375 platform, stored in
`prebuilt/fogos-gk/`):

- `android.hardware.gatekeeper@1.0-service-qti` (service) and
  `android.hardware.gatekeeper@1.0-impl-qti.so` (impl) — the QTI HIDL gatekeeper uses the same
  TEE gatekeeper TA as the AIDL service, so the enrolled pattern verifies;
- the A12 QTI libs `libkeymasterdeviceutils.so` and `libqcbor.so`, installed to
  `/vendor/lib64/fogos/` (the service runs with
  `LD_LIBRARY_PATH=/vendor/lib64/fogos:/vendor/lib64/hw:/vendor/lib64:/system/lib64`);
- the A14 `hwservicemanager` binary (from the build's `system_ext/bin/`) at
  `/system/bin/hwservicemanager`;
- a HIDL VINTF fragment `android.hardware.gatekeeper@1.0-service-qti.xml`;
- in `init.recovery.qcom.rc`: `service hwservicemanager` and `service gatekeeper-1-0-qti`,
  started at `on property:crypto.ready=1` and
  `on property:vendor.sys.listeners.registered=true`.

With the lock pattern entered on the TWRP "Decrypt" screen the weaver verifies it and the CE
decrypts: `Data successfully decrypted`, `/data/user/0` readable.

### Vibración (AW86927)

El motor de malmo no es el `qpnp-vibrator-ldo` del PM7250B (ese nodo está `disabled`), sino un
**Awinic AW86927** en `i2c-1` (`haptic_hv_tmp@5A`, `compatible = "awinic,haptic_hv"`, GPIO 88/89),
con el driver `aw_haptic_hv_v1_5.ko` de `vendor_dlkm`. El driver registra una clase LED estándar:
`/sys/class/leds/vibrator/{duration,activate}`.

Síntoma: en TWRP no vibraba nada y `recovery.log` repetía
`Cannot find file /sys/class/timed_output/vibrator/enable`; `/sys/class/leds/` solo tenía `mmc1::`
y `lsmod` no listaba `aw_haptic_hv_v1_5`.

Causa: el ramdisk no cargaba el módulo (`TW_LOAD_VENDOR_MODULES` no lo incluía) y tampoco llevaba
`/vendor/firmware/haptic_ram.bin`; TWRP caía en la última rama de `vibrate()` (timed_output), que no
existe en este kernel. Además `USE_QTI_AIDL_HAPTICS := true` era un nombre de variable equivocado
(la correcta es `TW_SUPPORT_INPUT_AIDL_HAPTICS`), así que no se compilaba; y aunque se compilara, esa
rama no cae a sysfs y en recovery no hay servicio AIDL de vibrator.

Fix:
- `aw_haptic_hv_v1_5.ko` en `TW_LOAD_VENDOR_MODULES`;
- `preparar-blobs.sh` copia `haptic_ram.bin` de la ROM a `/vendor/firmware/`;
- se quita la variable equivocada (se usa la rama LED de TWRP);
- `haptics_warmup.sh` + `service twrp-haptics-warmup` en `init.recovery.qcom.rc`, arrancado con
  `on property:twrp.modules.loaded=true`: el driver tarda ~8 s tras el probe en subir el firmware
  RAM, y hasta entonces `activate` responde `ram init failed, not allow to play!`. El script espera
  a `/sys/class/leds/vibrator/ram_update` y escribe `1` para forzar la carga.

Verificación en el dispositivo (TWRP, root): tras `insmod` manual y con el firmware en
`/vendor/firmware`, `echo 80 > duration; echo 1 > activate` produce en `dmesg`
`aw8692x_play_mode: enter ram loop mode` y `aw8692x_play_go: enter, flag = 1`; sin el firmware el
mismo par da `activate_store: ram init failed, not allow to play!`.

## 4. Verification evidence

Cold boot of the 1700 image (all from the project's logs):

- `/dev/0:0:0:49476` → `system:system 0660`.
- `/data` mounted: `/dev/block/dm-13 /data f2fs rw,...`; `/data/media/0` lists the user's
  files.
- `keymint_newkey_probe` (v3) in TWRP, cold:
  - old `/metadata` blob (210 B): `getKeyCharacteristics: OK` (with the vold app id; without
    it `-33`, as expected for an app-id-bound blob);
  - `base` (194 B), `rb` (200 B), `ebo` (200 B) and `rb_ebo` (206 B) variants: `generateKey`,
    `getKeyCharacteristics`, encrypt and decrypt **all OK**;
  - no `rpmb_ufs: EACCES` lines.
- User-0 CE: `Data successfully decrypted` (recovery.log); `/data/user/0` lists the packages;
  gatekeeper log: `Registration complete for android.hardware.gatekeeper@1.0::IGatekeeper/default`.
- Full outputs: `diagnostico/v3/newkey4-twrp-cold.txt`, `newkey3-*.txt`, `cross-*.txt`,
  and `logs-fbe/checarrpmb-twrp-*` / `checarrpmb-android-*`.

## 5. Build from source

### Prerequisites

- TWRP 14.1 source tree (minimal manifest) at `~/android/twrp`.
- LineageOS 24.0 tree for the ROM blobs and the kernel at `~/android/lineage`.
- The project tree `twrp-malmo/` (this repository) with:
  - `device/motorola/malmo/` — the device tree;
  - `parches/` — patches applied to the TWRP/Lineage sources;
  - `prebuilt/` — kernel, firmware/TA files, SSG configs;
  - `recovery-erofs/dividir_recovery.py` — the image splitter.

### Build

```bash
cd twrp-malmo
TWRP_MALMO_EROFS=1 ./compilar-twrp.sh
```

The script:

1. rsyncs `device/motorola/malmo/` into `~/android/twrp/device/motorola/malmo/`;
2. applies `parches/<repo>/*.patch` (only if not already applied);
3. runs `preparar-blobs.sh`, which copies the ROM blobs into the device tree (note: it does
   `rm -rf "$ROOT/vendor"`, so any new vendor file must be installed there);
4. runs `m recoveryimage`;
5. unpacks the image, repacks it with `--os_version 17.0.0` and the ROM's `os_patch_level`,
   and adds an AVB hash footer;
6. splits it into a small ramdisk + erofs at offset 32 MiB with
   `recovery-erofs/dividir_recovery.py` (limit 19650000 bytes for the ramdisk; keeps
   `system/bin/twrpdiag.sh` and the QSEE firmware in the erofs).

Output: `out/twrp-malmo-YYYYMMDD-HHMM-erofs.img`.

### Gatekeeper HIDL 1.0 (CE)

`prebuilt/fogos-gk/` holds the blobs; `preparar-blobs.sh` installs the impl to
`vendor/lib64/hw/`, the A12 libs to `vendor/lib64/fogos/` and writes the HIDL VINTF fragment.
The service binary and `hwservicemanager` live in the device tree's
`recovery/root/system/bin/`. The two services are defined in `init.recovery.qcom.rc`.

### Patches (in `parches/`)

- `bootable/recovery/0001-twrp-14.1-arreglos-compilacion-FBE.patch` — FBE build fixes.
- `bootable/recovery/0002-partitionmanager-zoned-device.patch` — passes an empty zoned device
  and the additional fstab correctly (otherwise vold looks for `<keydir>/default/key`).
- `bootable/recovery/0003-montar-persist-firmware-antes-descifrar.patch` — mounts persist and
  firmware before metadata decryption.
- `device/qcom/twrp-common/0001-qseecomd-ld-preload-a17compat.patch` — qseecomd preloads
  `liba17compat.so`.
- `device/qcom/twrp-common/0002-prepdecrypt-esperar-firmware.patch` — prepdecrypt waits for
  `twrp.fw_mnt=1`.
- `vendor/twrp/0001-kernel.mk-depmod-dentro-de-la-regla.patch`.

## 6. Device tree layout (relevant files)

```
device/motorola/malmo/
├── BoardConfig.mk                  # TW_INCLUDE_CRYPTO/FBE/metadata, fscrypt policy 2, AVB
├── device.mk, twrp_malmo.mk
├── recovery/root/
│   ├── init.recovery.qcom.rc      # on fs mounts, /dev fixes (dma_heap, qseecom, BSG), services
│   ├── system/etc/recovery.fstab
│   ├── system/etc/twrp.flags
│   ├── system/bin/                # qseecomd, QTI keymint/gatekeeper AIDL, blobs,
│   │                              # android.hardware.gatekeeper@1.0-service-qti + hwservicemanager,
│   │                              # liba17compat.so, bootstrap/linker64 symlink,
│   │                              # montar_extra.sh, twrpdiag.sh, usb_tardio.sh,
│   │                              # haptics_warmup.sh (fuerza el firmware del AW86927)
│   └── vendor/lib64/              # keymint libs (same as the ROM), A17 compat libs
├── prebuilt/
│   ├── kernel                     # Lineage kernel (recovery uses the boot kernel)
│   ├── fogos-gk/                  # gatekeeper HIDL 1.0 service/impl + A12 QTI libs
│   ├── firmware_mnt/image/        # TAs (soter64, ic5, smplap64, ...)
│   └── etc/ssg/                   # ta_config.json, tz_whitelist.json
└── keymint_probe.cpp, keymint_newkey_probe.cpp, Android.bp (diagnostic cc_binary modules)
```

Important init details:

- `on fs` mounts the modem partition **as ext4** at `/vendor/firmware_mnt` (the modem is not
  vfat on malmo), creates the `/firmware` symlink, sets `twrp.fw_mnt=1` and applies the
  `/dev` permission fixes.
- The keymint AIDL service runs with `user system`, `group system drmrpc`,
  `setenv LD_PRELOAD /vendor/lib64/liba17compat.so` and `seclabel u:r:shell:s0`; it registers
  against the A14 servicemanager with the A14 libbinder.
- The keymint/gatekeeper are restarted by the qseecomd listener triggers; `ssgtzd` (QTI Secure
  Storage Gateway) is started with the SSG configs.
- The UFS BSG permissions are set in `on fs` (the fix described in section 3).
- Haptics: `aw_haptic_hv_v1_5.ko` is loaded by TWRP (`TW_LOAD_VENDOR_MODULES`); when
  `twrp.modules.loaded=true`, `twrp-haptics-warmup` writes `ram_update` so the AW86927 RAM firmware
  is ready before the first touch (otherwise the driver waits ~8 s after probe).

## 7. Diagnostics and tools

- `keymint_probe` (characteristics): prints `getKeyCharacteristics` and the OS version/patch
  tags of the `/metadata` blob. Build: `m keymint_probe` in `~/android/twrp`.
- `keymint_newkey_probe` v3 (modes): no-args dumps the old blob (read-only) and runs the
  `base`/`rb`/`ebo`/`rb_ebo` variants (generate, characteristics, AES-GCM cycle, delete);
  `export DIR`, `import DIR`, `delete DIR` implement the cross-environment key tests. Build:
  `m keymint_newkey_probe`.
- On Android the probes need the A14 `android.hardware.security.keymint-V3-ndk.so` pushed to
  `/data/local/tmp` and `LD_LIBRARY_PATH=/data/local/tmp`; in TWRP the lib is in
  `/system/lib64`.
- `checar-fbe-123.sh` — props/versions/QSEE/ROT collection (android and twrp modes).
- `checar-rpmb.sh` — RPMB comparison: `s_fds_procesos.txt` (qseecomd FDs), `s_dev_nodos.txt`,
  `s_modulos.txt`, `s_dmesg_*`, `s_probe.txt`. It was the script that found the EACCES.
- `twrpdiag.sh` (in the ramdisk) writes `/metadata/twrpdiag/arranque-N/` (dmesg, recovery.log,
  props, ps, logcat, mounts) atomically.
- `diagnostico-fbe.sh` — host-side capture (android/lineage/twrp/comparar modes) into
  `logs-fbe/`.

Note: both `checar-*.sh` scripts use `adb wait-for-device`, which blocks when the device is in
the `recovery` state; the copies in this project replace it with an
`adb devices | grep -qE "(device|recovery)$"` check.

## 8. Investigation summary (what was ruled out)

The root cause was found only after ruling out, with device evidence:

- **Blob/app id**: the old blob is app-id-bound and valid; without the app id it returns
  `-33`, with it OK on Android.
- **A14 vs A17 binder**: A14 libbinder + `liba17compat.so` stub is used; a patched A17
  libbinder was also built. Registration works either way.
- **HIDL vs AIDL**: the A17 keystore2 is compile-time AIDL-only; HIDL keymaster 4.0/4.1 is
  ignored.
- **osVersion/patch levels**: new keys generated in TWRP carry exactly the same
  `OS_VERSION 170000`, `OS_PATCHLEVEL 202611`, `VENDOR_PATCHLEVEL 20260901`,
  `BOOT_PATCHLEVEL 202611` as the old blob, so these are not the differentiator (and hot
  `resetprop`/TA 5.3 tests did not change the failure).
- **TA version**: cold TA 4.1, hot TA 5.3; the same -8 with 5.3.
- **SELinux**: permissive; the service domains (`shell`, `recovery`) did not change the result.
- **Props**: `keystore.boot_level`, sdk, first_api_level, desede — no change.
- **ROT/attestation**: `getRootOfTrustChallenge` returns `-100 UNIMPLEMENTED` and attestation
  returns `-74 ATTESTATION_KEYS_NOT_PROVISIONED` in both Android and TWRP; `ro.boot.vbmeta.digest`
  is empty in both. The ROT cannot be measured on this unit.
- **AVB**: signing the recovery with SHA256_RSA2048 leaves `verifiedbootstate=orange` and no
  vbmeta digest props; not the fix.
- **Firmware/TAs**: shipping modem TAs (`soter64`, `ic5`, `smplap64`, ...), SSG configs and
  `ssgtzd` did not enable rollback resistance.
- **RPMB services**: `qseecomd`'s RPMB and SSD listeners start, but the actual transport was
  blocked by the BSG node permissions (EACCES) — the real cause.

## 9. Cautions / open items

- `/metadata` holds the encryption key; never write to it from a diagnostic. The earlier probe
  had an `upgradeKey` call that wrote `keymaster_key_blob_upgraded`; the v3 probes are
  read-only for the old blob.
- The Lineage tree at `~/android/lineage/frameworks/native` was modified during the binder
  experiments (`BackendUnifiedServiceManager.cpp`, `IServiceManager.aidl`). Revert with
  `git checkout` before building the ROM.
- The keymaster TA and firmware: the HAL loads `keymaster64` from
  `/vendor/firmware_mnt/image` when present, otherwise the TA from the `keymaster` partition.
  The malmo modem image has no `keymaster64`; this is fine with the current fix.
- Attestation keys are not provisioned on this unit (`-74`), so attestation-based features
  will not work.
- The user-0 CE is decrypted too: the A14 vold's HIDL gatekeeper 1.0 service is provided by the
  fogos blobs (see §3.1); with the lock pattern entered on the TWRP "Decrypt" screen, the weaver
  verifies the credential and `/data/user/0` is readable (`Data successfully decrypted`).
- External SD: the card was **adopted** by the stock Android (p1 = 8 MiB meta partition, p2 =
  the encrypted private volume). The `/data/system/storage.xml` that mapped it no longer exists
  (it lived in the stock /data), so neither Android nor TWRP can mount the old adopted data.
  TWRP now lists it as "Micro SDcard" (`/external_sd`, `/dev/block/mmcblk1p2`); mount fails
  (`Can't probe`), but Wipe -> "Micro SDcard" -> Change File System -> exfat/vfat formats it as
  portable storage. The internal `/data/media` (photos etc.) is already accessible through the
  decrypted /data. The extra "MicroSD" entry comes from twrp-common and points at the 8 MiB meta
  partition; ignore it.
- AERA 16.0: a parallel build exists in `aera-device/` with `compilar-aera.sh` (image
  `out/aera-malmo-erofs.img`, sha256
  `1cd1ba72a030e6b8c26231464d6aed590ba7d867e339f8995f6b189267daf3e3`); adb/MTP were not
  working in that build and the decryption was not tested. It is not needed now.

## 10. References

- AOSP KeyMint AIDL: `hardware/interfaces/security/keymint/aidl/`
- AOSP keystore2: `system/security/keystore2`
- AOSP vold: `system/vold` (`KeyStorage.cpp`, `Keystore.cpp`)
- QTI `qseecomd`/`librpmb`/`libssd` and the UFS BSG RPMB transport
- TWRP 14.1: `https://github.com/TeamWin/`
- Device tree references reviewed: `LIECOTI/tucana-orangefox`,
  `chkndrp/device_xiaomi_spring-recovery`, `MondayNitro/android_device_motorola_fogos-twrp` (gatekeeper HIDL 1.0 blobs),
  `crabcakes97/moto_G_Play_2026_TWRP`, and the AERA recovery project.
- Project documents: `HANDOFF-IA-MALMO-EN.md`, `CAMBIOS-TWRP-20261122.txt`, `diagnostico/v3/`,
  `logs-fbe/`.
