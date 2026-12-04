# Vibración en TWRP (malmo) — diagnóstico y arreglo

## Resultado

**Sí: la vibración de TWRP no funcionaba.** No era el motor ni el kernel: el recovery no cargaba
el driver del haptics ni llevaba su firmware, y TWRP acababa escribiendo en un sysfs que no existe
en malmo.

## Evidencia (TWRP en el dispositivo)

- `recovery.log` repetía:

  ```
  I:Cannot find file /sys/class/timed_output/vibrator/enable
  ```

  Es la última rama de `vibrate()` en `bootable/recovery/minuitwrp/events.cpp`; TWRP no encontraba
  ni `/sys/class/timed_output/vibrator/enable` ni `/sys/class/leds/vibrator/{duration,activate}`.

- `/sys/class/leds/` solo tenía `mmc1::`; no había `/dev/vibrator*` ni `/sys/class/timed_output`.

- `lsmod` no listaba `aw_haptic_hv_v1_5`. El DTBO de malmo tiene dos vibrators:

  - `pm7250b_vib` (`qcom,qpnp-vibrator-ldo`) → **`status = "disabled"`**;
  - `haptic_hv_tmp@5A` en `i2c-1` (`compatible = "awinic,haptic_hv"`, GPIO 88/89) → **`okay`**,
    chip **AW86927**.

- Al cargar a mano el módulo:

  ```sh
  insmod /tmp/vendor/lib/modules/aw_haptic_hv_v1_5.ko
  ```

  el driver probea `detected aw86927` y registra la clase LED estándar
  `/sys/class/leds/vibrator/` (con `duration`, `activate`, `ram_update`, ...).

- Sin el firmware RAM, el driver rechaza reproducir:

  ```
  activate_store: ram init failed, not allow to play!
  ```

- Con `haptic_ram.bin` en `/vendor/firmware/` y forzando `ram_update`:

  ```sh
  echo 1 > /sys/class/leds/vibrator/ram_update
  echo 80 > /sys/class/leds/vibrator/duration
  echo 1  > /sys/class/leds/vibrator/activate
  ```

  `dmesg` muestra `ram_load: loaded haptic_ram.bin - size: 1773`,
  `aw8692x_play_mode: enter ram loop mode` y `aw8692x_play_go: enter, flag = 1`.
  El motor reproduce.

## Causa

1. `TW_LOAD_VENDOR_MODULES` no incluía `aw_haptic_hv_v1_5.ko`, así que el módulo no se cargaba en
   recovery (el `leds_qpnp_vibrator_ldo` que sí se cargaba no aplica: su nodo está disabled).
2. El ramdisk no llevaba `/vendor/firmware/haptic_ram.bin`; sin él el driver no inicializa la RAM
   del AW86927.
3. `BoardConfig.mk` tenía `USE_QTI_AIDL_HAPTICS := true`, que **no es la variable de TWRP** (la
   correcta sería `TW_SUPPORT_INPUT_AIDL_HAPTICS`), así que no hacía nada; y si se compilara esa
   rama, no cae a sysfs y en recovery no hay servicio AIDL de vibrator.
4. El driver tarda ~8 s tras el probe en cargar el firmware RAM; hasta entonces `activate` falla.

## Arreglo (en el árbol del proyecto)

- `device/motorola/malmo/BoardConfig.mk`
  - `aw_haptic_hv_v1_5.ko` añadido a `TW_LOAD_VENDOR_MODULES`;
  - eliminada la variable equivocada `USE_QTI_AIDL_HAPTICS`.
- `preparar-blobs.sh`
  - copia `haptic_ram.bin` de la ROM a `recovery/root/vendor/firmware/`.
- `device/motorola/malmo/recovery/root/init.recovery.qcom.rc`
  - servicio `twrp-haptics-warmup`, arrancado con `on property:twrp.modules.loaded=true`.
- `device/motorola/malmo/recovery/root/system/bin/haptics_warmup.sh`
  - si hace falta, `insmod` del módulo desde `/tmp/vendor/lib/modules/`;
  - espera `/sys/class/leds/vibrator/ram_update` y escribe `1` para forzar la carga del firmware
    antes de la primera pulsación.

## Imagen generada

`twrp-malmo-haptics-erofs.img`

```
sha256 df98db3bfad5e46206e312a208dd9223da8a66d6fe5e264323ce8e37c9220044
```

Es el ramdisk del build `20261122-2028` con los tres cambios anteriores, repackeado y partido
(ramdisk lz4 7.843.805 B + erofs en offset 32 MiB). La compilación completa se quedó atascada en
soong bootstrap por falta de memoria (14 GB RAM, el subproceso DSH usando ~4,5 GB y ~70 GB de
swap), así que la imagen se generó modificando el ramdisk ya compilado; el binario de TWRP no
necesita cambios (su `vibrate()` ya usa `/sys/class/leds/vibrator`).

## Flashear y probar

```bash
fastboot flash recovery_a twrp-malmo-haptics-erofs.img
fastboot flash recovery_b twrp-malmo-haptics-erofs.img
fastboot reboot recovery
```

En TWRP:

```sh
adb shell 'getprop twrp.modules.loaded; lsmod | grep aw_haptic'
adb shell 'ls -l /sys/class/leds/vibrator/ram_update /system/bin/haptics_warmup.sh /vendor/firmware/haptic_ram.bin'
adb shell 'dmesg | grep -i haptic'
# prueba directa:
adb shell 'echo 80 > /sys/class/leds/vibrator/duration; echo 1 > /sys/class/leds/vibrator/activate'
```

La última orden debe hacer vibrar el motor y en `dmesg` debe salir
`aw8692x_play_mode: enter ram loop mode` / `aw8692x_play_go`. Después, toca cualquier botón de
TWRP: `tw_button_vibrate` vale 80 ms por defecto.

## Pendiente

El teléfono dejó de aparecer en `adb devices` / `fastboot devices` antes de poder flashear la
imagen final (la comprobación de la mecánica se hizo en la TWRP que estaba corriendo). Si se
reconecta, se flashea y se confirma en el dispositivo.
