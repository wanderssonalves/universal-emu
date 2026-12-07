# Universal Emu

Hub modular e multiplataforma (PC e Mobile) para emulação de jogos retrô, focado em:
- **Liberdade de escolha:** instale e remova apenas os emuladores (*cores*) que você realmente usa.
- **Biblioteca limpa:** organização automática por sistema, hash e metadados, sem poluição visual.
- **Leveza e performance:** motor nativo em **Rust** + interface fluida em **Flutter**.

---

## Arquitetura

```text
universal-emu/
├── engine/                 # Motor em Rust (compartilhado entre PC e Mobile)
│   ├── libretro_host/      # Carregamento dinâmico de cores (.dll/.so), vídeo, áudio e input
│   ├── core_manager/       # Download, atualização e remoção de cores sob demanda
│   ├── library/            # Scanner de ROMs, hash (CRC32/SHA-1) e catálogo local
│   └── bridge/             # API pública exposta para o Flutter (FFI)
├── app/                    # Interface multiplataforma em Flutter
│   └── lib/main.dart       # Shell inicial (Biblioteca, Emuladores, Ajustes)
└── cores_catalog.json      # Exemplo de catálogo remoto de cores disponíveis
```

---

## Pré-requisitos

1. **Rust (toolchain stable):** https://rustup.rs/
2. **Flutter SDK:** https://docs.flutter.dev/get-started/install

---

## Próximos Passos

1. Instalar Rust e Flutter.
2. Validar o workspace Rust:
   ```bash
   cd engine
   cargo check
   ```
3. Inicializar as plataformas do Flutter dentro de `app/`:
   ```bash
   cd app
   flutter create . --platforms=windows,android,linux,macos,ios
   flutter run
   ```
4. Integrar `flutter_rust_bridge` entre `engine/bridge` e `app/`.
