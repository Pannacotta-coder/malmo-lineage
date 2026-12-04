# Merge ACK 6.1.182 → kernel malmo (28-nov-2026)

Estado: **completado y KMI verde**. Rama nueva `malmo-ack-6.1.182` en
`~/malmo-kbuild/oss-kernel`.

## Qué se hizo

| Paso | Resultado |
|---|---|
| Base | `mantecado-6.1.172` (`44b250a1f`) |
| Commit ACK | `9c3c55151` — árbol ACK `android14-6.1` (**6.1.182**) con padre `3496bff27` (ACK 6.1.172) |
| Merge | `d6df49204` — “Merge ACK android14-6.1 (6.1.182) en Mantecado” |
| Diff | 2161 ficheros, **+36 386 / −14 961** |
| Build | `Image` 35 121 664 B · `sha256 a1e01181c3967ea91af0294f3b62f990c1caf4862265c70a8c431b528af98637` |
| Release | `6.1.182-Mantecado` |

## Conflictos (9) y resolución

| Fichero | Decisión |
|---|---|
| `net/qrtr/ns.c` | Se conserva MMI (kthread_worker + anuncio único de nodo) |
| `net/qrtr/af_qrtr.c` | MMI: mapeo `QRTR_PORT_CTRL_LEGACY` + chequeo `size > len` de ACK |
| `net/core/skbuff.c` | ACK: `net_zcopy_get(skb_zcopy(skb))` |
| `drivers/slimbus/qcom-ngd-ctrl.c` | MMI (trazas `trace_rproc_qcom_event`) |
| `drivers/soc/qcom/llcc-qcom.c` | MMI (tabla sm8550; struct de 22 campos compatible) |
| `drivers/pinctrl/qcom/pinctrl-sm8150.c` | ACK (SoC no usado en blair) |
| 3 bindings YAML (allwinner/tegra/renesas) | Eliminados (no usados) |

## KMI (`kmi_check.py` contra los módulos vendor)

```
Simbolos exportados por tu vmlinux: 15723
Modulos revisados: 501
  Cargarian: 501
  Rechazados por CRC distinto: 0
  Rechazados por simbolo inexistente: 0
```

→ **501/501, 0 CRC, 0 símbolos faltantes.**

## Aviso importante (vermagic)

El `Image` sale como `6.1.182-Mantecado`, pero los `.ko` prebuilt del vendor llevan
`vermagic 6.1.145-android14-11-…`. La KMI es compatible (CRC), pero el cargador de
módulos rechazará por **vermagic** hasta que:

- se recompilen los módulos (`vendor_boot`/`vendor_dlkm`) contra 6.1.182, o
- se parchee el vermagic de los `.ko` para pruebas.

Por eso un `fastboot boot` de este Image con los módulos stock **no** cargará audio,
GPU, táctil, cámara, etc.

## Cómo volver / seguir

```bash
cd ~/malmo-kbuild/oss-kernel
git switch malmo-zram-mc-20261127
git stash pop        # recupera el trabajo de zram multi-comp
```

Para seguir con 6.1.182: rebasar `malmo-performance-20261127` (o la rama que quieras)
sobre `malmo-ack-6.1.182`, y decidir si se recompilan módulos o se parchea vermagic
para la prueba en caliente.
