# Autoavaliação do Universal Emu · Windows x64

**Nota geral 5.64/10** · 23 motores ativos · 5 aprovados · 8 parciais · 9 com dependências · 1 com falha.

ABI validada em 27/27 DLLs. Os 4 motores históricos não entram na média. Catálogo Flutter sincronizado: sim. Desktop sincronizado: sim.

Janela de 10 s por jogo. 21 sessões ativas com métricas. Entradas ignoradas: 0. Início em segundos Unix: 1797205467.

## Catálogo ativo

| Motor | Nota | Status | ABI x64 | Firmware | Jogos | Diagnóstico |
|---|---:|---|---|---|---:|---|
| fceumm | 9.25 | PARCIAL | sim | opcional | 2 | PCM ausente ou silencioso |
| snes9x | 10.00 | APROVADO | sim | opcional | 1 | OK |
| gambatte | 10.00 | APROVADO | sim | opcional | 2 | OK |
| mgba | 10.00 | APROVADO | sim | opcional | 1 | OK |
| mednafen_vb | 1.00 | DEPENDÊNCIA | sim | opcional | 0 | sem ROM |
| mupen64plus_next | 8.50 | PARCIAL | sim | opcional | 1 | FPS ou cadência abaixo do limite |
| melonds | 9.25 | PARCIAL | sim | opcional | 2 | PCM ausente ou silencioso |
| citra | 8.50 | PARCIAL | sim | opcional | 1 | FPS ou cadência abaixo do limite |
| dolphin | 7.00 | PARCIAL | sim | opcional | 2 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| genesis_plus_gx | 10.00 | APROVADO | sim | opcional | 1 | OK |
| picodrive | 1.00 | DEPENDÊNCIA | sim | opcional | 0 | sem ROM |
| mednafen_saturn | 1.00 | DEPENDÊNCIA | sim | ausente | 0 | Ausente na base principal: mpr-17933.bin ou sega_101.bin / sem ROM |
| flycast | 1.00 | DEPENDÊNCIA | sim | opcional | 0 | sem ROM |
| pcsx_rearmed | 1.00 | DEPENDÊNCIA | sim | opcional | 1 | ROM cadastrada ausente |
| pcsx2 | 1.00 | DEPENDÊNCIA | sim | ausente | 1 | Ausente na base principal: pcsx2/bios/SCPH-70012.bin (nome de exemplo) / firmware obrigatório indisponível |
| ppsspp | 7.00 | PARCIAL | sim | opcional | 1 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| stella | 10.00 | APROVADO | sim | opcional | 1 | OK |
| prosystem | 1.00 | DEPENDÊNCIA | sim | opcional | 0 | sem ROM |
| mednafen_ngp | 1.00 | DEPENDÊNCIA | sim | opcional | 0 | sem ROM |
| ue_ps3 | 7.00 | PARCIAL | sim | detectado | 1 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| ue_vita | 1.00 | DEPENDÊNCIA | sim | detectado | 0 | sem ROM |
| ue_wiiu | 8.50 | PARCIAL | sim | opcional | 1 | Ausente na base principal: keys.txt / FPS ou cadência abaixo do limite |
| ue_switch | 5.75 | FALHA | sim | detectado | 4 | nenhum framebuffer recebido / FPS ou cadência abaixo do limite / PCM ausente ou silencioso / leitura dos botões ou variação visual não confirmada / taxa ausente ou falta persistente de PCM |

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
| fceumm #1 | APROVADO | 10.00 | 256×240 | 601/601/84 | 60.1 / 60.1 | 57.4 | 16.64 | PCM 48000 Hz / 0.1% | 188 / sim | sim | 13 / 18 / 17 | 0 | OK |
| fceumm #2 | PARCIAL | 8.50 | 256×240 | 601/601/491 | 60.1 / 60.1 | 57.4 | 16.64 | silêncio 48000 Hz / 0.1% | 188 / sim | sim | 5 / 10 / 16 | 0 | PCM ausente ou silencioso |
| snes9x #1 | APROVADO | 10.00 | 512×224 | 603/511/348 | 60.3 / 60.1 | 53.1 | 16.59 | PCM 32040 Hz / 0.1% | 188 / sim | sim | 54 / 59 / 15 | 0 | OK |
| gambatte #1 | APROVADO | 10.00 | 160×144 | 594/497/46 | 59.4 / 59.7 | 37.7 | 16.84 | PCM 32768 Hz / 0.4% | 188 / sim | sim | 5 / 11 / 17 | 0 | OK |
| gambatte #2 | APROVADO | 10.00 | 160×144 | 597/597/143 | 59.7 / 59.7 | 58.3 | 16.74 | PCM 32768 Hz / 0.1% | 188 / sim | sim | 2 / 23 / 16 | 0 | OK |
| mgba #1 | APROVADO | 10.00 | 240×160 | 597/557/235 | 59.7 / 59.7 | 54.6 | 16.75 | PCM 65536 Hz / 0.2% | 188 / sim | sim | 60 / 65 / 19 | 0 | OK |
| mupen64plus_next #1 | PARCIAL | 8.50 | 640×240 | 503/465/465 | 50.3 / 60.0 | 3.5 | 19.86 | PCM 44100 Hz / 2.7% | 188 / sim | sim | 63 / 2338 / 23 | 0 | FPS ou cadência abaixo do limite |
| melonds #1 | APROVADO | 10.00 | 256×384 | 598/554/18 | 59.8 / 59.9 | 51.1 | 16.67 | PCM 32768 Hz / 0.3% | 188 / sim | sim | 160 / 166 / 36 | 0 | OK |
| melonds #2 | PARCIAL | 8.50 | 256×384 | 599/515/24 | 59.9 / 59.9 | 49.9 | 16.67 | silêncio 32768 Hz / 0.3% | 188 / sim | sim | 368 / 374 / 62 | 0 | PCM ausente ou silencioso |
| citra #1 | PARCIAL | 8.50 | 1200×1440 | 582/455/449 | 58.2 / 60.0 | 14.9 | 17.19 | PCM 32728 Hz / 3.0% | 188 / sim | sim | 1300 / 1407 / 126 | 3 | FPS ou cadência abaixo do limite |
| dolphin #1 | PARCIAL | 7.00 | 640×528 | 272/241/210 | 27.2 / 59.9 | 0.6 | 36.00 | silêncio 48000 Hz / 1.6% | 188 / sim | n/a | 956 / 1407 / 276 | 3 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| dolphin #2 | PARCIAL | 7.00 | 640×528 | 579/579/154 | 57.9 / 59.9 | 12.7 | 17.28 | silêncio 48000 Hz / 1.6% | 188 / sim | n/a | 204 / 905 / 268 | 3 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| genesis_plus_gx #1 | APROVADO | 10.00 | 320×224 | 599/458/180 | 59.9 / 59.9 | 51.2 | 16.69 | PCM 44100 Hz / 0.2% | 188 / sim | sim | 11 / 16 / 13 | 0 | OK |
| pcsx_rearmed #1 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| pcsx2 #1 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | firmware obrigatório indisponível |
| ppsspp #1 | PARCIAL | 7.00 | 480×270 | 131/99/55 | 13.1 / 59.9 | 4.2 | 75.65 | silêncio 44100 Hz / 82.2% | 188 / sim | sim | 91 / 97 / 264 | 5 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| stella #1 | APROVADO | 10.00 | 160×228 | 600/600/456 | 60.0 / 60.0 | 55.8 | 16.67 | PCM 31440 Hz / 0.1% | 188 / sim | sim | 116 / 122 / 18 | 0 | OK |
| ue_ps3 #1 | PARCIAL | 7.00 | 1280×720 | 149/149/25 | 14.9 / 59.9 | 11.9 | 66.88 | silêncio 48000 Hz / 100.0% | 188 / sim | n/a | 2058 / 2533 / 4178 | 4 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| ue_wiiu #1 | PARCIAL | 8.50 | 1280×720 | 536/302/88 | 53.6 / 60.0 | 25.1 | 18.60 | PCM 48000 Hz / 11.8% | 188 / sim | n/a | 1080 / 4797 / 125 | 4 | FPS ou cadência abaixo do limite |
| ue_switch #1 | FALHA | 3.00 | 0×0 | 0/0/0 | 0.0 / 0.0 | 0.0 | 0.00 | silêncio 48000 Hz / 0.1% | 188 / não | n/a | 2497 / — / 3744 | 26 | nenhum framebuffer recebido / FPS ou cadência abaixo do limite / PCM ausente ou silencioso / leitura dos botões ou variação visual não confirmada |
| ue_switch #2 | PARCIAL | 7.00 | 1280×720 | 252/227/155 | 25.2 / 60.0 | 2.1 | 38.72 | PCM 48000 Hz / 32.8% | 188 / sim | n/a | 2252 / 12620 / 4577 | 21 | FPS ou cadência abaixo do limite / taxa ausente ou falta persistente de PCM |
| ue_switch #3 | PARCIAL | 7.00 | 1280×720 | 220/219/41 | 22.0 / 60.0 | 2.1 | 45.32 | silêncio 48000 Hz / 0.1% | 188 / sim | n/a | 2456 / 24088 / 3507 | 21 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| ue_switch #4 | PARCIAL | 6.00 | 1280×720 | 17/13/13 | 1.7 / 60.0 | 3.5 | 62.98 | silêncio 48000 Hz / 100.0% | 180 / não | n/a | 2443 / 14995 / 4684 | 17 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso / leitura dos botões ou variação visual não confirmada |

## Leitura dos resultados

A média inclui dependências e falhas dos motores ativos. O firmware externo é indicado por **QA externo**. O teste usa o host Libretro e mede o PCM produzido com uma fila virtual. A máscara de leitura completa é 188 em hexadecimal. Mudança visual após o input não comprova uma ação específica no jogo. Estado n/a indica serialização indisponível. Threads ao retornar são informativas, pois runtimes e drivers podem manter pools; threads internas não reduzem a nota. O Job Object verifica processos filhos sobreviventes.

Consulte os [critérios e limites](SELF-EVAL.md) e os [dados por sessão](SELF-EVAL-REPORT.json).
