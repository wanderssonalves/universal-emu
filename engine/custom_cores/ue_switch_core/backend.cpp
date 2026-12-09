#include "backend.h"
#include <windows.h>
#include <filesystem>
#include <string>
#include <hostfxr.h>
#include <coreclr_delegates.h>

namespace {
namespace fs = std::filesystem;
using Dispatch = int (*)(int, intptr_t, intptr_t, intptr_t);
Dispatch dispatch{};
std::string content, systemDir;
retro_hw_get_proc_address_t proc{};
bool live{}, restart{};

bool bind_runtime() {
    if (dispatch) return true;
    HMODULE self{};
    wchar_t name[32768];
    if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
            GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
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
    return load((dir/L"SwitchHost.dll").c_str(),L"Entry, SwitchHost",L"Dispatch",
        UNMANAGEDCALLERSONLY_METHOD,nullptr,reinterpret_cast<void**>(&dispatch))==0 && dispatch;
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
void switch_detach_gl() {
    if (live) dispatch(3,0,0,0);
    live=false;
}
bool switch_attach_gl(retro_hw_get_proc_address_t resolve) {
    proc=resolve;
    if (!proc || (!live && !open_saved())) return false;
    return dispatch(1,reinterpret_cast<intptr_t>(proc),0,0)==1;
}
int switch_frame(uintptr_t fbo,const uint16_t* buttons,retro_audio_sample_batch_t audio) {
    if (restart) {
        restart=false;
        switch_detach_gl();
        if (!switch_attach_gl(proc)) return -1;
    }
    if (!live) return -1;
    int rc=dispatch(2,fbo,reinterpret_cast<intptr_t>(buttons),reinterpret_cast<intptr_t>(audio));
    if (rc<0) switch_detach_gl();
    return rc;
}
void switch_reset() { restart=live; }
void switch_close() {
    switch_detach_gl();
    restart=false;
    proc=nullptr;
    content.clear();
    systemDir.clear();
}
