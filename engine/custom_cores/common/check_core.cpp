#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <cstdio>
#include <cwchar>
#define RETRO_IMPORT_SYMBOLS
#include "libretro.h"

int wmain(int argc, wchar_t** argv) {
    if (argc != 2) return 2;
    HMODULE dll = LoadLibraryExW(argv[1], nullptr,
        LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
    if (!dll) {
        std::fwprintf(stderr, L"LoadLibraryExW(%ls): %lu\n", argv[1], GetLastError());
        return 1;
    }
    const char* symbols[] = {
        "retro_api_version", "retro_get_system_info", "retro_get_system_av_info",
        "retro_set_environment", "retro_set_video_refresh", "retro_set_audio_sample",
        "retro_set_audio_sample_batch", "retro_set_input_poll", "retro_set_input_state",
        "retro_init", "retro_deinit", "retro_load_game", "retro_unload_game",
        "retro_run", "retro_reset", "retro_serialize_size", "retro_serialize",
        "retro_unserialize", "retro_get_memory_data", "retro_get_memory_size",
        "retro_set_controller_port_device", "retro_cheat_reset", "retro_cheat_set",
        "retro_load_game_special", "retro_get_region"
    };
    bool ok = true;
    for (const auto* symbol : symbols) {
        if (!GetProcAddress(dll, symbol)) {
            std::fprintf(stderr, "Export ausente: %s\n", symbol);
            ok = false;
        }
    }
    using ApiVersion = decltype(&retro_api_version);
    auto version = reinterpret_cast<ApiVersion>(GetProcAddress(dll, "retro_api_version"));
    if (version && version() != RETRO_API_VERSION) {
        std::fprintf(stderr, "Versao libretro incompativel\n");
        ok = false;
    }
    FreeLibrary(dll);
    return ok ? 0 : 1;
}
