# malmo (6.1) vs Motorola-Sedona61 6.18 + vendor

**Fecha:** 2026-12-01 · **Equipo:** moto g85 5G `malmo` (blair / SM6375)
**Repos comparados:**
- https://github.com/Motorola-Sedona61/kernel_motorola_sm6375-6.18 (kernel, rama `main`)
- https://github.com/Motorola-Sedona61/kernel_motorola_sm6375-6.18-vendor (módulos vendor)

---

## 0. Veredicto en una frase

**No, hoy no puedes llevar malmo a este 6.18.** No es un kernel “para sm6375” genérico: es un
port **de fogos** (y bangkk/rhodep) con **módulos vendor fuera del árbol**, y le faltan justo las
piezas de malmo (táctil focaltech, panel, cámara/sensores, carga) además de la fuente vendor de
malmo, que no está publicada. Lo único aprovechable de forma realista son **3 backports pequeños**
al Image 6.1 (ver §4) y usar el repo vendor como plantilla si algún día se aborda el port.

---

## 1. Ficha comparativa

| | **malmo (tu kernel)** | **6.18 (Motorola-Sedona61)** |
|---|---|---|
| Dispositivo | moto g85 5G `malmo` | fogos / bangkk / rhodep (blair, SM6375) |
| Kernel en el móvil | `6.1.145-Mantecado` (build #6, 22-nov) | — (no instalado) |
| Árbol de trabajo | `~/malmo-kbuild/oss-kernel`, rama `malmo-opt-20261130`, **6.1.182** | `sedona-6.18`, rama `main`, **6.18.33** |
| Base | ACK `android14-6.1` (KMI **android14-11**) + merge Moto MMI 6.1.145 + CASS/PELT/Sultan | ACK `android17-6`, release `6.18.33-android17-6-sedona` (KMI **android17-6**) |
| Modelo | **GKI Image** + 224 módulos vendor de Moto *prebuilt* (`.ko` binarios) | **GKI Image** + módulos vendor *out-of-tree* compilados contra 6.18 (repo vendor) |
| DT | DTB/DTO de Moto en `vendor_boot` (no están en el árbol) | reutiliza el **DT 6.1 de fogos**; el árbol 6.18 solo trae `sm6375.dtsi` y la Sony murray |
| Módulos | 218 `.ko` en `/vendor/lib/modules` (366 cargados), vermagic `6.1.145-android14-11-16062-g318114d022c2` | 179 opciones `=m` en `configs/fogos.config` |
| Toolchain | clang r547379 (clang 20), `LLVM_IAS=1` | clang r596125 + Rust 1.91.1 |
| Estado | estable, en uso diario | **r4: arranca Android, pero con lag, audio muerto y calentamiento**; r5 (WALT) pendiente de probar |

Diferencias de fondo que no se pueden “parchear”:

- **Scheduler:** malmo usa **CFS + CASS** (`CONFIG_SCHED_CASS=y`) + PELT 16 ms + parches Sultan.
  6.18 es **EEVDF** de mainline; la rama `port/6.1-parity` precisamente intenta *recuperar* en 6.18
  el comportamiento que tu 6.1 ya tiene (CASS, `TTWU_QUEUE` off, `CACHE_HOT_BUDDY` off, coste de
  migración 0, etc.). Es el sentido contrario al que te interesa.
- **WALT:** en malmo es un módulo in-tree (`CONFIG_SCHED_WALT=m`). En 6.18 es un módulo *externo*
  del repo vendor que necesitó un contrato nuevo (`android_arch_task_struct_size=1280`).
- **KMI:** android14-11 vs android17-6. No hay compatibilidad de ABI.

---

## 2. Los cuatro bloqueos (con evidencia)

### B1. Los módulos vendor de malmo no cargan en 6.18 (ABI/KMI)

Tus módulos son binarios compilados contra 6.1 (`modinfo` del propio móvil):

```
6.1.145-android14-11-16062-g318114d022c2 SMP preempt mod_unload modversions aarch64
```

Con `CONFIG_MODVERSIONS=y` (tu caso) el **string de release del vermagic no se compara** — el
kernel solo compara la parte final (`SMP preempt mod_unload modversions aarch64`); por eso tus
módulos stock cargan en tu kernel `-Mantecado` aunque el release no coincida (366 módulos cargados).
Lo que sí se compara es el **CRC de cada símbolo** (`check_version`). Los CRC y las estructuras
(`task_struct`, `struct file`, `rq`, `mm_struct`, hooks `android_rvh_*`…) cambian entre 6.1 y 6.18:
un módulo de 6.1 contra un kernel 6.18 falla con *“disagrees about version of symbol …”* o
*“Unknown symbol …”*.

Muestra de dependencias reales (módulos sacados del móvil):

| Módulo | Símbolos indefinidos |
|---|---|
| `moto_sched.ko` | 82 (14 hooks `android_rvh/vh_*` de scheduler, rwsem, mutex) |
| `msm_drm.ko` | 651 |

Aunque 6.18 conserva **13 de esos 14 hooks** (falta `android_vh_record_pcpu_rwsem_time_early`), eso
no basta: el CRC de cada símbolo se calcula a partir de su firma y de los tipos que usa, y GKI solo
garantiza su estabilidad **dentro de una misma generación KMI** (android14-11 ≠ android17-6). El
propio port de fogos tuvo que desactivar
`CONFIG_TRIM_UNUSED_KSYMS` y añadir exports para que sus módulos enlazaran: señal de que esto no
sale gratis.

### B2. No hay fuente vendor de malmo para recompilar

La publicación OSS de Moto 6.1 para malmo (`kernel-msm-MMI-W1UOS36H.35-39-7`) y el repo
`kernel_motorola_sm6375-6.1` contienen **solo la parte GKI** (+ `techpack/audio`). No hay:

- `drivers/input/touchscreen/focaltech_v3_4` (tu táctil) → 0 referencias
- `techpack/camera` (tu `camera.ko`) → no existe el directorio
- `techpack/display` / `msm_drm` de malmo → no existe
- `mmi_charger`, `sc8541_mmi_iio`, `cw2217`, etc. → no existen

Es decir: **no puedes reconstruir ni un solo módulo vendor de malmo**. Cualquier kernel nuevo
(distinto de 6.1.145) deja el móvil sin pantalla, táctil, cámara, carga… sin posibilidad de
arreglarlo desde fuente.

### B3. El repo 6.18 no soporta malmo

- `arch/arm64/configs/`: solo `gki_defconfig` + `fogos_gki.fragment` (más fragmentos genéricos).
  No hay `malmo` en ningún config.
- `arch/arm64/boot/dts/qcom/`: solo `sm6375.dtsi` + `sm6375-sony-xperia-murray-pdx225.dts`.
  **No hay DTS de malmo** (ni de fogos: el port reutiliza el DT 6.1 de fogos).
- Repo vendor: `configs/fogos.config` y `fogos-make.config`; comentario literal “fogos/bangkk/rhodep”.
  Drivers táctiles portados: `chipone_tddi_v2_mmi`, `ilitek_v3_mmi`. **`focaltech`: 0 referencias.**
  Tampoco hay `sc8541` ni `cw2217`.
- Lo que sí está: `techpack/display`, `techpack/camera`, `techpack/audio`, `motorola/*`,
  `goodix_fod_mmi`, `fs1815`, `aw882xx`, `tas2560`, `mmi_charger`.

### B4. El port de referencia no está terminado ni estable

Del propio repo (`SOURCE_REVISION.json` y `FOGOS_PORT.md`):

- `state: r4: Android boot confirmed by user; lag, audio and heating unresolved`
- r5 (WALT) “device testing remains pending”, con contrato de arranque nuevo
  (`android_arch_task_struct_size=1280`)
- “Vendor drivers are maintained in the matching private vendor repository”
- shims propios en el kernel para que el vendor viejo compile: `FOGOS_LEGACY_AUDIO`,
  `INTERCONNECT_FOGOS_LEGACY`, `TRIM_UNUSED_KSYMS` off

Un port que aún no resuelve audio ni calentamiento en **su** dispositivo no es una base para malmo.

---

## 3. Qué hay realmente en 6.18 que malmo no tenga

Casi todo lo “de rendimiento” es *parity*: la rama `port/6.1-parity` (49 ficheros) mete en 6.18 lo
que el kernel 6.1 de Moto ya traía. Comparado con tu rama `malmo-opt-20261130`:

| Mejora | En 6.18 | En tu 6.1 | Veredicto |
|---|---|---|---|
| CASS (`sched/cass.c`) | portado en `port/6.1-parity` | **sí** (serie completa + fixes) | ya lo tienes |
| PELT half-life 16 ms | revert/parity | **sí** (`6463c9f6c`) | ya lo tienes |
| `TTWU_QUEUE` off, `CACHE_HOT_BUDDY` off, migración 0 | parity | **sí** | ya lo tienes |
| Sultan: no migrar tarea sola, orden ascendente, etc. | parity | **sí** | ya lo tienes |
| EEVDF / NEXT_BUDDY / latency-nice | sí (6.18) | no (CFS+CASS) | **no portable** |
| schedutil (margen de latencia, reintento) | sí | distinto en 6.1 | backport medio, riesgo alto |
| WALT | módulo externo r5 | módulo in-tree | n/a |
| `mm: kswapd` (6.18 mainline) | sí | no | backport grande, poca ganancia |
| `cx_ipeak` Blair | driver vendor nuevo | n/a | solo si se hace el port |
| techpack display/camera/touch | vendor 6.18 | **solo binarios** | **no viable sin port** |

Conclusión: el 6.18 **no te adelanta** en lo que ya optimizaste; su valor es ser un *mapa* de lo que
hay que tocar para correr un kernel moderno con el vendor de Moto.

---

## 4. Lo que SÍ es viable (verificado)

Backports pequeños al Image 6.1. Aplicabilidad comprobada con `git apply --check` contra tu árbol
`oss-kernel` (6.1.182). **No compilado**: falta build/prueba en dispositivo.

| # | Parche (origen `port/6.1-parity`) | Aplica en 6.1 | Riesgo | Comentario |
|---|---|---|---|---|
| 1 | `kernel/power/process.c`: freeze timeout 20 s → **1 s** | **sí, limpio** | bajo | suspensión fallida se recupera antes |
| 2 | `drivers/android/binder.c`: `binder_debug()` a stub salvo `DEBUG` | **sí, limpio** | bajo | quita llamadas de log del hot path de binder |
| 3 | `include/linux/cpuidle.h`: no entrar en idle si `need_resched()` | no (contexto distinto) | bajo | **adaptable a mano** (macro reubicada en 6.1) |
| 4 | `drivers/dma-buf/sync_file.c`: quitar nombres de debug del ioctl | cabecera sí; `.c` no | medio | rework: 6.1 aún tiene `sync_file_get_name()` |
| 5 | `fs/mbcache.c`: reserva de entradas (speedup) | no | medio | rework del bloque de creación |
| 6 | `uid_sys_stats`: spinlock → rt_mutex | no | medio | módulo de 6.1 con otra estructura |
| 7 | `fs/proc/task_mmu.c`, SELinux, BPF: micro-optimizaciones | no | medio | rework; ganancia marginal |
| 8 | `arch/arm64/.../lse.h`: usar LSE siempre | no | **alto** | no recomendable: rompe el fallback LL/SC y KVM |

Comandos usados (reproducibles):

```bash
cd ~/malmo-kbuild/oss-kernel
git apply --check /ruta/parity-patches/kernel__power__process.c.patch   # OK
git apply --check /ruta/parity-patches/drivers__android__binder.c.patch # OK
```

Ninguno de estos parches viene de la parte “6.18” del repo: son arrastres de kernels 5.4/6.1 que a
tu árbol le faltan. Son mejoras de milisegundos, no un cambio de escalón.

---

## 5. Si aun así quieres 6.18 en malmo (plan realista)

No es imposible —malmo es blair, igual que fogos— pero es un proyecto, no un flash:

1. **Esperar** a que el port de fogos cierre audio/calor/lag (r5+).
2. **Partir del repo vendor 6.18** y añadir un `configs/malmo.config`.
3. **Portar drivers de malmo** que no están: `focaltech_v3_4` (táctil), panel DSI de malmo,
   sensores/flash de cámara, `sc8541`/`cw2217` (carga), amplificador de audio, huella.
   La única fuente disponible hoy es el árbol **5.4** de Moto (público), que sí trae esos drivers;
   habría que portarlos a 6.18 como se hizo con ilitek/chipone.
4. **DT:** conservar el DT 6.1 de malmo (como hace fogos) y verificar bindings; si no, portar el DTS.
5. **KMI/shims:** `TRIM_UNUSED_KSYMS` off, hooks `android_rvh_*` que falten, contrato de
   `task_struct` para WALT.
6. **Validar por fases:** arranque → pantalla → táctil → USB/UFS → radio → audio → cámara → energía.

Esfuerzo estimado: **semanas** de trabajo especializado, con riesgo alto y sin garantía de que el
vendor de Moto (blobs de cámara/audio) acepte el kernel nuevo. Hoy no hay ni fuente vendor de
malmo ni drivers portados.

---

## 6. Recomendación

1. **Quédate en 6.1.182** (`malmo-opt-20261130`) y aplica, como mucho, los backports 1–3 de §4;
   mide con `perf`/batería antes y después.
2. **No flashes** un boot 6.18 en malmo: sin DT ni módulos vendor para malmo, el resultado esperable
   es bootloop sin pantalla ni táctil.
3. **Sigue el repo 6.18 como referencia**, no como base: su rama `port/6.1-parity` es una lista de
   trabajo de todo lo que hay que adaptar para pasar un vendor de Moto a un kernel nuevo. Si algún
   día quieres malmo en 6.18, ese es el punto de partida.
4. El repo 5.4 de `Moto-Sedona` que enviaste antes está todavía más lejos (QGKI 5.4, devices
   holi/blair de 2023-24); tampoco es base para malmo.

---

## 7. Verificación realizada

| Comprobación | Resultado |
|---|---|
| `adb shell uname -a` | `6.1.145-Mantecado #6 … clang 20` |
| `modinfo -F vermagic moto_sched.ko` | `6.1.145-android14-11-16062-g318114d022c2 … modversions` |
| `lsmod` / `/vendor/lib/modules` | 366 cargados / 224 ficheros |
| `.config` del móvil | `MODVERSIONS=y`, `MODULE_SIG_FORCE` off, `SCHED_CASS=y`, `SCHED_WALT=m`, `HZ=250`, `LTO_NONE`, `CFI_CLANG` |
| Fuente Moto 6.1 | sin `techpack/camera`, `techpack/display`, táctil mmi, `mmi_charger`; solo `techpack/audio` |
| 6.18 `Makefile` | `6.18.33`, nombre `Baby Opossum Posse` |
| 6.18 DTS | solo `sm6375.dtsi` + Sony murray |
| 6.18 vendor | 179 `=m`; chipone/ilitek sí; focaltech/sc8541/cw2217 no |
| 6.18 estado | r4 arranca con lag/audio/calor; r5 pendiente |
| Parches parity → 6.1 | 2 aplican limpio, 1 adaptable, 5 requieren rework |

### Anexo: rutas locales

- Kernel malmo (trabajo): `~/malmo-kbuild/oss-kernel` (rama `malmo-opt-20261130`, 6.1.182)
- Fuente OSS 6.1.145: `~/Descargas/kernel-msm-MMI-W1UOS36H.35-39-7`
- Repo 6.18 clonado: `~/Documentos/deepseek-harness/default-workspace/sedona-ref/sedona-6.18`
- Repo vendor 6.18 clonado: `…/sedona-ref/vendor-6.18`
- Parches parity divididos: `…/sedona-ref/parity-patches/`
