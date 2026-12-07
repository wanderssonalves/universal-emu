---
name: flutter-rust-bridge-architect
description: Arquitetura FFI de alta performance com flutter_rust_bridge v2+, streaming assíncrono de vídeo/estado e build cruzado Windows e Android.
---

# Flutter-Rust Bridge Architect

## Regra de Ouro
Nunca bloquear a UI thread do Flutter nem o executor async do Tokio. Toda emulação roda em `std::thread::spawn` dedicada com controle preciso de frame pacing (`Instant` / sleep adaptativo para cravar 59.94/60.00 FPS).

## Entrega de Frames de Vídeo
- Em vez de serializar arrays gigantes de bytes a cada frame via JSON/codec lento, expor framebuffer compartilhado (`Arc<RwLock<FrameBuffer>>` ou `FlutterTexture` / `dart:ui decodeImageFromPixels` com buffer pré-alocado) e notificar a UI via stream leve contendo apenas `width`, `height`, `frame_id` e métricas de FPS.

## Gerenciamento de Estado da Sessão
- Usar canais de comando (`crossbeam_channel::Sender<EmuCommand>`) do Flutter → Rust para ações instantâneas:
  - `Pause`, `Resume`, `Reset`, `SaveState(slot)`, `LoadState(slot)`, `UpdateInput(port, bitmask)`, `SetFastForward(multiplier)`, `Stop`.

## Compatibilidade Multiplataforma
- Manter `Cargo.toml` preparado para compilar `cdylib` e `staticlib`.
- Garantir que todas as dependências Rust compilem tanto em `x86_64-pc-windows-*` quanto em `aarch64-linux-android` (via `cargo-ndk` + NDK r26+), evitando bibliotecas que dependam de X11/Wayland ou OpenSSL nativo do sistema (preferir `rustls` para HTTPS).
