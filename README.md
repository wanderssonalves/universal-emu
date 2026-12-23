<div align="center">
  <img src="app/assets/brand/ue_mark.svg" alt="Universal_Emu Logo" width="84" />
  <h1>Universal_Emu</h1>
  <p><strong>Hub modular de emulação multiplataforma com motor nativo em Rust e interface Console Archive em Flutter.</strong></p>

  <p>
    <img src="https://img.shields.io/badge/Engine-Rust-CE422B?style=flat-square&logo=rust&logoColor=white" alt="Rust Engine" />
    <img src="https://img.shields.io/badge/UI-Flutter-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter UI" />
    <img src="https://img.shields.io/badge/Platform-Windows%20x64-0078D6?style=flat-square&logo=windows&logoColor=white" alt="Windows x64" />
    <img src="https://img.shields.io/badge/Platform-Android%20arm64--v8a-3DDC84?style=flat-square&logo=android&logoColor=white" alt="Android arm64-v8a" />
    <img src="https://img.shields.io/badge/API-Libretro%20%2B%20OpenGL%204.5-1F6FEB?style=flat-square" alt="Libretro + OpenGL 4.5" />
    <img src="https://img.shields.io/badge/RetroAchievements-rcheevos-E8A33D?style=flat-square" alt="RetroAchievements" />
    <img src="https://img.shields.io/badge/License-MIT-4CAF50?style=flat-square" alt="MIT License" />
  </p>
  <p>
    <a href="https://wanderssonalves.github.io/universal-emu/"><strong>Site Oficial</strong></a> ·
    <a href="https://github.com/wanderssonalves/universal-emu/releases/latest"><strong>Download (v1.0.0)</strong></a> ·
    <a href="https://wanderssonalves.github.io/universal-emu/privacy.html">Política de Privacidade</a> ·
    <a href="https://wanderssonalves.github.io/universal-emu/terms.html">Termos de Serviço</a>
  </p>
</div>

---

## Download Direto

