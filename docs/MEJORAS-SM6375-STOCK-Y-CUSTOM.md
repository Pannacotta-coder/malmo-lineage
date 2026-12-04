# Mejoras de stock y custom firmware para SM6375 (blair) — barrido completo

**27 nov 2026** · para malmo (moto g85 5G) · base **6.1.172-Mantecado**
Rama actual: **`malmo-mineria-20261127`** (CASS + Sultan + 2 parches minados)

---

## 0. Resumen

| Pregunta | Resultado |
|---|---|
| ¿Cuántos modelos usan SM6375? | ~40 (Moto, Xiaomi, OnePlus, Oppo, Samsung, Sony, Realme, Honor, Nokia/HMD, Vivo, ZTE/TCL…) |
| ¿Cuántos tienen kernel **6.1** público? | **4 familias**: Motorola (6.1.145), OnePlus (6.1.141/6.1.43), Oppo (6.1.141), Xiaomi spring (6.1.128). El resto son 5.4. |
| ¿Aportan mejoras de núcleo? | Motorola-Sedona61 sí (CASS + Sultan: **ya portado**). BBK no (OPLUS no publicado). Xiaomi spring es stock sin tuning. |
| ¿Custom 5.4? | Ideas (CASS, CFI/LTO, tuning), pero casi nada aplica a 6.1. Solo 2 parches útiles: idle `rmb()` y clamp de `min freq`. |
| ¿Stocks 5.4 (Samsung/Sony/Realme/Honor…)? | Drivers de vendor; sin mejoras de núcleo portables. |

**Conclusión:** el filón real era Motorola-Sedona61 (ya explotado: 10 parches Sultan + CASS). Fuera de ahí,
el barrido solo añadió **2 mejoras seguras** (idle y cpufreq). Todo lo demás es 5.4-only, hack, o ya está en 6.1.172.

---

## 1. Censo de modelos y fuentes stock

Leyenda: ✅ fuente pública encontrada · 🟡 solo portal del OEM · ❌ sin fuente.

