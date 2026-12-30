# Testes de Gameplay Reais — Motorola Edge 50 Pro

Evidências capturadas diretamente no dispositivo físico (`192.168.7.3:39101`) preservando a biblioteca e os saves existentes do usuário.

| Console | Jogo | Motor | Backend | FPS | Velocidade | RAM (PSS) | Temperatura | Áudio | Controle | Gameplay | Save | Status |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Game Boy Advance | PK EMR (PT-BR) | `mgba` | `ANativeWindow Zero-Copy` | 60.0 | 100% | 331 MB | Normal (Status 0) | Limpo (Oboe) | Touch Retrato sem sobreposição | Comprovado (Quick Resume + movimento) | `.srm` + `.state` + Cloud Sync | 🟢 FUNCIONAL |
| Nintendo DS | Pokémon HeartGold | `melonds` | `ANativeWindow Zero-Copy` | 60.0 | 100% | 639 MB | Normal (Status 0) | Limpo (Oboe) | Touch inferior + Híbrido Paisagem | Comprovado (Menu inicial interativo) | `.sav` + `.state` + Cloud Sync | 🟢 FUNCIONAL |
| Nintendo 3DS | Pokémon Ultra Moon | `citra` | `GLES3` + `ANativeWindow` | ~55-60 | ~95-100% | 786 MB | Normal (Status 0) | Limpo (Oboe) | D-Pad + Analógico virtual + Touch | Comprovado (Seleção de idioma 3D) | `Citra/sdmc` + Cloud Sync | 🟢 FUNCIONAL |
| Atari 2600 / NES / SNES / GB / N64 / PS1 / PSP / Dreamcast | Catálogo embutido | Cores ARM64 no APK | `ANativeWindow` / `GLES3` | — | — | — | — | — | — | Verificado empacotamento ELF + `libbridge.so` | — | ⚪ NÃO TESTADO (sem ROM transferida nesta sessão) |
| Sega Saturn | — | `mednafen_saturn` | Software | — | — | — | — | — | — | — | — | 🔵 BLOQUEADO (BIOS obrigatória ausente) |
