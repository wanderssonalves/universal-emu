<div align="center">
  <img src="app/assets/brand/ue_mark.svg" alt="Universal_Emu Logo" width="84" />
  <h1>Universal_Emu</h1>
  <p><strong>Hub modular de emulação com motor nativo em Rust e interface Console Archive em Flutter.</strong></p>

  <p>
    <img src="https://img.shields.io/badge/Engine-Rust-CE422B?style=flat-square&logo=rust&logoColor=white" alt="Rust Engine" />
    <img src="https://img.shields.io/badge/UI-Flutter-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter UI" />
    <img src="https://img.shields.io/badge/Platform-Windows%20x64-0078D6?style=flat-square&logo=windows&logoColor=white" alt="Windows x64" />
    <img src="https://img.shields.io/badge/API-Libretro%20%2B%20OpenGL%204.5-1F6FEB?style=flat-square" alt="Libretro + OpenGL 4.5" />
    <img src="https://img.shields.io/badge/RetroAchievements-rcheevos-E8A33D?style=flat-square" alt="RetroAchievements" />
  </p>
</div>

---

## Visão Geral

O **Universal_Emu** reúne em uma única interface limpa e responsiva a execução de consoles clássicos e modernos via **Libretro**, com gerenciamento automático de cores, capas, saves, conquistas e suporte universal a controles no Windows.

### Principais Recursos

- **Interface Console Archive (estilo Big Picture):**
  - **Início:** carrossel de jogos recentes, sub-abas rápidas (`Recentes`, `Favoritos`, `Conquistas`) e fundo dinâmico sutil pela capa selecionada.
  - **Biblioteca:** grade limpa com capas `2:3`, filtros dinâmicos por console (exibe apenas sistemas com jogos adicionados) e busca instantânea.
  - **Tela de Detalhes do Jogo:** hero banner, tamanho da ROM, motor, tempo de jogo, slots de save com miniatura e lista de conquistas do jogo.
- **Emulação Nativa em Rust (`bridge.dll`):**
  - Renderização por **software** e por **hardware OpenGL 4.5 Core** (FBO offscreen Win32) para cores 3D.
  - Áudio de baixa latência via `cpal`, **Save States** por slot, **Quick Resume** automático ao sair e modos de tela **16:9 (Tela Cheia sem bordas)**, **4:3** e **1:1**.
  - Importação por **Drag & Drop** na janela, scanner de pastas e download sob demanda dos motores.
- **Controles Universais:**
  - Thread dedicada combinando **XInput**, **gilrs** e **WinMM**, funcionando em controles Xbox, PlayStation (DualShock/DualSense), 8BitDo e controles genéricos — tanto na navegação da interface quanto dentro dos jogos.
  - Mapeamento configurável por botão em **Ajustes**.
- **Perfil, XP & RetroAchievements:**
  - Integração nativa via `rcheevos` (modos Hardcore e Casual) com cálculo automático de hash e memory maps.
  - Sistema real de **XP, Nível e Marcos**, além de perfil personalizável com foto local ou avatar do RetroAchievements.

---

## Sistemas suportados (23 motores)

| Categoria | Sistemas & Motores |
| :--- | :--- |
| **Nintendo Clássico & Portáteis** | NES (`FCEUmm`), SNES (`Snes9x`), Game Boy / Color (`Gambatte`), GBA (`mGBA`), Nintendo 64 (`Mupen64Plus-Next`), Nintendo DS (`melonDS`), Nintendo 3DS (`Azahar`), Virtual Boy (`Beetle VB`) |
| **Nintendo de mesa** | GameCube e Wii (`Dolphin`) |
| **PlayStation** | PS1 (`PCSX-ReARMed` HLE), PS2 (`LRPS2`), PSP (`PPSSPP`), PS Vita (`Vita3K`), PS3 (`RPCS3`) |
| **Sega** | Master System / Game Gear (`Genesis Plus GX`), Mega Drive / CD / 32X (`PicoDrive`), Saturn (`Beetle Saturn`), Dreamcast (`Flycast`) |
| **Outros** | Atari 2600 (`Stella`), Atari 7800 (`ProSystem`), Neo Geo Pocket (`Beetle NeoPop`) |
| **Consoles Modernos & Custom Cores** | Wii U (`Cemu`), Nintendo Switch (`Ryujinx (experimental)` — *suporte experimental via adaptador customizado + launcher*) |

