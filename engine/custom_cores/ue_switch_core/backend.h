#pragma once
#include <cstddef>
#include <cstdint>
#include "libretro.h"

struct SwitchPadInput {
    uint16_t buttons;
    int16_t lx;
    int16_t ly;
    int16_t rx;
    int16_t ry;
    uint8_t connected;
    uint8_t has_motion;
    uint8_t reserved[2];
    float accel[3];
    float gyro[3];
};

bool switch_open(const char* path, const char* system, const char* saves);
bool switch_is_vulkan();
bool switch_attach_gl(retro_hw_get_proc_address_t resolve);
bool switch_attach_vk();
void switch_detach_gl();
int switch_frame(uintptr_t fbo, const SwitchPadInput* pads, retro_audio_sample_batch_t audio);
int switch_frame_vk(const void** out_pixels, unsigned* out_w, unsigned* out_h, const SwitchPadInput* pads, retro_audio_sample_batch_t audio);
void switch_get_dimensions(unsigned* width, unsigned* height);
void switch_set_rumble_callback(retro_set_rumble_state_t cb);
void switch_reset();
void switch_close();

extern "C" {
__declspec(dllexport) int ue_switch_get_firmware_version(const char* system_dir, char* out_ver, int out_cap);
__declspec(dllexport) int ue_switch_install_firmware(const char* system_dir, const char* source_path, char* out_ver, int out_cap);
}
