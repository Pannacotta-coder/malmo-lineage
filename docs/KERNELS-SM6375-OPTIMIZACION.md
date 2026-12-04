# Kernels para SM6375 «blair» (Moto G85 / malmo): catálogo y optimización

**27 nov 2026** · SoC: Qualcomm SM6375 (Snapdragon 695, plataforma *blair*)
**Tu equipo:** moto g85 5G `malmo` · kernel actual **6.1.172-Mantecado** (merge ACK + 10 parches)
**Regla de oro:** mismo SoC ≠ mismo kernel. Para **arrancar en malmo** hace falta el DT,
módulos y KMI de malmo; los kernels de otros móviles solo sirven como **donantes de parches**.

---

## 0. Resumen

| Pregunta | Respuesta corta |
|---|---|
| ¿Hay un kernel custom “optimizado” para malmo listo para usar? | **No** (solo el GSI permissive kernel, que no optimiza; y tu rama actual). |
| ¿Cuál es el kernel 6.1 del mismo SoC más optimizado? | **Motorola-Sedona61 `lineage-24.0`**: CASS + parches de Sultan + audio/display. Es para bangkk/fogos/rhodep, no bootable en malmo tal cual. |
| ¿OnePlus/Oppo 6.1? | BSP Qualcomm + stack OPLUS **no publicado**; sin commits sueltos aprovechables. |
| ¿Los custom 5.4 (POCO X4 Pro, Nord CE3 Lite…)? | Tienen buenas ideas (CASS, CFI/LTO, tuning), pero **no arrancan** en tu kernel 6.1. |
| ¿Qué uso ya? | Tu rama `malmo-performance-20261127` (probada, KMI verde). |

---

## 1. Kernels que SÍ arrancan en malmo (6.1 + DT/KMI de malmo)

