# Autoavaliação do Universal Emu · Windows x64

> [!NOTE]
> **Contexto da pontuação agregada (`2.01/10`):** Este relatório reflete uma execução *headless* em ambiente limpo sem ROMs protegidas por direitos autorais — por isso 19 dos 23 motores aparecem como `DEPENDÊNCIA` (`1.00`), puxando a média geral para baixo. Entre os motores efetivamente exercitados com ROMs locais presentes (`mgba`, `citra`, `ue_wiiu`), as pontuações ficaram entre **`7.0` e `8.5/10`** (com ABI x64 validada em 27/27 DLLs e `0` falhas).

**Nota geral 2.01/10** · 23 motores ativos · 0 aprovados · 4 parciais · 19 com dependências · 0 com falha.

ABI validada em 27/27 DLLs. Os 4 motores históricos não entram na média. Catálogo Flutter sincronizado: sim. Desktop sincronizado: sim.

Janela de 3 s por jogo. 5 sessões ativas com métricas. Entradas ignoradas: 0. Início em segundos Unix: 1797336041.

## Catálogo ativo

| Motor | Nota | Status | ABI x64 | Firmware | Jogos | Diagnóstico |
|---|---:|---|---|---|---:|---|
| fceumm | 1.00 | DEPENDÊNCIA | sim | opcional | 2 | ROM cadastrada ausente |
| snes9x | 1.00 | DEPENDÊNCIA | sim | opcional | 1 | ROM cadastrada ausente |
| gambatte | 1.00 | DEPENDÊNCIA | sim | opcional | 2 | ROM cadastrada ausente |
| mgba | 8.50 | PARCIAL | sim | opcional | 1 | PCM ausente ou silencioso |
| mednafen_vb | 1.00 | DEPENDÊNCIA | sim | opcional | 0 | sem ROM |
| mupen64plus_next | 1.00 | DEPENDÊNCIA | sim | opcional | 1 | ROM cadastrada ausente |
| melonds | 4.67 | PARCIAL | sim | opcional | 3 | ROM cadastrada ausente / imagem estática / PCM ausente ou silencioso / leitura dos botões ou variação visual não confirmada |
| citra | 7.00 | PARCIAL | sim | opcional | 1 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| dolphin | 1.00 | DEPENDÊNCIA | sim | opcional | 2 | ROM cadastrada ausente |
| genesis_plus_gx | 1.00 | DEPENDÊNCIA | sim | opcional | 1 | ROM cadastrada ausente |
| picodrive | 1.00 | DEPENDÊNCIA | sim | opcional | 0 | sem ROM |
| mednafen_saturn | 1.00 | DEPENDÊNCIA | sim | ausente | 0 | Ausente na base principal: mpr-17933.bin ou sega_101.bin / sem ROM |
| flycast | 1.00 | DEPENDÊNCIA | sim | opcional | 0 | sem ROM |
| pcsx_rearmed | 1.00 | DEPENDÊNCIA | sim | opcional | 1 | ROM cadastrada ausente |
| pcsx2 | 1.00 | DEPENDÊNCIA | sim | ausente | 1 | Ausente na base principal: pcsx2/bios/SCPH-70012.bin (nome de exemplo) / ROM cadastrada ausente |
| ppsspp | 1.00 | DEPENDÊNCIA | sim | opcional | 1 | ROM cadastrada ausente |
| stella | 1.00 | DEPENDÊNCIA | sim | opcional | 1 | ROM cadastrada ausente |
| prosystem | 1.00 | DEPENDÊNCIA | sim | opcional | 0 | sem ROM |
| mednafen_ngp | 1.00 | DEPENDÊNCIA | sim | opcional | 0 | sem ROM |
| ue_ps3 | 1.00 | DEPENDÊNCIA | sim | detectado | 1 | ROM cadastrada ausente |
| ue_vita | 1.00 | DEPENDÊNCIA | sim | detectado | 0 | sem ROM |
| ue_wiiu | 7.00 | PARCIAL | sim | opcional | 1 | Ausente na base principal: keys.txt / FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| ue_switch | 1.00 | DEPENDÊNCIA | sim | detectado | 4 | ROM cadastrada ausente / execução headless não aplicável a emulador standalone |

