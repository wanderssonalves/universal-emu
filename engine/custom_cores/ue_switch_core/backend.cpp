#include "backend.h"
#include <windows.h>
#include <filesystem>
#include <string>
#include <hostfxr.h>
#include <coreclr_delegates.h>

namespace {
namespace fs = std::filesystem;
using Dispatch = int (*)(int, intptr_t, intptr_t, intptr_t);
using FirmwareOp = int (*)(int, intptr_t, intptr_t, intptr_t, int);
Dispatch dispatch{};
FirmwareOp firmware_op{};
std::string content, systemDir;
retro_hw_get_proc_address_t proc{};
retro_set_rumble_state_t rumble_cb{};
bool live{}, restart{};

bool bind_runtime() {
    if (dispatch && firmware_op) return true;
    HMODULE self{};
    wchar_t name[32768];
    if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
            GET_MODULE_HANDLE_EX_FLAG_PIN,
            reinterpret_cast<LPCWSTR>(&dispatch), &self)) return false;
    auto n = GetModuleFileNameW(self, name, 32768);
    if (!n || n >= 32768) return false;
    auto dir = fs::path(name).parent_path() / L"ue_switch";
    auto root = dir / L"dotnet";
    auto fxr = root / L"host" / L"fxr";
    fs::path library;
    for (const auto& e : fs::directory_iterator(fxr))
        if (e.is_directory() && e.path().filename().wstring().rfind(L"10.",0)==0)
            library = e.path() / L"hostfxr.dll";
    if (library.empty()) return false;
    static HMODULE module = LoadLibraryExW(library.c_str(), nullptr,
        LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (!module) return false;
    auto init = reinterpret_cast<hostfxr_initialize_for_runtime_config_fn>(GetProcAddress(module,"hostfxr_initialize_for_runtime_config"));
    auto get = reinterpret_cast<hostfxr_get_runtime_delegate_fn>(GetProcAddress(module,"hostfxr_get_runtime_delegate"));
    auto close = reinterpret_cast<hostfxr_close_fn>(GetProcAddress(module,"hostfxr_close"));
    if (!init || !get || !close) return false;
    hostfxr_initialize_parameters params{sizeof(params), nullptr, root.c_str()};
    hostfxr_handle ctx{};
    if (init((dir/L"SwitchHost.runtimeconfig.json").c_str(), &params, &ctx)<0 || !ctx) return false;
    load_assembly_and_get_function_pointer_fn load{};
    auto rc = get(ctx,hdt_load_assembly_and_get_function_pointer,reinterpret_cast<void**>(&load));
    close(ctx);
    if (rc<0 || !load) return false;
    if (load((dir/L"SwitchHost.dll").c_str(),L"Entry, SwitchHost",L"Dispatch",
        UNMANAGEDCALLERSONLY_METHOD,nullptr,reinterpret_cast<void**>(&dispatch))!=0 || !dispatch)
        return false;
    load((dir/L"SwitchHost.dll").c_str(),L"Entry, SwitchHost",L"FirmwareOp",
        UNMANAGEDCALLERSONLY_METHOD,nullptr,reinterpret_cast<void**>(&firmware_op));
    return true;
}
bool open_saved() {
    live = dispatch(0,reinterpret_cast<intptr_t>(content.c_str()),
                    reinterpret_cast<intptr_t>(systemDir.c_str()),0)==1;
    return live;
}
}

bool switch_open(const char* path,const char* system,const char*) {
    try {
        if (!path || !system || live || !bind_runtime()) return false;
        content=path;
        systemDir=system;
        return open_saved();
    } catch (...) { return false; }
}
bool switch_is_vulkan() {
    return dispatch && dispatch(5, 0, 0, 0) == 1;
}
void switch_detach_gl() {
    if (live) dispatch(3,0,0,0);
    live=false;
}
bool switch_attach_gl(retro_hw_get_proc_address_t resolve) {
    proc=resolve;
    if (!proc || (!live && !open_saved())) return false;
    return dispatch(1,reinterpret_cast<intptr_t>(proc),0,0)==1;
}
bool switch_attach_vk() {
    if (!live && !open_saved()) return false;
    return dispatch(1,0,0,0)==1;
}
int switch_frame(uintptr_t fbo,const SwitchPadInput* pads,retro_audio_sample_batch_t audio) {
    if (restart) {
        restart=false;
        switch_detach_gl();
        if (!switch_attach_gl(proc)) return -1;
    }
    if (!live) return -1;
    int rc=dispatch(2,fbo,reinterpret_cast<intptr_t>(pads),reinterpret_cast<intptr_t>(audio));
    if (rc<0) switch_detach_gl();
    return rc;
}
int switch_frame_vk(const void** out_pixels, unsigned* out_w, unsigned* out_h, const SwitchPadInput* pads, retro_audio_sample_batch_t audio) {
    struct VkFrameOut { intptr_t pixels; int32_t width; int32_t height; };
    if (restart) {
        restart=false;
        switch_detach_gl();
        if (!switch_attach_vk()) return -1;
    }
    if (!live) return -1;
    VkFrameOut out{};
    int rc=dispatch(2,reinterpret_cast<intptr_t>(&out),reinterpret_cast<intptr_t>(pads),reinterpret_cast<intptr_t>(audio));
    if (rc<0) { switch_detach_gl(); return rc; }
    if (rc==1 && out_pixels && out_w && out_h) {
        *out_pixels = reinterpret_cast<const void*>(out.pixels);
        *out_w = static_cast<unsigned>(out.width);
        *out_h = static_cast<unsigned>(out.height);
    }
    return rc;
}
void switch_get_dimensions(unsigned* width, unsigned* height) {
    if (!width || !height) return;
    *width = 1280;
    *height = 720;
    if (!dispatch) return;
    uint32_t dims[2]{1280, 720};
    if (dispatch(4, reinterpret_cast<intptr_t>(dims), 0, 0) == 1 && dims[0] > 0 && dims[1] > 0) {
        *width = dims[0];
        *height = dims[1];
    }
}
void switch_set_rumble_callback(retro_set_rumble_state_t cb) {
    rumble_cb = cb;
    if (dispatch) dispatch(6, reinterpret_cast<intptr_t>(rumble_cb), 0, 0);
}
void switch_reset() { restart=live; }
void switch_close() {
    switch_detach_gl();
    restart=false;
    proc=nullptr;
    content.clear();
    systemDir.clear();
}

extern "C" {
__declspec(dllexport) int ue_switch_get_firmware_version(const char* system_dir, char* out_ver, int out_cap) {
    try {
        if (!system_dir || !bind_runtime() || !firmware_op) return -1;
        return firmware_op(0, reinterpret_cast<intptr_t>(system_dir), 0, reinterpret_cast<intptr_t>(out_ver), out_cap);
    } catch (...) { return -1; }
}
__declspec(dllexport) int ue_switch_install_firmware(const char* system_dir, const char* source_path, char* out_ver, int out_cap) {
    try {
        if (!system_dir || !source_path || !bind_runtime() || !firmware_op) return -1;
        return firmware_op(1, reinterpret_cast<intptr_t>(system_dir), reinterpret_cast<intptr_t>(source_path), reinterpret_cast<intptr_t>(out_ver), out_cap);
    } catch (...) { return -1; }
}
}