| Kernel | Base | Optimización | Veredicto |
|---|---|---|---|
| **Tu rama `malmo-performance-20261127`** (`~/malmo-kbuild/oss-kernel`) | 6.1.172 + 10 parches | Sultan sched/mm (ver informe de optimización) | **Recomendado.** Probado en el móvil, 501/501 módulos. |
| Base `mantecado-6.1.172` sin parches | 6.1.172 ACK+MMI | Solo seguridad/estabilidad | Referencia limpia; KMI verde. |
| Kernel stock/OSS malmo MMI 6.1.145 | 6.1.145 | Ninguna | Es el que ya usabas; peor que 6.1.172. |
| [GSI Kernel malmo (seelenchik, XDA)](https://xdaforums.com/t/kernel-motorola-moto-g85-malmo-gsi-kernel-for-motorola-moto-g85-malmo-worlds-first-permissive-kernel-for-motorola-moto-g85.4763420/) | 6.1 MMI prebuilt (`vendor_boot`, 2025-10) | **SELinux permissive** para GSI/ports, no rendimiento | Solo para probar GSIs; no lo uses como “optimización”. |
| [samw662/android_kernel_motorola_malmo](https://github.com/samw662/android_kernel_motorola_malmo) rama `15` | 6.1.128 | Build in-tree de audio/touch; sin tuning de rendimiento | Más viejo que 6.1.172; útil como referencia de build. |
| [malikmiran/android_kernel_motorola_malmo](https://github.com/malikmiran/android_kernel_motorola_malmo) | 6.1 MMI (tag `MMI-V1UO35H.74-16-4`) | Solo workflow CI; no guarda kernel | No aporta parches. |

> El kernel de LineageOS oficial para malmo se basa en el source MMI 6.1 (el que ya
> tienes). LineageOS `android_kernel_motorola_sm6375` es **5.4.302** y NO sirve para malmo.

---

## 2. Kernels 6.1 del mismo SoC: donantes (no bootables en malmo)

| Repo | Dispositivos | Base | Optimización / estado |
|---|---|---|---|
| [Motorola-Sedona61/kernel_motorola_sm6375-6.1](https://github.com/Motorola-Sedona61/kernel_motorola_sm6375-6.1) rama `lineage-24.0` | moto g84 (`bangkk`), g34 (`fogos`), g54 (`rhodep`) | **6.1.145** | **El más optimizado:** CASS (`sched/cass.c`, ~205 líneas), parches Sultan de `sched/fair`, `NR_CPUS` real, capacidad A78 2612, reverts f2fs/kernfs, fixes audio/display. Activo (nov-2026). |
| [OnePlusOSS/android_kernel_oneplus_sm6375](https://github.com/OnePlusOSS/android_kernel_oneplus_sm6375) | Nord CE4 Lite 5G / CE3 Lite | 6.1.141 (rama `b_16`) / 6.1.43 (rama `u_14`) | BSP Qualcomm + OPLUS. `kernel/oplus_cpu` **no publicado** (symlink roto). Sus fixes genéricos ya están en 6.1.172. |
| [oppo-source/android_kernel_oppo_sm6375](https://github.com/oppo-source/android_kernel_oppo_sm6375) | K12x, A3/A98, Reno8T… | 6.1.141 (rama `b_16.0_k12x`) | Igual que OnePlus: BSP + OPPO, histórico aplanado en commits “Synchronize”. |
| [Fogos-Playground/android_kernel_motorola_sm6375-6.1](https://github.com/Fogos-Playground/android_kernel_motorola_sm6375-6.1) | Moto G34 (fogos) | 6.1.84 (ene-2026) | Antiguo; sin optimizaciones destacables. |

**Conclusión:** el único 6.1 con optimizaciones serias es **Sedona61**. Su serie CASS es la
siguiente frontera para malmo, pero sustituye WALT y obliga a recompilar los módulos que
importan `walt_*` (`moto_sched`, `machine_dlkm`, `rmnet_shs`, `qcom_lpm`, `thermal_pause`,
`msm_performance`). No es “aplicar y listo”.

---

## 3. Kernels 5.4 del mismo SoC: buenas ideas, NO compatibles

No arrancan en malmo (kernel base, DT, módulos y KMI distintos). Sirven para leer parches.

| Repo | Dispositivo | Base | Optimización conocida |
|---|---|---|---|
| [dereference23/kernel_xiaomi_sm6375](https://github.com/dereference23/kernel_xiaomi_sm6375) ⭐42 | POCO X4 Pro / Redmi Note 11 Pro (`veux`) | 5.4.302 | **CASS**, CFI/LTO, PSI, orden de símbolos en `.text`, sched tweaks. El custom más popular del SoC. |
| [Starrykernel/kernel_xiaomi_veux](https://github.com/Starrykernel/kernel_xiaomi_veux) | veux | 5.4.302 | `cpufreq: Always respect min freq`, Simple LMK, exfat, power-key. |
| [dev-sm6375/kernel_xiaomi_sm6375](https://github.com/dev-sm6375/kernel_xiaomi_sm6375) (Nebula) | veux | 5.4.300 | LRNG, fixes varios. |
| [TRahman2414/larry-kernel](https://github.com/TRahman2414/larry-kernel) | OnePlus Nord CE3 Lite (`larry`) | 5.4.302-qgki | **KernelSU, zRAM zstd, BBR, kyber** (README). |
| [chararomandroid/android_kernel_motorola_sm6375](https://github.com/chararomandroid/android_kernel_motorola_sm6375) (ChaosKernel) | Moto SM6375 (truffles/hershey/milanf) | 5.4.309 | KernelSU/SUSFS/zero-mount: **root**, no rendimiento. |
| [LineageOS/android_kernel_motorola_sm6375](https://github.com/LineageOS/android_kernel_motorola_sm6375) | bangkk/fogos/rhodep | 5.4.302 | Base mantenida, sin tuning. |
| [Chrizz100/veux-nongki-universal-kernel](https://github.com/Chrizz100/veux-nongki-universal-kernel) | veux | 5.4 | Root/universal, no optimización. |
| crDroid / Evolution-X / RisingOS / Project-Astraverse (`kernel_xiaomi_veux`) | veux | 5.4.283–302 | Forks de la base LineageOS; sin tuning propio relevante. |

---

## 4. Ranking para malmo

1. **Usar ya:** `malmo-performance-20261127` (6.1.172 + 10 parches, probado, KMI verde).
2. **Siguiente salto (avanzado):** portar **CASS** de Sedona61 + rebuild de los 6 módulos
   que dependen de WALT. Es el cambio con más impacto potencial en fluidez/batería; riesgo alto.
3. **Mejoras seguras pendientes:** fixes de audio/display de Sedona61 (wcd937x, fs1815,
   dsi HBM) que son del mismo SoC y no tocan ABI.
4. **No instalar:** cualquier 5.4 (veux/larry/Chaos/Nebula) y cualquier 6.1 de otro móvil
   (OnePlus/Oppo/Sedona) sin portar DT+módulos.

---

## 5. Cómo comprobar si un kernel es compatible (antes de flashear)

1. **SoC y plataforma:** `blair` no basta; mira el DT (`blair.dtb`) y el device (`malmo`).
2. **Versión/ABI:** `vermagic` y `Module.symvers`; usa `kmi_check.py` contra tus `.ko`.
3. **Módulos:** vendor_boot/vendor_dlkm deben coincidir; si el kernel es de otro móvil, no.
4. **Prueba no destructiva:** `fastboot boot boot.img` (como hicimos), nunca flash directo
   la primera vez.

---

## 6. Enlaces rápidos

- Sedona61 (6.1, CASS): https://github.com/Motorola-Sedona61/kernel_motorola_sm6375-6.1
- e+ (5.4, CASS): https://github.com/dereference23/kernel_xiaomi_sm6375
- OnePlus 6.1.141: https://github.com/OnePlusOSS/android_kernel_oneplus_sm6375
- Oppo 6.1.141: https://github.com/oppo-source/android_kernel_oppo_sm6375
- LineageOS 5.4: https://github.com/LineageOS/android_kernel_motorola_sm6375
- GSI malmo (permissive): https://xdaforums.com/t/kernel-motorola-moto-g85-malmo-gsi-kernel-for-motorola-moto-g85-malmo-worlds-first-permissive-kernel-for-motorola-moto-g85.4763420/
- Tu informe de parches aplicados: `OPTIMIZACION-KERNEL-MALMO-20261127.md`
