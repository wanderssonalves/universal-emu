---
name: game-library-indexer
description: Indexação inteligente de ROMs, cálculo de hashes No-Intro/Redump, agrupamento multi-disco e persistência SQLite.
---

# Game Library Indexer

## Filtragem Estrita
- O scanner só indexa arquivos cujas extensões pertençam aos cores atualmente instalados no `core_manager`.
- Arquivos `.bin` sem `.cue` correspondente, arquivos de BIOS (`scph*.bin`, `gba_bios.bin`, etc.) e arquivos de save são ignorados.

## Cálculo de Hash Preciso (No-Intro / Redump)
- Ler arquivo em chunks (stream de 64 KB) para não estourar RAM em ISOs grandes (PS1/PSP).
- Para `.nes`: verificar assinatura mágica `NES\x1a` nos primeiros 4 bytes; se presente, pular os 16 bytes do cabeçalho iNES ao calcular CRC32 e SHA-1.
- Para `.smc`/`.sfc`: se `tamanho_arquivo % 1024 == 512`, pular os primeiros 512 bytes (header copier) antes do hash.
- Para arquivos compactados (`.zip`): inspecionar o cabeçalho central ZIP para ler o CRC32 embutido instantaneamente ou descomprimir em memória se menor que 64 MB.

## Agrupamento Multi-Disco
- Detectar padrões `(Disc 1)`, `(Disc 2)`, `(CD 1)`, `(Disk 1)` no nome do arquivo ou playlists `.m3u`.
- Agrupar todos os discos sob um único registro `game_group` no SQLite, exibindo um único card na biblioteca com seletor de disco ao iniciar ou trocar disco em tempo de execução (`retro_disk_control_interface`).

## Schema SQLite (`rusqlite`)
- Tabelas obrigatórias: `installed_cores`, `games`, `game_discs`, `play_history`, `settings`.
- Baixar capas sob demanda via HTTP (`reqwest` + `rustls`) a partir do repositório `libretro-thumbnails` usando o nome oficial normalizado (`&`, `*`, `/`, `:`, `<`, `>`, `?`, `\`, `|` substituídos por `_`) e salvar em cache local (`cache/covers/{system}/{crc32}.png`).
