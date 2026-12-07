---
name: libretro-c-abi-specialist
description: Especialista na C-ABI do libretro.h em Rust, carregamento dinâmico via libloading, conversão de pixel formats, ring-buffer de áudio, saves e gerenciamento seguro de memória FFI.
---

# Libretro C-ABI Specialist

## Ciclo de Vida Obrigatório do Core
1. Carregar biblioteca dinâmica via `libloading::Library`.
2. Resolver símbolos C: `retro_api_version`, `retro_get_system_info`, `retro_get_system_av_info`, `retro_set_environment`, `retro_set_video_refresh`, `retro_set_audio_sample`, `retro_set_audio_sample_batch`, `retro_set_input_poll`, `retro_set_input_state`, `retro_init`, `retro_load_game`, `retro_run`, `retro_unload_game`, `retro_deinit`, `retro_reset`, `retro_serialize_size`, `retro_serialize`, `retro_unserialize`, `retro_get_memory_data`, `retro_get_memory_size`.
3. Registrar os 5 callbacks obrigatórios antes de chamar `retro_init()`.
4. Chamar `retro_init()`, preencher `retro_game_info` (respeitando `need_fullpath` de `retro_system_info`: se `true`, passar apenas o path em `CString`; se `false`, carregar bytes na memória e passar `data` + `size`), e chamar `retro_load_game()`.

## Environment Callback (`retro_environment_t`)
Implementar suporte explícito aos comandos essenciais:
- `RETRO_ENVIRONMENT_SET_PIXEL_FORMAT` (10): Aceitar `RETRO_PIXEL_FORMAT_0RGB1555` (0), `RETRO_PIXEL_FORMAT_XRGB8888` (1) e `RETRO_PIXEL_FORMAT_RGB565` (2). Armazenar o formato escolhido no estado da sessão.
- `RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY` (9): Retornar o caminho absoluto da pasta de BIOS configurada pelo usuário (`CString` com lifetime válido durante toda a sessão).
- `RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY` (31): Retornar o caminho absoluto da pasta de saves (`CString` com lifetime válido durante toda a sessão).
- `RETRO_ENVIRONMENT_GET_CAN_DUPE` (3): Retornar `true` para permitir frames duplicados (`data == null` em `video_refresh`).
- `RETRO_ENVIRONMENT_SET_INPUT_DESCRIPTORS` (11) e `RETRO_ENVIRONMENT_SET_CONTROLLER_INFO` (35): Retornar `true` sem falhar.
- `RETRO_ENVIRONMENT_GET_LOG_INTERFACE` (27): Fornecer callback de log redirecionando mensagens do core para `tracing`/`log` em Rust.
- `RETRO_ENVIRONMENT_SET_GEOMETRY` (37) e `RETRO_ENVIRONMENT_SET_SYSTEM_AV_INFO` (32): Atualizar resolução dinâmica (`base_width`, `base_height`, `aspect_ratio`) e sample rate de áudio em tempo real.

## Pipeline de Vídeo (`retro_video_refresh_t`)
- Se `data.is_null()`, reutilizar o último framebuffer válido (frame dupe).
- Respeitar estritamente o `pitch` (bytes por linha, que pode ser maior que `width * bytes_per_pixel` por alinhamento de memória).
- Converter cada linha para **RGBA8888** (4 bytes por pixel) para compatibilidade universal com texturas Flutter/GPU:
  - `RGB565`: `r = ((p >> 11) & 0x1F) * 255 / 31`, `g = ((p >> 5) & 0x3F) * 255 / 63`, `b = (p & 0x1F) * 255 / 31`, `a = 255`.
  - `XRGB8888`: extrair R, G, B ignorando byte X e forçar `A = 255`.
  - `0RGB1555`: extrair 5 bits por canal (`0x1F`) e escalar para `0..255` com `A = 255`.

## Pipeline de Áudio
- Implementar tanto `retro_audio_sample_batch_t` (frames estéreo intercalados `i16 [L, R]`) quanto `retro_audio_sample_t` (sample único `left: i16`, `right: i16`).
- Enviar samples para um lock-free ring buffer (`ringbuf`) consumido pela thread de saída de áudio (`cpal`), evitando engasgos e dessincronização.

## Saves e Save States
- Ao carregar um jogo, verificar `retro_get_memory_data(RETRO_MEMORY_SAVE_RAM)` e `retro_get_memory_size(RETRO_MEMORY_SAVE_RAM)`. Se existir arquivo `.srm`/`.sav` no disco, copiar para o ponteiro retornado. Salvar periodicamente e ao encerrar a sessão.
- Save States: consultar `retro_serialize_size()`, alocar `Vec<u8>`, chamar `retro_serialize()` e gravar em arquivo `.state`.