Baixe a versão mais recente pronta para uso diretamente do [Release Oficial (`latest`)](https://github.com/wanderssonalves/universal-emu/releases/latest):

| Plataforma | Arquivo | Download Direto |
| :--- | :--- | :--- |
| 🖥️ **Windows x64** *(Instalador recomendado)* | `UniversalEmu-Windows-x64-Setup.exe` | [Baixar Instalador (.exe)](https://github.com/wanderssonalves/universal-emu/releases/download/latest/UniversalEmu-Windows-x64-Setup.exe) |
| 🖥️ **Windows x64** *(Portátil ZIP)* | `UniversalEmu-Windows-x64-Portable.zip` | [Baixar Portátil (.zip)](https://github.com/wanderssonalves/universal-emu/releases/download/latest/UniversalEmu-Windows-x64-Portable.zip) |
| 📱 **Android arm64-v8a** *(Celular / Tablet)* | `UniversalEmu-Android-arm64.apk` | [Baixar APK Android](https://github.com/wanderssonalves/universal-emu/releases/download/latest/UniversalEmu-Android-arm64.apk) |
| 🔐 **Integridade (SHA-256)** | `SHA256SUMS-Windows.txt` · `SHA256SUMS-Android.txt` | [Windows SHA-256](https://github.com/wanderssonalves/universal-emu/releases/download/latest/SHA256SUMS-Windows.txt) · [Android SHA-256](https://github.com/wanderssonalves/universal-emu/releases/download/latest/SHA256SUMS-Android.txt) |

---

## Capturas de Tela

| Início — Carrossel Console Archive | Biblioteca — Capas 2:3 & Filtros |
| :---: | :---: |
| ![Início](docs/screenshots/01-home.png) | ![Biblioteca](docs/screenshots/03-library.png) |
| **Detalhes do Jogo** | **Central de Emulação e Motores** |
| ![Detalhes do Jogo](docs/screenshots/02-game-detail.png) | ![Central de Motores](docs/screenshots/04-cores.png) |

---

## Visão Geral

O **Universal_Emu** reúne em uma única interface limpa e responsiva a execução de consoles clássicos e modernos via **Libretro**, com motor nativo em **Rust** (`bridge.dll` no Windows x64 e `libbridge.so` no Android arm64-v8a), gerenciamento de cores, capas, saves, conquistas e suporte a controles físicos e virtuais.

### Principais Recursos

- **Interface Console Archive (Desktop & Mobile):**
  - **Início:** carrossel de jogos recentes, sub-abas rápidas (`Recentes`, `Favoritos`, `Conquistas`) e fundo dinâmico sutil pela capa selecionada.
  - **Biblioteca:** grade limpa com capas `2:3`, filtros dinâmicos por console (exibe apenas sistemas com jogos adicionados) e busca instantânea.
  - **Tela de Detalhes do Jogo:** hero banner, tamanho da ROM, motor, tempo de jogo, slots de save com miniatura e lista de conquistas do jogo.
- **Emulação Nativa em Rust (`bridge.dll` / `libbridge.so`):**
  - Renderização por **software** e por **hardware OpenGL 4.5 Core** (FBO offscreen Win32 no Windows) para cores 3D.
  - Áudio de baixa latência via `cpal`, **Save States** por slot, **Rewind**, **Fast-Forward inteligente**, **Quick Resume** automático ao sair e modos de tela **16:9**, **4:3** e **1:1**.
  - Importação por **Drag & Drop** (Windows), seletor de pastas/ROMs (Windows e Android) e gerenciamento integrado de motores.
- **Controles Universais:**
  - **Windows x64:** thread dedicada combinando **XInput**, **gilrs** e **WinMM**, funcionando em controles Xbox, PlayStation (DualShock/DualSense), 8BitDo e controles genéricos — tanto na navegação quanto nos jogos.
  - **Android arm64-v8a:** controles Bluetooth/USB compatíveis com Android Gamepad API e overlay tátil integrado.
  - Mapeamento configurável por botão em **Ajustes**.
- **Perfil, XP & RetroAchievements:**
  - Integração nativa via `rcheevos` (modos Hardcore e Casual) com cálculo automático de hash e memory maps.
  - Sistema real de **XP, Nível e Marcos**, além de perfil personalizável com foto local ou avatar do RetroAchievements.

---

## Comparativo de Plataformas

| Recurso | Windows x64 | Android arm64-v8a |
| :--- | :--- | :--- |
| **Biblioteca nativa Rust** | `bridge.dll` | `libbridge.so` |
| **Distribuição dos cores Libretro** | Download sob demanda via `core_manager` (Buildbot) | Empacotados no APK em `jniLibs/arm64-v8a/` |
| **Renderização 3D / Vídeo** | Software + OpenGL 4.5 Core (FBO offscreen Win32) + Shaders GLSL (CRT, LCD, Sharp Bilinear) | Software + OpenGL ES 3.0 / EGL offscreen + Shaders GLSL (CRT, LCD, Sharp Bilinear) |
| **Consoles modernos standalone** | RPCS3, Vita3K, Cemu e Ryujinx (via launcher) | Não aplicável (foco em cores Libretro embutidos) |
| **Entrada / Controles** | Teclado, XInput, gilrs, WinMM + perfis de controle por console | Controles Bluetooth/USB + overlay tátil + perfis de controle por console |
| **Importação de ROMs** | Drag & Drop + Scanner de pastas | Seletor de arquivos/pastas Android (SAF) |
| **RetroAchievements (`rcheevos`)** | Sim (Hardcore & Casual) — token cifrado via Windows DPAPI | Sim (Hardcore & Casual) — token cifrado via Android Keystore (AES-256-GCM) |

> **Nota técnica — Android API 29+ (W^X / `execmem`):** A partir do Android 10 (API 29), a política de segurança W^X (*Write XOR Execute*) impede que aplicativos executem bibliotecas nativas (`.so`) baixadas dinamicamente no diretório gravável de dados do app. Por esse motivo, no **Android arm64-v8a**, todos os cores Libretro suportados são empacotados diretamente dentro do APK em `app/android/app/src/main/jniLibs/arm64-v8a/` e carregados a partir do diretório nativo somente-leitura instalado pelo sistema.

---

## Sistemas suportados (23 motores no catálogo)

| Categoria | Sistemas & Motores |
| :--- | :--- |
| **Nintendo Clássico & Portáteis** | NES (`FCEUmm`), SNES (`Snes9x`), Game Boy / Color (`Gambatte`), GBA (`mGBA`), Nintendo 64 (`Mupen64Plus-Next`), Nintendo DS (`melonDS`), Nintendo 3DS (`Azahar`), Virtual Boy (`Beetle VB`) |
| **Nintendo de mesa** | GameCube e Wii (`Dolphin`) |
| **PlayStation** | PS1 (`PCSX-ReARMed` HLE), PS2 (`LRPS2`), PSP (`PPSSPP`), PS Vita (`Vita3K`), PS3 (`RPCS3`) |
| **Sega** | Master System / Game Gear (`Genesis Plus GX`), Mega Drive / CD / 32X (`PicoDrive`), Saturn (`Beetle Saturn`), Dreamcast (`Flycast`) |
| **Outros** | Atari 2600 (`Stella`), Atari 7800 (`ProSystem`), Neo Geo Pocket (`Beetle NeoPop`) |
| **Consoles Modernos (Windows)** | Wii U (`Cemu`), Nintendo Switch (`Ryujinx` — *suporte experimental via launcher*) |

> **Nota:** Motores de consoles modernos podem exigir firmware/BIOS oficial fornecida pelo usuário na pasta `bios/` (configurável em **Ajustes > Pastas & BIOS**). Para detalhes sobre os stubs experimentais de PS3, Vita e Wii U, consulte [engine/custom_cores/README.md](engine/custom_cores/README.md).

---

## Arquitetura do Projeto

```text
universal-emu/
├── engine/                         # Workspace Rust (motor nativo + FFI)
│   ├── bridge/                     # Biblioteca C-ABI (bridge.dll / libbridge.so) consumida pelo Flutter
│   ├── libretro_host/              # Host Libretro: vídeo, OpenGL 4.5, áudio, saves, rewind e gamepad
│   ├── core_manager/               # Catálogo e gerenciamento/download de cores
│   ├── library/                    # Scanner de ROMs, metadados e hash
│   ├── retroachievements/          # Integração rcheevos (conquistas, login e sessão)
│   ├── qa_runner/                  # Ferramenta de autoavaliação automatizada (ue_self_eval)
│   └── custom_cores/               # Stubs experimentais C++/Rust (PS3, Vita, Wii U) — ver README local
├── app/                            # Interface multiplataforma em Flutter
│   ├── lib/
│   │   ├── core/                   # Bridge FFI, tema Console Archive, perfil e widgets base
│   │   └── features/               # home, library, game_detail, player, cores, profile, settings
│   ├── windows/                    # Runner Win32 (Drag & Drop, Titlebar escura, Tela cheia)
│   └── android/                    # Projeto Android/Gradle + jniLibs/arm64-v8a/ (libbridge.so + cores)
├── docs/                           # Documentação técnica e relatórios de qualidade
├── cores_catalog.json              # Catálogo padrão de cores suportados
├── LICENSE                         # Licença MIT do Universal_Emu
└── THIRD_PARTY_NOTICES.md          # Créditos e licenças de bibliotecas, cores e fontes
```

---

## Como Compilar e Executar

### Pré-requisitos

- **Rust** (toolchain `stable`): https://rustup.rs/
- **Flutter SDK** (3.x com suporte a Windows Desktop e/ou Android): https://docs.flutter.dev/get-started/install
- **Windows x64:** Visual Studio Build Tools (*Desktop development with C++*)
- **Android arm64-v8a:** Android SDK + NDK, alvo Rust `aarch64-linux-android` (`rustup target add aarch64-linux-android`) e [`cargo-ndk`](https://github.com/bbqsrc/cargo-ndk)

### Windows x64

1. **Compilar o motor nativo em Rust (`bridge.dll`):**
   ```powershell
   cd engine
   cargo build --release -p bridge
   ```

2. **Compilar a interface Flutter (Release):**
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

### Android arm64-v8a

1. **Compilar o motor nativo em Rust (`libbridge.so`) para `arm64-v8a`:**
   ```powershell
   cd engine
   cargo ndk -t arm64-v8a -o ..\app\android\app\src\main\jniLibs build --release -p bridge
   ```

2. **Garantir que os cores Libretro `.so` (`arm64-v8a`) estejam presentes em `app/android/app/src/main/jniLibs/arm64-v8a/`** (necessário devido à restrição W^X do Android API 29+).

3. **Compilar o APK de release:**
   ```powershell
   cd ..\app
   flutter pub get
   flutter build apk --release --target-platform android-arm64
   ```
   O APK gerado estará em `app/build/app/outputs/flutter-apk/app-release.apk`.

### Validação rápida (Testes e Lint)

```powershell
# Engine (Rust)
cd engine
cargo test --workspace --locked
cargo clippy --workspace --all-targets -- -D warnings

# App (Flutter)
cd ..\app
flutter analyze lib test
flutter test
```

---

## Como testar os emuladores no Windows x64

Com o Rust e as ferramentas de compilação instalados, execute na raiz do repositório:

```powershell
cargo run --manifest-path engine/Cargo.toml --release -p ue_self_eval -- --seconds 10
```

Para indicar pastas específicas de instalação e ROMs de teste:

```powershell
cargo run --manifest-path engine/Cargo.toml --release -p ue_self_eval -- --desktop "D:\Universal Emu" --roms "D:\Jogos de teste" --seconds 30
```

Os resultados locais atualizam [SELF-EVAL-REPORT.md](docs/qualidade/SELF-EVAL-REPORT.md) e [SELF-EVAL-REPORT.json](docs/qualidade/SELF-EVAL-REPORT.json). Para mantê-los separados, acrescente `--out "D:\Resultados"`. Consulte o [guia de autoavaliação](docs/qualidade/SELF-EVAL.md) para detalhes sobre a pontuação e os requisitos de BIOS/ROMs.

---

## Atalhos & Navegação

| Ação | Teclado | Controle |
| :--- | :--- | :--- |
| Navegar | `Setas` / `WASD` | `D-Pad` / `Analógico Esquerdo` |
| Confirmar / Abrir | `Enter` / `Espaço` | `A` (ou `✕`) |
| Voltar / Fechar | `Esc` / `Backspace` | `B` (ou `○`) |
| Alternar Abas | `[` / `]` | `L1` / `R1` |
| Menu Rápido | `Esc` (no jogo) | `Start` |
| Tela Cheia (Windows) | `F11` | — |

---

## Contribuição

Contribuições são muito bem-vindas! Para colaborar:

1. Faça um fork do repositório e crie uma branch descritiva (`feat/...`, `fix/...`, `docs/...`).
2. Mantenha o código limpo e validado antes de abrir o Pull Request:
   - Em `engine/`: `cargo test --workspace --locked` e `cargo clippy --workspace --all-targets -- -D warnings`.
   - Em `app/`: `flutter analyze lib test` e `flutter test`.
3. **Nunca** faça commit de ROMs, arquivos de BIOS, chaves proprietárias ou credenciais pessoais.
4. Descreva claramente no Pull Request o problema resolvido, as plataformas testadas (Windows x64 e/ou Android arm64-v8a) e como reproduzir.

---

## Licença & Créditos

O código-fonte do **Universal_Emu** é distribuído sob a [Licença MIT](LICENSE). Os créditos e licenças de APIs, cores Libretro, crates Rust, SDKs e fontes de terceiros estão listados em [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
