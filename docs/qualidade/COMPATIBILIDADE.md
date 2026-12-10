# Matriz de Compatibilidade e Inventário Wave 0 — Universal Emu

**Data do Inventário:** 2026-12-10  
**Auditor:** Role H (`h-qa-auditor`)  
**Repositório:** `C:\Users\wande\.gemini\antigravity\scratch\universal-emu`  
**Instalação Desktop:** `C:\Users\wande\Desktop\Universal Emu`

---

## 1. Ambiente de Hardware e Toolchain (Wave 0)

| Componente | Versão / Especificação Exata |
|---|---|
| **Sistema Operacional** | Microsoft Windows 10 Home Single Language `10.0.19045` (Build `19045`) |
| **CPU** | 11th Gen Intel(R) Core(TM) i5-1135G7 @ 2.40GHz (4 cores, 8 threads) |
| **RAM** | 15.74 GB |
| **GPU Principal** | Intel(R) Iris(R) Xe Graphics — Driver `32.0.101.7088` (VRAM reportada: 2 GB) |
| **GPU Virtual** | MuMuPlayer Virtual Display Adapter — Driver `22.3.52.447` (VRAM: 0 GB) |
| **Flutter** | `3.50.2` (channel `stable`, revision `7ba05ddf9b`, Engine `30b324ad2b91dcbebcffcb12b29235730e06170e`, DevTools `2.61.0`) |
| **Dart** | `3.14.2` (stable, `windows_x64`) |
| **Rust (`rustc`)** | `1.100.1` (`20ddd0171` 2026-11-25) |
| **Cargo** | `1.100.1` (`3acc79c0c` 2026-11-05) |
| **MSVC** | Visual Studio 2022 BuildTools — `cl.exe` versão `14.44.35207` (`Hostx64\x64`) |
| **.NET SDK** | **Não instalado** (`No .NET SDKs were found`) |

---

## 2. Integridade de Binários e Catálogos (SHA-256 — Wave 0)

### `bridge.dll`
| Caminho | Tamanho (bytes) | SHA-256 | Observação |
|---|---:|---|---|
| `engine\target\release\bridge.dll` | 3.745.792 | `C2AC75F7C725851E96ED616495A88FB657C34EAD89E56F2E36A98D65305F6F32` | Build release atual do engine |
| `Desktop\Universal Emu\bridge.dll` | 3.745.792 | `C2AC75F7C725851E96ED616495A88FB657C34EAD89E56F2E36A98D65305F6F32` | Sincronizado com `engine\target\release` |
| `app\build\windows\x64\runner\Release\bridge.dll` | 3.514.880 | `4F7808E488108F7B860EC93D6977114440C427E291C7967909B1827DA08F6E90` | **Desatualizado** em relação ao `engine\target\release\bridge.dll` |

### `cores_catalog.json`
| Caminho | Tamanho (bytes) | SHA-256 | Observação |
|---|---:|---|---|
| `cores_catalog.json` (raiz) | 12.583 | `F3A829F125EF883C1E720E88EE901EC5E6DD990F373929C1D0B3D98D57FC3C37` | Catálogo principal (versão 2, 27 cores) |
| `app\assets\cores_catalog.json` | 12.583 | `F3A829F125EF883C1E720E88EE901EC5E6DD990F373929C1D0B3D98D57FC3C37` | Sincronizado com a raiz |
| `Desktop\Universal Emu\data\flutter_assets\assets\cores_catalog.json` | 12.583 | `F3A829F125EF883C1E720E88EE901EC5E6DD990F373929C1D0B3D98D57FC3C37` | Sincronizado com a raiz |

---

## 3. Inventário dos 27 Core DLLs (`Desktop\Universal Emu\cores\`)

> **Legenda de Status (critério estrito de evidência):**
> - `aprovado`: executado e validado com evidência reproduzível.
> - `falhou`: executado e apresentou erro/falha.
> - `não testado`: binário inventariado e verificado estaticamente, ainda sem teste de execução end-to-end nesta rodada.
> - `não aplicável`: não suportado na plataforma atual.

