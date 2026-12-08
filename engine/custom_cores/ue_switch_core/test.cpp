#include "backend.h"
#include <cstring>

// Test double only, linked exclusively into this executable.
static retro_hw_render_callback hw;
static int frames, closes, detaches, samples;
bool switch_open(const char* path, const char* system, const char* saves) {
    return !strcmp(path,"test.nro") && !strcmp(system,"sys") && !strcmp(saves,"save");
}
bool switch_attach_gl(retro_hw_get_proc_address_t f) { return f != nullptr; }
void switch_detach_gl() { ++detaches; }
void switch_close() { ++closes; }
void switch_reset() {}
bool switch_frame(uintptr_t fb, const uint16_t* pads, retro_audio_sample_batch_t audio) {
    const int16_t pair[] = {7,-7};
    return fb == 42 && pads[0] == 256 && pads[3] == 0 && audio(pair,1) == 1;
}
static bool environment(unsigned cmd, void* data) {
    if (cmd == RETRO_ENVIRONMENT_SET_HW_RENDER) {
        auto& cb = *static_cast<retro_hw_render_callback*>(data);
        cb.get_current_framebuffer = []() -> uintptr_t { return 42; };
        cb.get_proc_address = [](const char*) -> retro_proc_address_t { return nullptr; };
        hw = cb;
        return cb.context_type == RETRO_HW_CONTEXT_OPENGL_CORE;
    }
    if (cmd == RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY) *static_cast<const char**>(data)="sys";
    else if (cmd == RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY) *static_cast<const char**>(data)="save";
    else return false;
    return true;
}
int main() {
    retro_set_environment(environment);
    retro_set_video_refresh([](const void* p,unsigned w,unsigned h,size_t){
        if (p == RETRO_HW_FRAME_BUFFER_VALID && w == 1280 && h == 720) ++frames;
    });
    retro_set_input_poll([](){});
    retro_set_input_state([](unsigned p,unsigned d,unsigned,unsigned i)->int16_t {
        return p == 0 && d == RETRO_DEVICE_JOYPAD && i == 8;
    });
    retro_set_audio_sample([](int16_t l,int16_t r){ if(l==7 && r==-7) ++samples; });
    retro_init();
    retro_game_info game{"bad",nullptr,0,nullptr};
    if (retro_load_game(nullptr) || retro_load_game(&game)) return 1;
    game.path = "test.nro";
    if (!retro_load_game(&game) || retro_load_game(&game)) return 2;
    retro_run();
    hw.context_reset();
    retro_run();
    hw.context_destroy();
    retro_run();
    retro_unload_game();
    retro_deinit();
    return frames == 1 && samples == 1 && closes == 1 && detaches == 1 ? 0 : 3;
}
