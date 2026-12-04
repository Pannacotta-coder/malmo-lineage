# Lista de apps Moto para portar a malmo (A17)

**27 nov 2026** · Fuente: catálogo del dump A17 (`MALMO-A17-PORT-COMPLETO.md` §6/§8/§9)
+ stock malmo (`~/malmo-dump/fw_copy`).

---

## 1. Ya integradas en la ROM

| App | Paquete | Estado |
|---|---|---|
| Moto Actions | `com.motorola.actions` | En ROM (`hardware/motorola/packages/MotoActions`) |
| Moto Camera 4 | `com.motorola.camera3` | En ROM (paquete comunidad, `TARGET_MOTCAMERA4 := malmo`) |
| Dolby Atmos (DAP/DVL) | `hardware/dolby` + DolbyUI | En ROM, verificado |
| Battery/health en Ajustes | — | Parcial (`BatteryCycleCountPreferenceController`) |

---

## 2. Viables sin framework Moto (empezar por aquí)

| App | Paquete | Dónde está el APK | Notas |
|---|---|---|---|
| **MotoLiveWallpaper3** | `com.motorola.livewallpaper3` | **Stock malmo**: `fw_copy/system_ext/priv-app/MotoLiveWallpaper3/` | Ya extraído; trae XML de permisos en stock |
| **MotoScreenshotEditor** | `com.motorola.screenshoteditor` | **Stock malmo**: `fw_copy/product/priv-app/MotoScreenshotEditor/` | minSdk 37, pide `DUMP` + `motosignature`; ya extraído |
| MotoPrint | — | No aparece en el dump | Solo si se consigue el APK |
| Paquetes de iconos | varios | — | Sin dependencias de framework |

APKs extraídos en `/tmp/ports/`:
- `MotoLiveWallpaper3.apk` (104 KB)
- `MotoScreenshotEditor.apk` (4.1 MB)

---

## 3. Catálogo completo del stock A17 (marvel)

### 3.1 Moto app / gestos / personalización
| Directorio | Paquete | App |
|---|---|---|
| MotoAppUIRefresh | `com.motorola.moto` | Moto |
| MotoActions | `com.motorola.actions` | Moto Actions and Gestures |
| ActionCore | `com.motorola.actioncore` | Moto Action Core |
| MotoOm | `com.motorola.om` | Moto Unplugged |
| Personalize | `com.motorola.personalize` | Personalize |
| MotoSmartMode | `com.motorola.smartmode` | Smart Zone |
| MotoJournal | `com.motorola.journal` | Notes |
| MotoLiveWallpaper3 | `com.motorola.livewallpaper3` | Interactive wallpapers |
| MotoScreenshotEditor | `com.motorola.screenshoteditor` | ScreenshotEditor |
| MotColorTone | `com.motorola.camera.ai.colortone` | Moto Signature Style |
| GestureNavigationTutorial | `com.motorola.gesture` | Gesture Navigation Tutorial |
| AvatarPicker | `com.android.avatarpicker` | Choose a picture (AOSP) |

### 3.2 Cámara / pantalla
| Directorio | Paquete | App | Veredicto |
|---|---|---|---|
| MotCamera5 | `com.motorola.camera5` | Camera | **No**: libs marvel/SD6475 |
| MotoLights | `com.motorola.motolights` | Luz de aviso Moto | Investigar |
| MotoTaskBar | `com.motorola.systemui.desk` | DesktopSystemUI | Depende de SystemUI |
| MotoFreeForm | `com.motorola.freeform` | Sidebar | Depende de framework |
| MotoDesktopCore | `com.motorola.mobiledesktop.core` | Smart Connect Engine | Depende de framework |

### 3.3 Seguridad / empresa
| Directorio | Paquete | App | Notas |
|---|---|---|---|
| MotoSecurityHub | `com.motorola.securityhub` | Moto Secure | Priv-app + motosignature |
| MotoSecureCore | `com.motorola.motosecurecore` | App lock | Priv-app |
| MotoSecureVault | — | Caja fuerte | Priv-app |
| MotoSecurityHubExt | — | Extensión hub | — |
| MotoFaceUnlock | `com.motorola.faceunlock` | Face unlock (TEE) | Requiere HAL/TEE |
| MotoThinkUEM | `com.motorola.enterprise.service` | Thinkshield-MM | MDM |
| SYSdll | `co.sitic.pp` | sysDLL | Terceros |

### 3.4 Audio
| Directorio | Paquete | App | Notas |
|---|---|---|---|
| MotoMultiVolume | — | Panel volumen múltiple | — |
| MotoSstSoundService | `com.motorola.sstservice` | Spatial Sound | **No** para Dolby |
| MotoBtAptxMode | `com.bluetooth.aptxmode` | Bluetooth audio | Depende de BT stack |
| MotoDolbyDax3 | `com.motorola.dolby.dolbyui` | Dolby Atmos UI | Investigar; necesita `daxService` |

### 3.5 Batería / rendimiento
| Directorio | Paquete | App | Notas |
|---|---|---|---|
| BatteryCare | `com.motorola.batterycare` | Battery care | Priv-app + firma |
| MotoCare | `com.motorola.motocare` | Device Care | Priv-app |
| MotoAppForecast | `com.motorola.appforecast` | Performance | Priv-app |

### 3.6 Sistema / servicios
| Directorio | Paquete | App |
|---|---|---|
| SettingsMoto | `com.motorola.settings` | Settings Moto |
| MotorolaSettingsProvider | — | Provider ajustes Moto |
| MotoAccount | — | Moto Account |
| MotoInstaller | — | Moto Installer |
| MotoMigrateAssist | — | Migrate Services |
| MotoIotService | `com.motorola.iotservice` | Moto Iot (Buds) — **No** |
| MotoSmart5G | `com.motorola.smart5g` | Smart 5G — Investigar |
| MotoWifiMetrics | `com.motorola.wifi.motowifimetrics` | Telemetría Wi-Fi — **No** |
| GuideMe | `com.motorola.genie` | Device Help |
| MotoHelp | — | Feedback |
| MotoFeedbackAssistant | — | Feedback Assistant |
| Qira | `com.lenovo.qira` | Motorola Qira |
| QuantumCore | `com.lenovo.qiracore` | Qira Core |

---

## 4. Bloat (no portar)

`GlanceSpacesMotorola` (Glance), `MotorolaIgnite` (`com.dti.motorola`),
`AppCloudOobeMotorolaStub`, `EtalaseAppsMarvel`, `KompasdotcomMarvel`, `VisionPlusMarvel`,
Facebook/TikTok y apps de operador (`TelcelContainer`, `ClaroIgnite`, `VZW*`, `TMOConfig`, `Orange*`).

---

## 5. Resumen de decisión

- **Portar ya (bajo riesgo):** `MotoLiveWallpaper3`, `MotoScreenshotEditor`.
- **Investigar:** `MotoLights`, `MotoDolbyDax3`, `MotoSmart5G`.
- **Descartar:** `MotCamera5`, `MotoSstSoundService`, `MotoIotService`, `MotoWifiMetrics`.
- **Alto esfuerzo (priv-app/firma/providers):** Moto Secure, Battery Care, Moto App, Personalize, Moto Care.
