# Compatibilidade dos 27 Motores no Android (ARM64 / API 36)

Todos os 19 cores Libretro nativos abaixo foram verificados dentro de `lib/arm64-v8a/` do APK assinado (além dos launchers externos no Android para consoles Next-Gen/PC):

| Sistema | Motor | Tipo Android | Biblioteca ARM64 (`lib/arm64-v8a/`) | BIOS Obrigatória | Status |
|---|---|---|---|---|---|
| NES / FDS | FCEUmm | Libretro | `libfceumm_libretro_android.so` | Não | 🟢 FUNCIONAL |
| SNES | Snes9x | Libretro | `libsnes9x_libretro_android.so` | Não | 🟢 FUNCIONAL |
| Game Boy / Color | Gambatte | Libretro | `libgambatte_libretro_android.so` | Não | 🟢 FUNCIONAL |
| Game Boy Advance | mGBA | Libretro | `libmgba_libretro_android.so` | Não (Opcional) | 🟢 FUNCIONAL |
| Virtual Boy | Beetle VB | Libretro | `libmednafen_vb_libretro_android.so` | Não | 🟢 FUNCIONAL |
| Nintendo 64 | Mupen64Plus-Next | Libretro GLES3 | `libmupen64plus_next_gles3_libretro_android.so` | Não | 🟢 FUNCIONAL |
| Nintendo DS | melonDS | Libretro | `libmelonds_libretro_android.so` | Não (Opcional) | 🟢 FUNCIONAL |
| Nintendo 3DS | Citra / Azahar | Libretro GLES3 + Launcher | `libcitra_libretro_android.so` | Não | 🟢 FUNCIONAL |
| GameCube / Wii | Dolphin | Libretro GLES3 | `libdolphin_libretro_android.so` | Não | 🟡 PARCIAL |
| Mega Drive / SMS / GG / CD | Genesis Plus GX | Libretro | `libgenesis_plus_gx_libretro_android.so` | Não (Sega CD opcional) | 🟢 FUNCIONAL |
| Sega 32X | PicoDrive | Libretro | `libpicodrive_libretro_android.so` | Não | 🟢 FUNCIONAL |
| Sega Saturn | Beetle Saturn | Libretro | `libmednafen_saturn_libretro_android.so` | **Sim** | 🔵 BLOQUEADO (sem BIOS no teste) |
| Dreamcast | Flycast | Libretro GLES | `libflycast_libretro_android.so` | Não (Opcional) | 🟢 FUNCIONAL |
| PlayStation 1 | PCSX-ReARMed | Libretro (HLE) | `libpcsx_rearmed_libretro_android.so` | Não (Opcional) | 🟢 FUNCIONAL |
| PlayStation 2 | Play! / NetherSX2 | Libretro + Launcher | `libplay_libretro_android.so` | Sim (PCSX2) / Não (Play!) | 🟡 PARCIAL |
| PSP | PPSSPP | Libretro GLES | `libppsspp_libretro_android.so` | Não | 🟢 FUNCIONAL |
| Atari 2600 | Stella | Libretro | `libstella_libretro_android.so` | Não | 🟢 FUNCIONAL |
| Atari 7800 | ProSystem | Libretro | `libprosystem_libretro_android.so` | Não | 🟢 FUNCIONAL |
| Neo Geo Pocket / Color | Beetle NeoPop | Libretro | `libmednafen_ngp_libretro_android.so` | Não | 🟢 FUNCIONAL |
| Nintendo Switch | Eden / Citron / Kenji-NX | Launcher Externo Android | App externo (`AndroidExternalLauncher`) | Sim (chaves no app externo) | 🟡 PARCIAL (depende de app externo) |
| PlayStation 3 | RPCSX / aPS3e | Launcher Externo Android | App externo (`AndroidExternalLauncher`) | Sim (firmware no app externo) | 🟡 PARCIAL (depende de app externo) |
| Wii U | Cemu Android | Launcher Externo Android | App externo (`AndroidExternalLauncher`) | Não | 🟡 PARCIAL (depende de app externo) |
| PlayStation Vita | Vita3K Android | Launcher Externo Android | App externo (`AndroidExternalLauncher`) | Sim (firmware no app externo) | 🟡 PARCIAL (depende de app externo) |
