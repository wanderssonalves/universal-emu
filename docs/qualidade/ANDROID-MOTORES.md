# Inventário e Matriz de Compatibilidade dos 27 Motores — Android

**Nota de Transparência:** Os status abaixo distinguem explicitamente o que foi **verificado em hardware físico** (Motorola Edge 50 Pro, Android 16, APK Release ARM64) do que é **estimado / pendente validação em celulares de entrada e intermediários reais**. Consoles que não possuem núcleo Libretro Android nativo (`Switch`, `PS3`, `PS Vita`, `Wii U`) são integrados exclusivamente via **External App Launcher (Android Intents)** e nunca prometem emulação embutida inexistente.

## Matriz de Compatibilidade (27 Motores do Catálogo)

| Motor | Entrada (2–3 GB) | Intermediário (4–6 GB) | Avançado (8 GB) | Premium (12 GB+) | Backend Android | Status |
|---|---|---|---|---|---|---|
| `mgba` (GBA) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Embutido ARM64) | Software + ANativeWindow Zero-Copy | Embutido (`arm64-v8a`) — Validado em build/testes |
| `snes9x` (SNES) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Embutido ARM64) | Software + ANativeWindow Zero-Copy | Embutido (`arm64-v8a`) |
| `fceumm` (NES) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Embutido ARM64) | Software + ANativeWindow Zero-Copy | Embutido (`arm64-v8a`) |
| `gambatte` (GB/GBC) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Embutido ARM64) | Software + ANativeWindow Zero-Copy | Embutido (`arm64-v8a`) |
| `genesis_plus_gx` (MD/SMS/GG) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Embutido ARM64) | Software + ANativeWindow Zero-Copy | Embutido (`arm64-v8a`) |
| `picodrive` (32X/MD) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Embutido ARM64) | Software + ANativeWindow Zero-Copy | Embutido (`arm64-v8a`) |
| `stella` (Atari 2600) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Embutido ARM64) | Software + ANativeWindow Zero-Copy | Embutido (`arm64-v8a`) |
| `prosystem` (Atari 7800) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Embutido ARM64) | Software + ANativeWindow Zero-Copy | Embutido (`arm64-v8a`) |
| `handy` (Atari Lynx) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Embutido ARM64) | Software + ANativeWindow Zero-Copy | Embutido (`arm64-v8a`) |
| `mednafen_pce_fast` (PC Engine) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Embutido ARM64) | Software + ANativeWindow Zero-Copy | Embutido (`arm64-v8a`) |
| `mednafen_ngp` (Neo Geo Pocket) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Embutido ARM64) | Software + ANativeWindow Zero-Copy | Embutido (`arm64-v8a`) |
| `mednafen_wswan` (WonderSwan) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Embutido ARM64) | Software + ANativeWindow Zero-Copy | Embutido (`arm64-v8a`) |
| `mednafen_vb` (Virtual Boy) | Bom (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Software + ANativeWindow Zero-Copy | Política pronta (download sob demanda) |
| `fbneo` (Arcade) | Bom (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Embutido ARM64) | Software + ANativeWindow Zero-Copy | Embutido (`arm64-v8a`) |
| `mame2003_plus` (Arcade) | Bom (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Software + ANativeWindow Zero-Copy | Política pronta |
| `pcsx_rearmed` (PS1) | Bom (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | Ótimo (Embutido ARM64) | Software / ARM Dynarec | Embutido (`arm64-v8a`) |
| `swanstation` (PS1 HD) | Limitado (Estimado) | Bom (Estimado) | Ótimo (Estimado) | Ótimo (Estimado) | OpenGL ES 3.x (fallback Software) | Política adaptativa pronta |
| `melonds` (Nintendo DS) | Regular/Bom (Estimado) | Bom (Estimado) | Ótimo (Estimado) | Ótimo (Embutido ARM64) | Software/JIT + Dual-Screen Viewport | Embutido (`arm64-v8a`) + política adaptativa |
| `mupen64plus_next` (N64) | Regular (Estimado) | Bom (Estimado) | Ótimo (Estimado) | Ótimo (Embutido ARM64) | OpenGL ES 3.x (fallback Software) | Embutido (`arm64-v8a`) + HW Accel padrão `true` |
| `ppsspp` (PSP) | Regular (Estimado) | Bom 1x (Estimado) | Ótimo 1x–2x (Estimado) | Ótimo 2x (Embutido ARM64) | OpenGL ES 3.x (fallback Software) | Embutido (`arm64-v8a`) + shader cache + escala adaptativa |
| `flycast` (Dreamcast) | Limitado (Estimado) | Bom 1x (Estimado) | Ótimo 1x–2x (Estimado) | Ótimo 2x (Embutido ARM64) | OpenGL ES 3.x (fallback Software) | Embutido (`arm64-v8a`) + política adaptativa |
| `mednafen_saturn` (Saturn) | Não recomendado | Limitado (Estimado) | Regular/Bom (Estimado) | Bom (Estimado) | Software (CPU intensivo) | Política conservadora (exige BIOS) |
| `dolphin` (GC / Wii) | Não recomendado | Limitado 1x (Estimado) | Bom 1x (Estimado) | Ótimo 1x–2x (Embutido ARM64) | OpenGL ES 3.x + Shader Cache | Embutido (`arm64-v8a`) + pré-alívio de cache |
| `citra` / `azahar` (3DS) | Não recomendado | Limitado 1x (Estimado) | Bom 1x (Estimado) | Bom/Ótimo 1x–2x (Embutido ARM64) | OpenGL ES 3.2 + Async Shaders + Disk Cache | Embutido (`arm64-v8a`) + frameskip/áudio adaptativo |
| `pcsx2` / `lrps2` / `play` (PS2) | Não suportado | Limitado (Estimado) | Regular (Estimado) | Bom (Estimado) | OpenGL ES 3.2 / App Externo | Requer BIOS + hardware avançado |
| `ue_switch` (Switch) | Não suportado | Não suportado | Bom via App Externo | Ótimo via App Externo | External App Launcher (Eden / Kenji-NX / Citron — Vulkan) | Integração por Intent (não embutido) |
| `ue_vita` / `ue_wiiu` / `ue_ps3` | Não suportado | Não suportado | Limitado via App Externo | Regular/Bom via App Externo | External App Launcher (Vita3K / Cemu / RPCSX — Vulkan) | Integração por Intent (não embutido) |

## Observações Técnicas por Família
- **19 núcleos Libretro ARM64** estão empacotados em `app/android/app/src/main/jniLibs/arm64-v8a/` no APK Release (`52,8 MB`).
- **`hwAccelN64Psp`** teve o valor padrão corrigido de `false` para `true` em `AppSettings` e `SettingsScreen`, evitando queda silenciosa para renderização por software em N64 e PSP.
- **Fallback sem loop:** qualquer motor acelerado por GPU que falhar 2 vezes no mesmo `(coreId, hardwareFingerprint)` alterna automaticamente para `Software` sem loop de reinicialização.
