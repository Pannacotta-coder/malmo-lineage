# Optimización del kernel — 30-nov-2026

**Base:** `malmo-ack-6.1.182-pelt` (`1465717c3`) · **Rama nueva:** `malmo-opt-20261130` (`0668ecec4`) · **Build:** `~/malmo-kbuild/oss-opt` · **Dispositivo:** `ZY22K6KRKT`

## Resumen

En vez de añadir tuning a ciegas (el kernel ya trae CASS, PELT 16 ms, los parches de Sultan/DSU, etc.), comparé la config del build 6.1.172 con la del 6.1.182 y el estado real del dispositivo. Salieron **dos regresiones concretas**, una de rendimiento y otra de ABI:

1. **BBR se perdió en el merge a 6.1.182.** El build 6.1.172 tenía `CONFIG_TCP_CONG_ADVANCED=y` + `CONFIG_TCP_CONG_BBR=y`; el 6.1.182 se quedó en `# CONFIG_TCP_CONG_ADVANCED is not set`. El dispositivo solo ofrecía `reno cubic`, pero `init.mmi.rc` y `/vendor/etc/malmo_tuning.sh` escriben `tcp_congestion_control=bbr` (fallaba en silencio). Restaurado: **BBR activo y verificado en el teléfono**.
2. **El merge dejó sin exportar `android_rvh_effective_cpu_util`.** ACK 6.1.182 lo exporta, el hook sigue declarado y llamado; el merge se quedó con la línea eliminada. Restaurado el `EXPORT_TRACEPOINT_SYMBOL_GPL`.

## Diagnóstico

### BBR
```
6.1.172 (~/malmo-kbuild/oss/.config):
  CONFIG_TCP_CONG_ADVANCED=y
  CONFIG_TCP_CONG_BBR=y

6.1.182 (~/malmo-kbuild/oss-ack182/.config):
  # CONFIG_TCP_CONG_ADVANCED is not set
  CONFIG_DEFAULT_TCP_CONG="cubic"
```
En el dispositivo, antes del cambio:
```
$ cat /proc/sys/net/ipv4/tcp_available_congestion_control
reno cubic
```
Y el init de la ROM ya pedía BBR (`/vendor/etc/init/hw/init.mmi.rc:724`, `/vendor/etc/malmo_tuning.sh:8`), así que el ajuste se descartaba sin error.

### Export ABI
- ACK: `git show 9c3c55151:kernel/sched/vendor_hooks.c` línea 107.
- Árbol mergeado: 0 ocurrencias en `vmlinux.symvers`, con el hook vivo en `include/trace/hooks/sched.h:419` y `kernel/sched/core.c:7482`.
- Detalle en `REVISION-BUGS-KERNEL-20261130.md`.

## Cambios

### Kernel (rama `malmo-opt-20261130`)
```
0668ecec4 sched: vendor_hooks: restore android_rvh_effective_cpu_util export
 kernel/sched/vendor_hooks.c | 1 +
```

### Configuración de build (fuera del árbol)
`~/malmo-kbuild/malmo-oss/moto-blair-malmo-oss.config`:
```
CONFIG_TCP_CONG_ADVANCED=y
CONFIG_TCP_CONG_BBR=y
```
Backup: `moto-blair-malmo-oss.config.bak-20261130`.
`CONFIG_DEFAULT_TCP_CONG` se queda en `cubic`; el init de la ROM pone BBR
después del arranque. No se cambia el comportamiento por defecto de TCP.

## Verificación

| Comprobación | Resultado |
|---|---|
| Build (`OUT=~/malmo-kbuild/oss-opt`) | OK, 0 warnings de compilador (solo `SyntaxWarning` de `bpf_doc.py`) |
| `Image` | 35 121 664 B · sha256 `c18c168e…` |
| Config embebida | `CONFIG_TCP_CONG_BBR=y`, `CONFIG_TCP_CONG_ADVANCED=y` |
| Símbolos BBR | `bbr_cwnd_event`, `bbr_main`, `bbr_register`, … presentes en vmlinux |
| Export | `__tracepoint_android_rvh_effective_cpu_util` vuelve a estar en `vmlinux.symvers` |
| KMI | 15 723 símbolos · **501/501 módulos** · 0 CRC · 0 faltantes |
| Boot en dispositivo | `6.1.182-Mantecado #1` (03:07:52), `sys.boot_completed=1` |
| Módulos | 366 cargados, `sched_walt` con 8 usuarios |
| BBR en runtime | `tcp_available_congestion_control = reno bbr cubic`; `tcp_congestion_control = bbr` |
| dmesg | Sin `unknown symbol`, `BUG`, `Oops` ni warnings de scheduler |

El dispositivo se probó con `fastboot boot` (no se ha tocado la partición
`boot`): arrancó, quedó en `bbr` y con los 366 módulos. Al final de la sesión
el teléfono se desconectó del USB, así que la última comprobación en vivo es
la de la tabla. Un reinicio normal vuelve al boot instalado.

## Artefactos

- `boot-6.1.182-opt/boot-6.1.182-opt-malmo.img` (sha256 `26112d9c…`)
- `boot-6.1.182-opt/README.txt`, `SHA256SUMS`
- `oss-opt-build.log`
- `/home/ivan/malmo-kbuild/oss-opt/` (build completo, `vmlinux`, `Image`)

## Pendientes / notas

- **zram multi-comp:** `CONFIG_ZRAM_MULTI_COMP` ya no existe en el árbol
  6.1.182 (se perdió en el merge; el 6.1.172 sí lo tenía). El zram actual es
  `lzo-rle` y la ROM no usa `recomp_algorithm`, así que no afecta al uso
  actual. Portarlo requeriría recuperar el parche de zram, no solo la config.
- **PELT:** el generador `Documentation/scheduler/sched-pelt.c` sigue en
  `HALFLIFE 32`; el header está a 16 ms. No afecta al binario, pero conviene
  sincronizarlo para que una regeneración no revierta el tuning.
- **No hice benchmark de throughput.** BBR está disponible y activo; para
  cuantificar, comparar `iperf3`/speedtest con cubic vs BBR en la misma red.
- **CASS+WALT:** el híbrido es intencional (CASS coloca CFS/RT, WALT sigue
  contabilizando). El riesgo de RT está descrito en el informe de bugs.

## Reproducir

```bash
cd ~/malmo-kbuild
git -C oss-kernel switch malmo-opt-20261130
KSRC=$PWD/oss-kernel OUT=$PWD/oss-opt JOBS=16 bash malmo-oss/build_malmo_oss.sh
python3 malmo-sedona-port/kmi_check.py oss-opt/vmlinux.symvers \
  ~/android/lineage/device/motorola/malmo-kernel/modules/{vendor_boot,vendor_dlkm,system_dlkm}
mkbootimg --header_version 4 --os_version 17.0.0 --os_patch_level 2026-11 \
  --kernel oss-opt/arch/arm64/boot/Image \
  --ramdisk /home/ivan/Documentos/deepseek-harness/default-workspace/boot-6.1.182-pelt/ramdisk-empty \
  --cmdline '' --output boot-6.1.182-opt-malmo.img
fastboot boot boot-6.1.182-opt-malmo.img
```