> **Nota:** Motores de consoles modernos podem exigir firmware/BIOS oficial fornecida pelo usuário na pasta `bios/` (configurável em **Ajustes > Pastas & BIOS**). O suporte integrado ao **Nintendo Switch** via `ue_switch_core` encontra-se em estágio **experimental**.

---

## Como testar os emuladores no Windows x64

Com o [Rust e as ferramentas de compilação](#pré-requisitos) instalados, abra o PowerShell na raiz do repositório e execute

```powershell
cargo run --manifest-path engine/Cargo.toml --release -p ue_self_eval -- --seconds 10
```

O comando procura o Universal Emu na Área de Trabalho, lê os jogos cadastrados e mede 10 segundos por jogo após a chegada do primeiro frame. Os saves de teste ficam em pastas temporárias. Para medir por mais tempo, troque `10` por `30`.

Se a instalação estiver em outra pasta ou você quiser testar uma coleção separada, ajuste os caminhos no exemplo abaixo.

```powershell
cargo run --manifest-path engine/Cargo.toml --release -p ue_self_eval -- --desktop "D:\Universal Emu" --roms "D:\Jogos de teste" --seconds 30
```

Os resultados locais substituem os arquivos [SELF-EVAL-REPORT.md](docs/qualidade/SELF-EVAL-REPORT.md) e [SELF-EVAL-REPORT.json](docs/qualidade/SELF-EVAL-REPORT.json). Para mantê-los separados, acrescente `--out "D:\Resultados"`. O [guia de autoavaliação](docs/qualidade/SELF-EVAL.md) explica a pontuação, o uso em CI e como indicar BIOS e jogos. Use seus próprios arquivos e mantenha-os fora do Git.

## Arquitetura do Projeto

```text
universal-emu/
├── engine/                       # Workspace Rust (motor nativo + FFI)
│   ├── bridge/                   # DLL C-ABI (bridge.dll) consumida pelo Flutter
│   ├── libretro_host/            # Host Libretro: vídeo, OpenGL 4.5, áudio, saves e gamepad
│   ├── core_manager/             # Catálogo e download/remoção de cores sob demanda
│   ├── library/                  # Scanner de ROMs, metadados e hash
│   ├── retroachievements/        # Integração rcheevos (conquistas, login e sessão)
│   └── custom_cores/             # Adaptadores e cores customizados (Wii U, Vita, PS3, Switch)
├── app/                          # Interface multiplataforma em Flutter
│   ├── lib/
│   │   ├── core/                 # Bridge FFI, tema Console Archive, perfil e widgets base
│   │   └── features/             # home, library, game_detail, player, cores, profile, settings
│   └── windows/                  # Runner Win32 (Drag & Drop, Titlebar escura, Tela cheia)
├── cores_catalog.json            # Catálogo padrão de cores suportados
└── launch_universal_emu.bat      # Atalho rápido de compilação e execução no Windows
```

---

## Como Compilar e Executar (Windows)

### Pré-requisitos

- **Rust** (toolchain `stable` MSVC): https://rustup.rs/
- **Flutter SDK** (com suporte a Windows Desktop): https://docs.flutter.dev/get-started/install
- **Visual Studio Build Tools** (C++ Desktop Development)

### Passo a passo

1. **Compilar o motor nativo em Rust (`bridge.dll`):**
   ```powershell
   cd engine
   cargo build --release -p bridge
   ```

2. **Validar e compilar a interface Flutter (Release):**
   ```powershell
   cd ..\app
   flutter pub get
   flutter build windows --release
   ```

3. **Copiar a `bridge.dll` para a pasta do executável e iniciar:**
   ```powershell
   Copy-Item ..\engine\target\release\bridge.dll build\windows\x64\runner\Release\ -Force
   .\build\windows\x64\runner\Release\universal_emu.exe
   ```

> Para validar rapidamente em desenvolvimento sem gerar o pacote completo, você também pode executar `cargo check --workspace` em `engine/` e `flutter analyze lib` em `app/`.

---

## Atalhos & Navegação

| Ação | Teclado | Controle |
| :--- | :--- | :--- |
| Navegar | `Setas` / `WASD` | `D-Pad` / `Analógico Esquerdo` |
| Confirmar / Abrir | `Enter` / `Espaço` | `A` (ou `✕`) |
| Voltar / Fechar | `Esc` / `Backspace` | `B` (ou `○`) |
| Alternar Abas | `[` / `]` | `L1` / `R1` |
| Menu Rápido | `Esc` (no jogo) | `Start` |
| Tela Cheia | `F11` | — |
