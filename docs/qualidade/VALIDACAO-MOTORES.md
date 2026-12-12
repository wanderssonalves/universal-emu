# Validação dos motores no Windows x64

Rodada de 12 de dezembro de 2026. Os 27 motores do catálogo foram encontrados na instalação Desktop. Todos são PE x64, carregaram com as dependências presentes nesta máquina, exportam os 20 símbolos obrigatórios inspecionados e retornaram `retro_api_version = 1`. Esse teste cobre a carga do binário. Os resultados de jogo estão na [matriz de gameplay](TESTES-GAMEPLAY.md).

| Binário no Desktop | Motor do catálogo | Carga e ABI |
| --- | --- | --- |
| `fceumm_libretro.dll` | `fceumm` | OK |
| `snes9x_libretro.dll` | `snes9x` | OK |
| `gambatte_libretro.dll` | `gambatte` | OK |
| `mgba_libretro.dll` | `mgba` | OK |
| `mednafen_vb_libretro.dll` | `mednafen_vb` | OK |
| `mupen64plus_next_libretro.dll` | `mupen64plus_next` | OK |
| `melonds_libretro.dll` | `melonds` | OK |
| `citra_libretro.dll` | `citra` | OK |
| `dolphin_libretro.dll` | `dolphin` | OK |
| `genesis_plus_gx_libretro.dll` | `genesis_plus_gx` | OK |
| `picodrive_libretro.dll` | `picodrive` | OK |
| `mednafen_saturn_libretro.dll` | `mednafen_saturn` | OK |
| `flycast_libretro.dll` | `flycast` | OK |
| `pcsx_rearmed_libretro.dll` | `pcsx_rearmed` | OK |
| `pcsx2_libretro.dll` | `pcsx2` | OK |
| `ppsspp_libretro.dll` | `ppsspp` | OK |
| `stella_libretro.dll` | `stella` | OK |
| `prosystem_libretro.dll` | `prosystem` | OK |
| `handy_libretro.dll` | `handy` | OK |
| `mednafen_pce_fast_libretro.dll` | `mednafen_pce_fast` | OK |
| `mednafen_ngp_libretro.dll` | `mednafen_ngp` | OK |
| `mednafen_wswan_libretro.dll` | `mednafen_wswan` | OK |
| `fbneo_libretro.dll` | `fbneo` | OK |
| `rpcs3_libretro.dll` | `ue_ps3` | OK |
| `vita3k_libretro.dll` | `ue_vita` | OK |
| `cemu_libretro.dll` | `ue_wiiu` | OK |
| `ue_switch_libretro.dll` | `ue_switch` | OK |

Os catálogos do projeto foram comparados antes e depois da inclusão de TMD e têm conteúdo idêntico. Os aliases dos três motores pesados foram respeitados na inspeção. Os relatórios históricos de [compatibilidade](COMPATIBILIDADE.md) e [benchmark](ANTES-DEPOIS.md) registram medições de builds anteriores.
