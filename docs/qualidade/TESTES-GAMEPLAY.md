# Evidências de execução

Frames distintos e telas de título foram classificados como vídeo. Os campos em aberto indicam ausência de evidência suficiente. Os probes usaram diretórios de teste para saves.

| Console | Jogo | Motor | Vídeo | Áudio | Controle | Gameplay | Save | Encerramento | Status |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Atari 2600 | Pac-Man | Stella | 719 frames visíveis no probe, labirinto animado na interface | — | Pausa e retomada no menu | — | Quick Resume carregou na interface | Voltou à biblioteca | 🟡 PARCIAL |
| Atari 7800 | — | ProSystem | — | — | — | — | — | — | ⚪ NÃO TESTADO |
| Atari Lynx | — | Handy | — | — | — | — | — | — | ⚪ NÃO TESTADO |
| NES | The Legend of Zelda | FCEUmm | 721 frames visíveis no probe | — | — | — | — | Normal no probe | 🟡 PARCIAL |
| NES | Super Mario Bros. 3 | FCEUmm | 722 frames visíveis no probe | — | — | — | — | Normal no probe | 🟡 PARCIAL |
| SNES | Donkey Kong Country | Snes9x | Renderização histórica, 90 callbacks após fechar Dolphin | — | — | — | — | 15 ms no probe após Dolphin | 🟡 PARCIAL |
| Game Boy | Pokémon Red | Gambatte | 717 frames visíveis no probe | — | — | — | — | Normal no probe | 🟡 PARCIAL |
| Game Boy Color | Pokémon Crystal | Gambatte | 575 frames visíveis no probe | — | — | — | — | Normal no probe | 🟡 PARCIAL |
| Game Boy Advance | Pokémon Emerald | mGBA | — | — | — | — | — | — | ⚪ NÃO TESTADO |
| Virtual Boy | — | Beetle VB | — | — | — | — | — | — | ⚪ NÃO TESTADO |
| Nintendo DS | Pokémon HeartGold | melonDS | Tela inicial animada na interface | — | Pausa e retomada no menu | — | — | — | 🟡 PARCIAL |
| Nintendo 3DS | Pokémon Y | Citra | — | — | — | — | — | — | ⚪ NÃO TESTADO |
| Nintendo 64 | Super Mario 64 | Mupen64Plus-Next | 375 frames visíveis e distintos, 640×240 | — | Pausa, retomada e reset no probe | — | Save e load retornaram sucesso no probe | 27 ms no probe | 🟡 PARCIAL |
| GameCube | Need for Speed: Most Wanted | Dolphin | Com `Sys` completo, 305 frames visíveis e 250 distintos em 640×528 na NKit original | — | — | — | — | Normal no probe | 🟡 PARCIAL |
| Wii | Super Mario Galaxy | Dolphin | 135 a 170 frames visíveis por ciclo | — | — | — | — | 10/10 ciclos na mesma bridge | 🟡 PARCIAL |
| Wii U | Super Mario 3D World | Cemu | Cemu 2.6 exibiu título e reportou 60 FPS em Vulkan | Backend de áudio inicializado | — | — | — | — | 🟡 PARCIAL |
| Switch | Pokémon Let's Go Pikachu | Ryujinx / UE Switch | — | — | — | — | — | — | ⚪ NÃO TESTADO |
| Switch | Pokémon Scarlet | Ryujinx / UE Switch | 1080p em benchmark anterior | — | — | — | — | Normal no benchmark anterior | ⚪ NÃO TESTADO |
| Switch | Pokémon Brilliant Diamond | Ryujinx / UE Switch | 1080p em benchmark anterior | — | — | — | — | Normal no benchmark anterior | ⚪ NÃO TESTADO |
| Switch | Pokémon Sword + atualizações e DLCs | Ryujinx / UE Switch | 1080p em benchmark anterior | — | — | — | — | Normal no benchmark anterior | ⚪ NÃO TESTADO |
| Mega Drive | Sonic The Hedgehog | Genesis Plus GX | 564 frames visíveis no probe | — | — | — | — | Normal no probe | 🟡 PARCIAL |
| Sega 32X | — | PicoDrive | — | — | — | — | — | — | ⚪ NÃO TESTADO |
| Saturn | Sonic R | Beetle Saturn | — | — | — | — | — | — | 🔵 BLOQUEADO |
| Dreamcast | Sonic Adventure 2 | Flycast | — | — | — | — | — | — | 🔵 BLOQUEADO |
| PlayStation 1 | Crash Bandicoot | PCSX-ReARMed | 134 frames visíveis no probe | — | — | — | — | Normal no probe | 🟡 PARCIAL |
| PlayStation 2 | Black | LRPS2 | — | — | — | — | — | A interface voltou à biblioteca após exibir a falta de BIOS | 🔵 BLOQUEADO |
| PlayStation 3 | GTA: San Andreas | RPCS3 | EBOOT carregado em modo headless | — | — | — | — | Limite do probe | 🟡 PARCIAL |
| PSP | God of War: Ghost of Sparta | PPSSPP | 54 imagens distintas, 480×270 | — | Pausa, retomada e reset no probe | — | Save e load retornaram sucesso no probe | 769 ms no probe | 🟡 PARCIAL |
| PS Vita | VitaForge (homebrew) | Vita3K | Executável abriu a interface e o VPK foi instalado pela CLI | — | — | — | — | — | 🟡 PARCIAL |
| PC Engine | — | Beetle PCE Fast | — | — | — | — | — | — | ⚪ NÃO TESTADO |
| Neo Geo Pocket | — | Beetle NeoPop | — | — | — | — | — | — | ⚪ NÃO TESTADO |
| WonderSwan | — | Beetle Cygne | — | — | — | — | — | — | ⚪ NÃO TESTADO |
| Arcade | — | FinalBurn Neo | — | — | — | — | — | — | ⚪ NÃO TESTADO |

Os 10 ciclos do Wii foram feitos sequencialmente. O próximo jogo iniciou no mesmo processo de teste. Métricas de 30 minutos, resposta de controle em gameplay, áudio, saves internos, rumble, Alt+Tab e alternância de modos gráficos do Switch continuam em aberto. Os dados históricos de desempenho do Switch estão em [ANTES-DEPOIS.md](ANTES-DEPOIS.md).