| OEM | Modelos SM6375 | Fuente del kernel | Versión | ¿Mejoras de núcleo? |
|---|---|---|---|---|
| **Motorola** | G85 (malmo), G84 (bangkk), G54/G45 (rhodep/fogos), G34 (fogos), Edge 30 Neo | [Motorola-Sedona61/kernel_motorola_sm6375-6.1](https://github.com/Motorola-Sedona61/kernel_motorola_sm6375-6.1) / [MotorolaMobilityLLC/kernel-msm](https://github.com/MotorolaMobilityLLC/kernel-msm) | **6.1.145** | **Sí**: CASS, Sultan sched/mm, audio/display (Sedona61) |
| **Xiaomi** | Redmi 15 5G/15R/POCO M7+ (spring); POCO X5, Redmi Note 11 Pro (veux) | [xiaomi-spring/…sm6375](https://github.com/xiaomi-spring/android_kernel_xiaomi_sm6375) (6.1); [MiCode](https://github.com/MiCode/Xiaomi_Kernel_OpenSource) (5.4) | **6.1.128** / 5.4.302 | No: stock, solo fixes de build/DT |
| **OnePlus** | Nord CE4 Lite 5G, CE3 Lite, N30 | [OnePlusOSS/android_kernel_oneplus_sm6375](https://github.com/OnePlusOSS/android_kernel_oneplus_sm6375) | **6.1.141 / 6.1.43** / 5.4.254 | BSP Qualcomm + **OPLUS no publicado** (symlink roto) |
| **Oppo** | K12x, A3/A98/A78/K11x, Reno8 T 5G, F23… | [oppo-source/android_kernel_oppo_sm6375](https://github.com/oppo-source/android_kernel_oppo_sm6375) | **6.1.141** / 5.4 | Igual que OnePlus |
| **Samsung** | Galaxy A23 5G | [Haky86 mirror](https://github.com/Haky86/android_kernel_samsung_sm6375) / Samsung OSRC | 5.4.295 | Drivers vendor; nada de núcleo |
| **Sony** | Xperia 10 IV / 10 V | [sonybasement/kernel_sony_sm6375](https://github.com/sonybasement/kernel_sony_sm6375) / LineageOS | 5.4.242 / 5.4.302 | Sonido/cámara vendor; nada portable |
| **Realme** | 9 5G, 9 Pro, Narzo… | [LineageOS/android_kernel_realme_sm6375](https://github.com/LineageOS/android_kernel_realme_sm6375) / realme-kernel-opensource | 5.4.296–300 | Base LineageOS, sin tuning |
| **Honor** | Magic5 Lite, X9a, X40, Magic4 Lite | Honor Open Source Release Center 🟡 | 5.4.86 | Sin parches públicos útiles |
| **Nokia/HMD** | X30, G60, XR21 | HMD source 🟡 | 5.4 | — |
| **Vivo** | Y200 Pro, Y32t… | Vivo Open Source 🟡 | 5.4 / 6.1.25 | — |
| **ZTE/TCL/Meizu/iQOO** | varios | ❌ | — | — |

**Lectura:** solo Moto y BBK tienen 6.1; Xiaomi spring (Redmi 15) es el otro 6.1 pero es stock sin
tuning. Para malmo, cualquier kernel 5.4 es **incompatible** (KMI, DT, módulos) y solo sirve como idea.

---

## 2. Custom firmware / kernels (y qué aportan)

| Proyecto | Dispositivo | Base | Aporte | ¿Aplica a malmo? |
|---|---|---|---|---|
| **Motorola-Sedona61** `lineage-24.0` | bangkk/fogos/rhodep | 6.1.145 | **CASS + Sultan sched/mm + audio/display** | **Sí, como fuente (ya portado)** |
| [e+ kernel](https://github.com/dereference23/kernel_xiaomi_sm6375) ⭐42 | veux (POCO X4 Pro) | 5.4.302 | CASS, CFI/LTO, PSI, idle `rmb` | Parcial (CASS y `rmb` portados) |
| [Starry](https://github.com/Starrykernel/kernel_xiaomi_veux) | veux | 5.4.302 | cpufreq min freq, Simple LMK, atomics LSE | 1 parche (cpufreq) |
| [Nebula](https://github.com/dev-sm6375/kernel_xiaomi_sm6375) | veux | 5.4.300 | LRNG, fixes | No (5.4-only) |
| [ChaosKernel](https://github.com/chararomandroid/android_kernel_motorola_sm6375) | Moto SM6375 | 5.4.309 | KernelSU/SUSFS | No es rendimiento |
| [larry-kernel](https://github.com/TRahman2414/larry-kernel) | Nord CE3 Lite | 5.4.302 | KernelSU, zRAM zstd, BBR, kyber | Ideas de tuning |
| LineageOS moto/realme/sony | varios | 5.4.300–302 | Base mantenida | No (5.4) |
| crDroid / Evolution-X / RisingOS / Astraverse | veux | 5.4.283–302 | Forks de LineageOS | No |
| postmarketOS mainline | Sony murray (SM6375) | 6.x mainline | Drivers upstream | No (mainline ≠ vendor 6.1) |
| GSI permissive malmo (XDA) | malmo | 6.1 prebuilt | SELinux permissive | No es optimización |

---

## 3. Mejoras minadas y veredicto

### Aplicadas en `malmo-mineria-20261127`

| Commit | Origen | Qué hace | Riesgo |
|---|---|---|---|
| `03acbd55e` | [upstream tip sched/core](https://lore.kernel.org/all/172923526546.1442.670768403460396409.tip-bot2@tip-bot2/) vía e+ | Quita `rmb()` innecesario del `do_idle()` (no ordena ninguna carga). | Bajo |
| `c982aba32` | Starry / e+ | `scaling_max_freq` nunca queda por debajo de `policy->min`. | Bajo |

Y de antes (ya en la rama): 10 parches Sultan de sched/mm + serie **CASS** (12 commits) + soporte sin WALT.

### Excluidas (con evidencia)

| Candidato | Motivo |
|---|---|
| `arm64/mm: Skip TLB flushes when young` (e+) | El parche literalmente pone `if (young && false)`: desactiva el flush TLB. **No**. |
| `exfat: optimize allocation bitmap` (Starry) | No aplica a `fs/exfat` de 6.1. |
| `mm: count time in drain_all_pages` (e+) | No aplica (contexto 5.4); probablemente ya en 6.1.172. |
| `mm: Omit RCU lock in list_lru_count_one` (Starry) | No aplica a `mm/list_lru.c` de 6.1. |
| `sched: Apply Android tweaks manually` (e+) | Hornea 10 ms/3 ms/2 ms; tu kernel no expone esos sysctls (Android los quitó), así que **sí tendría efecto**, pero es un tune arbitrario; se deja como experimento. |
| Serie `schedutil` (Sultan/veux) | Tu governor es **WALT**, no schedutil: sin efecto. |
| Simple LMK / OOM (Starry) | 5.4-only; 6.1 usa PSI/LMKD. |
| CFI/LTO/linker (e+) | Seguridad/tamaño, no rendimiento; CFI puede romper módulos prebuilt. |
| KernelSU/SUSFS (Chaos/larry) | Root, no optimización. |
| Desactivar WALT + CASS puro | Rompe los 6 módulos que importan `walt_*`; requeriría recompilarlos. |
| Stocks Samsung/Sony/Realme/Honor | Drivers vendor, sin cambios de núcleo portables. |

---

## 4. Prueba del kernel actual

```
uname -a  -> 6.1.172-Mantecado #12 SMP PREEMPT
sys.boot_completed = 1 · 365 módulos · CASS=y · WALT=m
dmesg: sin BUG/Oops/WARN
KMI: 15.636 símbolos · 501/501 módulos · 0 CRC · 0 inexistentes
Image sha256: 8582e9dd…cba
boot.img sha256: 41d43ca9…da7
```

En el escritorio: `malmo-mineria-20261127-boot.img` y `malmo-mineria-20261127-Image`.

---

## 5. Recomendaciones

1. **Quedarte con `malmo-mineria-20261127`** (CASS + Sultan + idle + cpufreq) y medir batería/fluidez.
2. Si quieres seguir: probar el tune Android (10/3/2 ms) en rama aparte; o el salto grande,
   **CASS sin WALT + recompilar los 6 módulos** (rompe KMI de los prebuilt).
3. El A78 `capacity-dmips-mhz` 2612 del DT sigue pendiente de medir (`fdtput`, no kernel).
4. Los fixes KGSL (CVE/ArcSoft) son de módulo (`msm_kgsl.ko`), no de Image.
5. No pierdas tiempo con stocks 5.4: no aportan al núcleo 6.1 de malmo.

---

## 6. Continuación: 2 mejoras más (ABI-safe)

Rama **`malmo-pelt-20261127`** (sobre `malmo-mineria-20261127`):

| Commit | Qué hace | ABI |
|---|---|---|
| `3bb35127d` | `sched/fair: Always update CPU capacity when load balancing` (Sultan, 7abf29a8) | Se conserva el campo `next_update` de `struct sched_group_capacity` → KMI intacta |
| `3d800fabb` | Revert del **PELT multiplier** de Android (el ROM pasa `sched_pelt_multiplier=4`) | Se conserva `clock_task_mult` en `struct rq` y `sched_pelt_lshift` (a 0) → KMI intacta |

Resultado de la prueba (#13 y #14):

```
#13: 501/501 módulos, 0 CRC, boot OK
#14: 501/501 módulos, 0 CRC, boot OK, estrés 8 núcleos 10 s sin Oops/WARN
     sysctl sched_pelt_multiplier ya no existe (PELT sin escalar)
```

Image #14: `4ef6e8e6…9b07` · boot.img: `ebedaa1d…07a0`.
El PELT sin escalar alinea CASS con la config que usa Sedona (CASS + sin multiplier).
Si la batería o la fluidez empeoran, `git switch malmo-perf2-20261127` vuelve a #13
(con multiplier=4).

---

## 7. Verificación del kernel #14 (27-nov-2026)

| Prueba | Resultado |
|---|---|
| Arranque / `sys.boot_completed` | OK, servicios zygote/SF/servicemanager running |
| dmesg (2.095 líneas) | 0 Oops/BUG/WARN/Call trace/hung task/RCU stall |
| FS / I/O | 0 errores EXT4/F2FS/UFS/MMC tras escribir 256 MB a 328 MB/s |
| logcat crash buffer / AndroidRuntime / libc / ANR | 0 |
| Módulos | 365 cargados; `sched_walt` con 6 usuarios; `CASS=y`, `WALT=m` |
| CPU | escala 691 MHz → 2.016/2.304 GHz bajo carga |
| Red | WiFi `wlan0` + LTE (`rmnet_data1`) conectados |
| Térmica | batería 27.1 °C; zonas CPU/GPU 36–42 °C tras estrés |
| Memoria | 7.6 GB total, 5.5 GB disponible; zram 4 GB (3.98 GB libre) |
| Estrés | 8×`yes` 12 s + escritura fsync 256 MB → sin errores |
| Suspensión | doze OK; no se observó suspend profundo (cargando por USB) |
| Código | checkpatch limpio en commits propios; KMI 501/501 |

**Único “error” en logs:** `init: Failed to set sysctl parameter
'kernel.sched_pelt_multiplier=4': parameter not found`. Es esperado: el revert eliminó ese
sysctl a propósito (PELT ya no se escala). No afecta al arranque ni al funcionamiento; si
molesta el mensaje, se puede dejar un sysctl informativo o quitar el parámetro del bootconfig.

---

## 8. Limpieza del bootargs: `sysctl.kernel.sched_pelt_multiplier=4`

El parámetro **no estaba en el bootconfig** (ese solo tiene `androidboot.*`): estaba en el
`/chosen/bootargs` del **DTB dentro de vendor_boot**, que el bootloader reescribe al arrancar.

Hecho:

1. Backup de la partición: `refs/malmo-stock/vendor_boot_a.img` (96 MB, slot `_a`).
2. DTB editado: `fdtput` sobre `/chosen/bootargs` quitando
   ` sysctl.kernel.sched_pelt_multiplier=4` (516 → 478 bytes).
3. `vendor_boot` reempaquetado con `mkbootimg` (mismo ramdisk, bootconfig, cmdline y
   direcciones; solo cambia el DTB) → `refs/malmo-stock/vendor_boot_mod.img` (10.4 MB).
4. Flasheado a `vendor_boot_a` y arrancado el kernel #14 con `fastboot boot`.

Verificación:

```
/proc/cmdline                  -> sin sysctl.kernel.sched_pelt_multiplier
/proc/device-tree/chosen/...   -> sin sysctl.kernel.sched_pelt_multiplier
logcat                         -> sin "Failed to set sysctl parameter"
boot_completed=1 · 365 módulos · WALT cargado · UI OK · 27 °C
dmesg: solo los 4 warnings benignos de siempre (eBPF/ANC/touch/wpa)
```

**Nota:** el vendor_boot modificado queda **flasheado** (persistente). El kernel #14 sigue
en RAM (`fastboot boot`); un reinicio normal vuelve al kernel flasheado, que usará el mismo
vendor_boot limpio. Para volver atrás:

```
fastboot flash vendor_boot_a ~/malmo-kbuild/refs/malmo-stock/vendor_boot_a.img
```

Copia del modificado en el escritorio: `malmo-vendor_boot-sin-pelt-20261127.img`.

---

## 9. Barrido de portales OEM sin verificar (27-nov-2026)

| OEM | Modelo SM6375 | Portal / fuente | Versión vista | ¿6.1? |
|---|---|---|---|---|
| **Honor** | Magic5 Lite (RMO-NX3), X9a, X40 | honor.com/global/opensource1 | **5.4.274-qgki** | No |
| **HMD / Nokia** | X30, G60, XR21 | HMD Open Source | **sin kernel publicado** (XDA: no hay fuentes ni bootloader) | — |
| **Vivo / iQOO** | Y200 Pro 5G, V29e, Y300 Plus 5G (iQOO Z7x…) | opensource.vivo.com | Proyecto **`android_16.0_kernel_SM6375`** (id 165) y `android_15.0_kernel_SM6375` (id 125) | **Probable 6.1**, no verificable |
| **ZTE** | Blade V50 (si es SM6375) | opensource.ztedevices.com | Portal genérico; sin paquete SM6375 localizado | — |
| **TCL** | 40/50 series | sourceforge.net/projects/tcl-mobile | Código de móviles, sin SM6375 6.1 localizado | — |
| **Meizu** | — | open.flyme.cn | Sin modelo SM6375 relevante | — |
| **Samsung** | Galaxy A23 5G | OSRC / mirror | 5.4.295 | No |
| **Sony** | Xperia 10 IV/V | sonybasement | 5.4.242 | No |
| **Realme** | 9 5G/9 Pro | LineageOS / realme | 5.4.296–300 | No |

Vivo: el API público de proyectos responde (125 proyectos) y confirma el proyecto de kernel
Android 16 para SM6375 (Y200 Pro/V29e/Y300 Plus), pero `getPubSourceDownloadUrl` devuelve
`{"code":10003,"msg":"系统错误"}` sin sesión autenticada: la descarga exige login/captcha.
No hay espejo en GitHub/Gitee. Por el nombre y la plataforma (Android 16 + SM6375), lo más
probable es **6.1.x**, pero **no está verificado**.

**Conclusión:** no aparece ninguna fuente 6.1 descargable nueva fuera de Motorola,
OnePlus/Oppo y Xiaomi spring. Vivo sería el único candidato 6.1 pendiente, y requiere cuenta.

---

## 10. Intento de bajar solo el kernel (dumps) — 27-nov-2026

| Modelo | Recurso encontrado | Estado |
|---|---|---|
| Vivo Y200 Pro 5G (PD2313KF) | UFS dump 133 MB (mobifirmware), firmware 6.2 GB (firmwaredrive/firmwarefile, Google Drive) | Dump y firmware tras login/pago o cuenta; no hay `boot.img` suelto |
| Vivo Y300+ (PD2445) | OTA Android 16 completo 7.8 GB (onfix) | Tras login/pago |
| Vivo Y29e / V29e (PD2325) | Firmware Android 13 con links Google Drive (romprovider) | Libre, pero es Android 13 (5.4) |
| Honor Magic5 Lite | Firmware en flashfilefirmware | 403 / requiere cuenta |
| Nokia X30/G60/XR21 | Firmware en mobifirmware/HMD | Tras login/pago |

Sin espejos en GitHub ni Archive.org (`PD2445`, `PD2313`, `V2422` → 0 resultados).

Evidencia de versión vía deviceinfohw (no requiere descarga):

- **Nokia G60 5G**: `5.4.254-qgki-g110a2bf09ff3`
- **Honor Magic5 Lite**: `5.4.274-qgki-geae503417347`
- **Vivo V29e (V2303, SM6375, Android 15)**: `5.4.259-qgki-g12b4d7ddcca7`
- Vivo Y300 Pro+ (SM7635, otro SoC): 6.1.115 · Vivo X Fold3 Pro: 6.1.145

**Conclusión:** en la familia SM6375 de Vivo se usa **5.4** (V29e Android 15). El proyecto
`android_16.0_kernel_SM6375` (Y200 Pro/V29e/Y300 Plus) no se puede descargar sin cuenta, pero
lo probable es que siga en 5.4, no 6.1. No hay ningún 6.1 nuevo que traer de estos OEMs.
Para confirmarlo haría falta una cuenta de Vivo o que alguien pase el `boot.img` del OTA A16.

### 10.1 Telegram: búsqueda de dumps (27-nov-2026)

Canales públicos revisados: `@FirmwareDumps`, `@vivo_firmware`, `@mobifirmware`,
`@android_dumps`, `@firmwaredownloadfree`, `@firmwarefiles`, `@honor_firmware`, y variantes
`@vivo_dumps`, `@vivo_dump`, `@dump_collection`, `@AndroidDumpsOfficial`, `@dump_lab`,
`@firmware_dump`, `@nokia_firmware`, `@mobile_dumps`.

Resultado: **no hay dumps públicos** de Vivo Y200 Pro/Y300+/V29e, Honor Magic5 Lite ni Nokia
X30/G60. Los pocos canales con contenido son genéricos/antiguos o privados (`Contact @...`).
Los dumps reales están en sitios con login/pago:

- Y200 Pro PD2313KF UFS dump 133 MB (MobiFirmware) → página de descarga 403/login.
- Y300+ PD2445 Android 16 OTA 7.8 GB (onfix) → pago.
- Y200 Pro firmware 6.2 GB (Google Drive) → libre, pero Android 14 (no A16).
- Nokia X30 2.56 GB y Honor Magic5 Lite → requieren cuenta/403.

Sin dumps accesibles, la evidencia de versión sigue siendo 5.4 (V29e 5.4.259, Nokia G60
5.4.254, Honor 5.4.274). No hay 6.1 que extraer de estos OEMs.

---

## 11. Firmware Vivo Android 16 descargado y verificado (27-nov-2026)

Archivo: `PD2313F_EX_A_16.3.13.4.W30.V000L1` (V29e/Y200 Pro, SM6375), 8.595.943.004 bytes,
descargado del CDN oficial de Vivo (`in-sysup-awdl.vivoglobal.com`).

**Verificación de seguridad:**
- TLS: certificado DigiCert a nombre de `vivo Mobile Communication Co., Ltd.` (`*.vivoglobal.com`), `Server: vivo`.
- Integridad gzip: `gzip -t` OK.
- 451 entradas, extensión: 52 `.img`, 48 `.xml`, 31 `.bin`, 23×`.b00..b07`, 23 `.mdt`…
  **0 ejecutables/scripts** (`.exe/.bat/.cmd/.ps1/.sh/.apk/.jar`).
- `md5.txt` interno: coincide exactamente para `boot.img`, `vendor_boot.img` y `dtbo.img`.
- SHA-256 OTA: `d52535da…eb1a`; boot: `b862ee5a…825a`; vendor_boot: `6d93dd9d…c7a3`.
- No hay ClamAV/ClamAV sin root, así que no hay escaneo AV formal; no se ejecutó nada del archivo.

**Hallazgo importante:** el kernel del firmware es
`Linux version 6.1.145-android14-11-maybe-dirty` — **6.1.145**, la misma base que malmo,
no 5.4. Config: `PREEMPT`, `HZ=250`, `UCLAMP`, `LRU_GEN`, **sin WALT**, y features Vivo:
`CONFIG_ZRAM_MULTI_COMP_VIVO=y`, `CONFIG_ZRAM_WRITEBACK_APP_LINK=y`, `MODULE_SIG_PROTECT=y`.

Por tanto Vivo sí es un donante **6.1.145** (su proyecto `android_16.0_kernel_SM6375`), con
posibles mejoras propias de zram/memoria; la descarga del *source* sigue requiriendo cuenta.