### Verificação de Aliases (Cemu, Vita3K, RPCS3, Switch)
Os 3 cores com IDs `ue_*` no catálogo possuem DLLs correspondentes com nomes de upstream e exportam os símbolos libretro padrão (`retro_init`, `retro_run`, `retro_get_system_info`), verificados via `dumpbin /EXPORTS`:
- `ue_wiiu` → `cemu_libretro.dll` (exporta `retro_init`, `retro_run`, `retro_get_system_info`)
- `ue_vita` → `vita3k_libretro.dll` (exporta `retro_init`, `retro_run`, `retro_get_system_info`)
- `ue_ps3` → `rpcs3_libretro.dll` (exporta `retro_init`, `retro_run`, `retro_get_system_info`)
- `ue_switch` → `ue_switch_libretro.dll` (exporta `retro_init`, `retro_run`, `retro_get_system_info`; build local, sem URL em `downloads`)

### Matriz Completa dos 27 Cores

| # | Catalog ID | Sistema | Arquivo DLL | Alias | BIOS | Tamanho (bytes) | SHA-256 | Status |
|---:|---|---|---|---|---|---:|---|---|
| 1 | `fceumm` | NES | `fceumm_libretro.dll` | Não | Não | 4.179.456 | `812BC1542AFC92F1556511E2FBE02552390606A4EB6E272F666315D4E2E8E0C8` | `não testado` |
| 2 | `snes9x` | Super Nintendo | `snes9x_libretro.dll` | Não | Não | 3.956.736 | `94A61763E3C98BB4598260FACFD7297356D6E4FE834CDDC1352F5AE476863CD8` | `não testado` |
| 3 | `gambatte` | Game Boy / Color | `gambatte_libretro.dll` | Não | Não | 4.137.001 | `2D8291DE15DF087505BC5D2EB82072A45A3FB2B9C0B6CC7787C9AA477DB1E046` | `não testado` |
| 4 | `mgba` | Game Boy Advance | `mgba_libretro.dll` | Não | Não | 3.045.973 | `D90365D5D6B779EFB1D45957B3DE76DEAAC0472C0ADB09A408B263F2687B2A75` | `aprovado` (20/20 ciclos open/close em `ANTES-DEPOIS.md`) |
| 5 | `mednafen_vb` | Virtual Boy | `mednafen_vb_libretro.dll` | Não | Não | 440.338 | `51FE8700392BD61301D8A7952BB5864DC587148B27C656406BF98577C5865D1A` | `não testado` |
| 6 | `mupen64plus_next` | Nintendo 64 | `mupen64plus_next_libretro.dll` | Não | Não | 8.383.093 | `827C2CCFC02E25B706A1FA3F982E02600B199AAEEF58D0AC2EB8E431D31055FA` | `não testado` |
| 7 | `melonds` | Nintendo DS | `melonds_libretro.dll` | Não | Não | 3.726.336 | `4ED5506E455DC231A3A40288317A6AE44B80AEC923FF8A96D6C10D10403B5319` | `não testado` |
| 8 | `citra` | Nintendo 3DS | `citra_libretro.dll` | Não | Não | 30.267.484 | `F795AC5FD61883C9DC674CB18594A0F9D457A97CD08097CB08C401705E01E7C7` | `não testado` |
| 9 | `dolphin` | GameCube / Wii | `dolphin_libretro.dll` | Não | Não | 18.736.060 | `6435B4446B140496444B088A719564C68E1DCE053F570233AFA56267ECAAAEA6` | `não testado` |
| 10 | `genesis_plus_gx` | Mega Drive / SMS / Sega CD | `genesis_plus_gx_libretro.dll` | Não | Não | 8.942.011 | `85EA862827D8D06B8D6266535B8F7803C159A67BE67C1478C414387D9E7A5931` | `não testado` |
| 11 | `picodrive` | Sega 32X | `picodrive_libretro.dll` | Não | Não | 2.086.451 | `171C4CCDADCE2E6908C4794986CEDB336E4F6C60F68C7E8DC621AEFF6694B7F3` | `não testado` |
| 12 | `mednafen_saturn` | Sega Saturn | `mednafen_saturn_libretro.dll` | Não | Sim | 8.072.333 | `A165F3BCF6D87E9B67719720D8CD17CFF2604D76C253E808245960D1EC99A584` | `não testado` |
| 13 | `flycast` | Sega Dreamcast | `flycast_libretro.dll` | Não | Não | 22.789.632 | `0A47DACEE43FC96FE73D3955AA258E814EEC6E56D693C80D9E16AF47980EA4B6` | `não testado` |
| 14 | `pcsx_rearmed` | PlayStation 1 | `pcsx_rearmed_libretro.dll` | Não | Não | 7.055.360 | `171B67A02606C02536730A9F0DC110C0BE63051E8889AA7214AE6E3069CF8C4F` | `não testado` |
| 15 | `pcsx2` | PlayStation 2 | `pcsx2_libretro.dll` | Não | Sim | 10.095.104 | `DB165FA00A2113AE984BB14B0A5BF34F459E8961C43344638A72F3EAF824D159` | `não testado` |
| 16 | `ppsspp` | PlayStation Portable | `ppsspp_libretro.dll` | Não | Não | 15.957.504 | `BDFDEC8A4E997723C1896A903597C93550562E620C772F5E6BE6B07A54707E76` | `não testado` |
| 17 | `stella` | Atari 2600 | `stella_libretro.dll` | Não | Não | 6.133.248 | `25C6B2E76F7DBD45D46F7B7B0764EA2D783A2196C79D8717F04F695DA8B378864A` | `não testado` |
| 18 | `prosystem` | Atari 7800 | `prosystem_libretro.dll` | Não | Não | 264.694 | `A38AF1E506B88F764EB2363040C049A9A3FB9A65CC1BE640898729CDF948878B` | `não testado` |
| 19 | `handy` | Atari Lynx | `handy_libretro.dll` | Não | Sim | 1.011.420 | `10324447C1377AE2BE59D422BD6512E7530DE62DA5112619F9366EDABE92C45B` | `não testado` |
| 20 | `mednafen_pce_fast` | PC Engine / TG-16 | `mednafen_pce_fast_libretro.dll` | Não | Não | 4.161.752 | `FC540F56BB9517B1C878776E5C5174DE0EA546E956B8FDF9DDEB7EE08D65BEE7` | `não testado` |
| 21 | `mednafen_ngp` | Neo Geo Pocket / Color | `mednafen_ngp_libretro.dll` | Não | Não | 502.638 | `1470E4B4778B5DCDF52FE06357DAD875AC6AAB7367439FDAD3CFDE335180AC47` | `não testado` |
| 22 | `mednafen_wswan` | WonderSwan / Color | `mednafen_wswan_libretro.dll` | Não | Não | 1.073.507 | `755C8E3E206925455C5E81D550F5E002A21D7FC7FB2752262DB6B011C16EA837` | `não testado` |
| 23 | `fbneo` | Arcade / Neo Geo | `fbneo_libretro.dll` | Não | Não | 69.360.099 | `1B7D1F80D25C8390DCBBE4DC9D76A74B48EAE5C8983EEF116E75D8277BBFC5DC` | `não testado` |
| 24 | `ue_ps3` | PlayStation 3 | `rpcs3_libretro.dll` | Sim (`ue_ps3` → `rpcs3`) | Sim | 108.762.112 | `FD5631832BBB0BBEF399C7052F94C5AB7EB1F26539A2CE1A601B9276836D1196` | `não testado` |
| 25 | `ue_vita` | PlayStation Vita | `vita3k_libretro.dll` | Sim (`ue_vita` → `vita3k`) | Sim | 34.704.896 | `947FAB2BF4F79D6AD2D1682B350BC5986A0B7DB015CDBEAE2880CFC52AF1AE37` | `não testado` |
| 26 | `ue_wiiu` | Wii U | `cemu_libretro.dll` | Sim (`ue_wiiu` → `cemu`) | Não | 30.312.143 | `6F55D302CE4B6FE53D5C5B6B6FFEE5A7A0C8A40B3C8CE063845C01B1AFF1E37E` | `não testado` |
| 27 | `ue_switch` | Nintendo Switch | `ue_switch_libretro.dll` | Não | Sim | 163.840 | `AC0DF38F038A0E6D985E4BC01B9D10E29383BC4ECCF4CE2029041AA1DE881F2C` | `aprovado` (6/6 execuções Release em `ANTES-DEPOIS.md`; save state não suportado por design) |

### Achados de QA no Diretório `cores/`
Foram encontrados 4 arquivos residuais de compilação junto às DLLs em `C:\Users\wande\Desktop\Universal Emu\cores\` (total de 31 arquivos em vez de 27):
- `adapter.obj` (15.150 bytes)
- `backend.obj` (331.942 bytes)
- `ue_switch_libretro.exp` (4.261 bytes)
- `ue_switch_libretro.lib` (8.050 bytes)

Esses artefatos intermediários não devem ser empacotados em releases finais.