## Histórico fora do catálogo

| Motor | Nota | Status | ABI x64 | Firmware | Jogos | Diagnóstico |
|---|---:|---|---|---|---:|---|
| handy | 1.00 | DEPENDÊNCIA | sim | ausente | 0 | Ausente na base principal: lynxboot.img / sem ROM |
| mednafen_pce_fast | 1.00 | DEPENDÊNCIA | sim | opcional | 0 | sem ROM |
| mednafen_wswan | 1.00 | DEPENDÊNCIA | sim | opcional | 0 | sem ROM |
| fbneo | 1.00 | DEPENDÊNCIA | sim | opcional | 0 | sem ROM |

## Resultados por jogo

| Motor e índice | Status | Nota | Resolução | Frames totais/visíveis/distintos | FPS médio/alvo | 1% low | ms/frame | Áudio / falta | Input / mudança | Estado | Boot / 1º frame / saída (ms) | Threads ao retornar | Diagnóstico |
|---|---|---:|---|---|---|---:|---:|---|---|---|---|---:|---|
| fceumm #1 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| fceumm #2 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| snes9x #1 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| gambatte #1 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| gambatte #2 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| mgba #1 | PARCIAL | 8.50 | 240×160 | 179/169/16 | 59.7 / 59.7 | 54.0 | 16.74 | silêncio 65536 Hz / 0.5% | 188 / sim | sim | 81 / 87 / 17 | 0 | PCM ausente ou silencioso |
| mupen64plus_next #1 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| melonds #1 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| melonds #2 | PARCIAL | 6.50 | 256×384 | 179/179/1 | 59.7 / 59.9 | 46.0 | 16.63 | silêncio 32768 Hz / 1.3% | 188 / não | sim | 721 / 727 / 112 | 0 | imagem estática / PCM ausente ou silencioso / leitura dos botões ou variação visual não confirmada |
| melonds #3 | PARCIAL | 6.50 | 256×384 | 179/179/1 | 59.6 / 59.9 | 47.8 | 16.63 | silêncio 32768 Hz / 1.1% | 188 / não | sim | 261 / 267 / 56 | 0 | imagem estática / PCM ausente ou silencioso / leitura dos botões ou variação visual não confirmada |
| citra #1 | PARCIAL | 7.00 | 1200×1440 | 173/47/46 | 57.7 / 60.0 | 20.8 | 17.40 | silêncio 32728 Hz / 4.5% | 188 / sim | sim | 698 / 821 / 147 | 3 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| dolphin #1 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| dolphin #2 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| genesis_plus_gx #1 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| pcsx_rearmed #1 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| pcsx2 #1 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| ppsspp #1 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| stella #1 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| ue_ps3 #1 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| ue_wiiu #1 | PARCIAL | 7.00 | 1280×720 | 127/40/39 | 42.3 / 60.0 | 21.5 | 23.56 | silêncio 48000 Hz / 43.2% | 188 / sim | n/a | 1172 / 4824 / 143 | 4 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| ue_switch #1 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| ue_switch #2 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| ue_switch #3 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | execução headless não aplicável a emulador standalone |
| ue_switch #4 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | execução headless não aplicável a emulador standalone |

## Leitura dos resultados

A média inclui dependências e falhas dos motores ativos. O firmware externo é indicado por **QA externo**. O teste usa o host Libretro e mede o PCM produzido com uma fila virtual. A máscara de leitura completa é 188 em hexadecimal. Mudança visual após o input não comprova uma ação específica no jogo. Estado n/a indica serialização indisponível. Threads ao retornar são informativas, pois runtimes e drivers podem manter pools; threads internas não reduzem a nota. O Job Object verifica processos filhos sobreviventes.

Consulte os [critérios e limites](SELF-EVAL.md) e os [dados por sessão](SELF-EVAL-REPORT.json).
