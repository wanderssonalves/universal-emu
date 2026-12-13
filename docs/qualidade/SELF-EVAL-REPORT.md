# Autoavaliação do Universal Emu · Windows x64

**Nota geral 8.53/10** · 23 motores ativos · 10 aprovados · 11 parciais · 1 com dependências · 1 com falha.

ABI validada em 27/27 DLLs. Os 4 motores históricos não entram na média. Catálogo Flutter sincronizado: sim. Desktop sincronizado: sim.

Janela de 10 s por jogo. 29 sessões ativas com métricas. Entradas ignoradas: 0. Início em segundos Unix: 1797203713.

## Catálogo ativo

| Motor | Nota | Status | ABI x64 | Firmware | Jogos | Diagnóstico |
|---|---:|---|---|---|---:|---|
| fceumm | 9.25 | PARCIAL | sim | opcional | 2 | PCM ausente ou silencioso |
| snes9x | 10.00 | APROVADO | sim | opcional | 1 | OK |
| gambatte | 10.00 | APROVADO | sim | opcional | 2 | OK |
| mgba | 10.00 | APROVADO | sim | opcional | 1 | OK |
| mednafen_vb | 8.50 | PARCIAL | sim | opcional | 1 | PCM ausente ou silencioso |
| mupen64plus_next | 8.50 | PARCIAL | sim | opcional | 1 | FPS ou cadência abaixo do limite |
| melonds | 9.25 | PARCIAL | sim | opcional | 2 | PCM ausente ou silencioso |
| citra | 8.50 | PARCIAL | sim | opcional | 1 | FPS ou cadência abaixo do limite |
| dolphin | 7.00 | PARCIAL | sim | opcional | 2 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| genesis_plus_gx | 10.00 | APROVADO | sim | opcional | 1 | OK |
| picodrive | 10.00 | APROVADO | sim | opcional | 1 | OK |
| mednafen_saturn | 10.00 | APROVADO | sim | QA externo | 1 | Ausente na base principal: mpr-17933.bin ou sega_101.bin |
| flycast | 8.50 | PARCIAL | sim | opcional | 1 | FPS ou cadência abaixo do limite |
| pcsx_rearmed | 1.00 | DEPENDÊNCIA | sim | opcional | 1 | ROM cadastrada ausente |
| pcsx2 | 10.00 | APROVADO | sim | QA externo | 1 | Ausente na base principal: pcsx2/bios/SCPH-70012.bin (nome de exemplo) |
| ppsspp | 7.00 | PARCIAL | sim | opcional | 1 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| stella | 10.00 | APROVADO | sim | opcional | 1 | OK |
| prosystem | 10.00 | APROVADO | sim | opcional | 1 | OK |
| mednafen_ngp | 10.00 | APROVADO | sim | opcional | 1 | OK |
| ue_ps3 | 7.00 | PARCIAL | sim | detectado | 1 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| ue_vita | 7.00 | PARCIAL | sim | detectado | 1 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| ue_wiiu | 8.50 | PARCIAL | sim | opcional | 1 | Ausente na base principal: keys.txt / FPS ou cadência abaixo do limite |
| ue_switch | 6.13 | FALHA | sim | detectado | 4 | nenhum framebuffer recebido / FPS ou cadência abaixo do limite / PCM ausente ou silencioso / leitura dos botões ou variação visual não confirmada |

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
| fceumm #1 | APROVADO | 10.00 | 256×240 | 601/601/84 | 60.1 / 60.1 | 57.7 | 16.64 | PCM 48000 Hz / 0.1% | 188 / sim | sim | 14 / 19 / 17 | 0 | OK |
| fceumm #2 | PARCIAL | 8.50 | 256×240 | 601/601/491 | 60.1 / 60.1 | 57.7 | 16.64 | silêncio 48000 Hz / 0.1% | 188 / sim | sim | 7 / 13 / 17 | 0 | PCM ausente ou silencioso |
| snes9x #1 | APROVADO | 10.00 | 512×224 | 603/511/348 | 60.3 / 60.1 | 55.3 | 16.59 | PCM 32040 Hz / 0.1% | 188 / sim | sim | 57 / 63 / 15 | 0 | OK |
| gambatte #1 | APROVADO | 10.00 | 160×144 | 596/499/48 | 59.6 / 59.7 | 50.3 | 16.77 | PCM 32768 Hz / 0.1% | 188 / sim | sim | 9 / 14 / 17 | 0 | OK |
| gambatte #2 | APROVADO | 10.00 | 160×144 | 597/597/142 | 59.7 / 59.7 | 57.5 | 16.74 | PCM 32768 Hz / 0.1% | 188 / sim | sim | 4 / 9 / 17 | 0 | OK |
| mgba #1 | APROVADO | 10.00 | 240×160 | 597/557/235 | 59.7 / 59.7 | 54.4 | 16.75 | PCM 65536 Hz / 0.2% | 188 / sim | sim | 69 / 75 / 18 | 0 | OK |
| mednafen_vb #1 | PARCIAL | 8.50 | 384×224 | 503/500/17 | 50.3 / 50.3 | 46.6 | 19.90 | silêncio 44100 Hz / 0.1% | 188 / sim | sim | 6 / 17 / 20 | 0 | PCM ausente ou silencioso |
| mupen64plus_next #1 | PARCIAL | 8.50 | 640×240 | 503/465/465 | 50.3 / 60.0 | 3.4 | 19.86 | PCM 44100 Hz / 2.7% | 188 / sim | sim | 67 / 2341 / 26 | 0 | FPS ou cadência abaixo do limite |
| melonds #1 | APROVADO | 10.00 | 256×384 | 598/554/18 | 59.8 / 59.9 | 50.5 | 16.67 | PCM 32768 Hz / 0.3% | 188 / sim | sim | 238 / 243 / 34 | 0 | OK |
| melonds #2 | PARCIAL | 8.50 | 256×384 | 598/515/24 | 59.8 / 59.9 | 50.8 | 16.67 | silêncio 32768 Hz / 0.3% | 188 / sim | sim | 643 / 649 / 59 | 0 | PCM ausente ou silencioso |
| citra #1 | PARCIAL | 8.50 | 1200×1440 | 580/454/448 | 58.0 / 60.0 | 14.5 | 17.24 | PCM 32728 Hz / 3.3% | 188 / sim | sim | 1443 / 1552 / 133 | 3 | FPS ou cadência abaixo do limite |
| dolphin #1 | PARCIAL | 7.00 | 640×528 | 269/238/207 | 26.9 / 59.9 | 0.6 | 36.35 | silêncio 48000 Hz / 1.5% | 188 / sim | n/a | 992 / 1443 / 258 | 3 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| dolphin #2 | PARCIAL | 7.00 | 640×528 | 578/578/172 | 57.8 / 59.9 | 12.6 | 17.29 | silêncio 48000 Hz / 1.7% | 188 / sim | n/a | 962 / 1696 / 216 | 3 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| genesis_plus_gx #1 | APROVADO | 10.00 | 320×224 | 599/458/180 | 59.9 / 59.9 | 52.8 | 16.69 | PCM 44100 Hz / 0.2% | 188 / sim | sim | 16 / 22 / 15 | 0 | OK |
| picodrive #1 | APROVADO | 10.00 | 320×224 | 600/378/79 | 60.0 / 60.0 | 53.3 | 16.66 | PCM 44100 Hz / 0.2% | 188 / sim | sim | 18 / 23 / 14 | 0 | OK |
| mednafen_saturn #1 | APROVADO | 10.00 | 330×240 | 598/486/100 | 59.8 / 59.8 | 48.3 | 16.72 | PCM 44100 Hz / 0.2% | 188 / sim | sim | 38 / 44 / 8 | 0 | OK |
| flycast #1 | PARCIAL | 8.50 | 1280×960 | 539/492/202 | 53.9 / 59.9 | 13.5 | 17.29 | PCM 44100 Hz / 8.9% | 188 / sim | sim | 177 / 235 / 49 | 3 | FPS ou cadência abaixo do limite |
| pcsx_rearmed #1 | DEPENDÊNCIA | 1.00 | — | — | — | — | — | — | — | — | — | ROM cadastrada ausente |
| pcsx2 #1 | APROVADO | 10.00 | 640×448 | 600/481/189 | 60.0 / 59.9 | 39.9 | 16.69 | PCM 48000 Hz / 0.2% | 188 / sim | sim | 12949 / 15817 / 147 | 3 | OK |
| ppsspp #1 | PARCIAL | 7.00 | 480×270 | 132/100/55 | 13.2 / 59.9 | 4.1 | 74.56 | silêncio 44100 Hz / 82.5% | 188 / sim | sim | 87 / 99 / 276 | 5 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| stella #1 | APROVADO | 10.00 | 160×228 | 600/600/456 | 60.0 / 60.0 | 56.2 | 16.67 | PCM 31440 Hz / 0.1% | 188 / sim | sim | 66 / 71 / 17 | 0 | OK |
| prosystem #1 | APROVADO | 10.00 | 320×223 | 600/589/159 | 60.0 / 60.0 | 55.9 | 16.67 | PCM 31440 Hz / 0.1% | 188 / sim | sim | 4 / 9 / 16 | 0 | OK |
| mednafen_ngp #1 | APROVADO | 10.00 | 160×152 | 602/572/77 | 60.2 / 60.2 | 56.2 | 16.60 | PCM 44100 Hz / 0.1% | 188 / sim | sim | 6 / 11 / 16 | 0 | OK |
| ue_ps3 #1 | PARCIAL | 7.00 | 1280×720 | 148/148/24 | 14.8 / 59.9 | 12.0 | 67.32 | silêncio 48000 Hz / 100.0% | 188 / sim | n/a | 2134 / 2640 / 4421 | 4 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| ue_vita #1 | PARCIAL | 7.00 | 960×544 | 582/545/64 | 58.2 / 60.0 | 13.4 | 17.18 | silêncio 48000 Hz / 100.0% | 188 / sim | n/a | 116 / 879 / 124 | 4 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| ue_wiiu #1 | PARCIAL | 8.50 | 1280×720 | 532/303/88 | 53.2 / 60.0 | 24.5 | 18.76 | PCM 48000 Hz / 12.5% | 188 / sim | n/a | 827 / 4581 / 223 | 4 | FPS ou cadência abaixo do limite |
| ue_switch #1 | FALHA | 3.00 | 0×0 | 0/0/0 | 0.0 / 0.0 | 0.0 | 0.00 | silêncio 48000 Hz / 0.0% | 188 / não | n/a | 2723 / — / 791 | 28 | nenhum framebuffer recebido / FPS ou cadência abaixo do limite / PCM ausente ou silencioso / leitura dos botões ou variação visual não confirmada |
| ue_switch #2 | PARCIAL | 8.50 | 1280×720 | 245/220/148 | 24.5 / 60.0 | 1.9 | 39.82 | PCM 48000 Hz / 5.2% | 188 / sim | n/a | 2331 / 12495 / 1587 | 15 | FPS ou cadência abaixo do limite |
| ue_switch #3 | PARCIAL | 7.00 | 1280×720 | 214/213/41 | 21.4 / 60.0 | 1.9 | 46.55 | silêncio 48000 Hz / 0.0% | 188 / sim | n/a | 2486 / 24034 / 483 | 20 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso |
| ue_switch #4 | PARCIAL | 6.00 | 1280×720 | 7/3/3 | 0.7 / 60.0 | 3.1 | 121.83 | silêncio 48000 Hz / 100.0% | 188 / não | n/a | 2584 / 16232 / 1902 | 16 | FPS ou cadência abaixo do limite / PCM ausente ou silencioso / leitura dos botões ou variação visual não confirmada |

## Leitura dos resultados

A média inclui dependências e falhas dos motores ativos. O firmware externo é indicado por **QA externo**. O teste usa o host Libretro e mede o PCM produzido com uma fila virtual. A máscara de leitura completa é 188 em hexadecimal. Mudança visual após o input não comprova uma ação específica no jogo. Estado n/a indica serialização indisponível. Threads ao retornar são informativas, pois runtimes e drivers podem manter pools; threads internas não reduzem a nota. O Job Object verifica processos filhos sobreviventes.

Consulte os [critérios e limites](SELF-EVAL.md) e os [dados por sessão](SELF-EVAL-REPORT.json).
