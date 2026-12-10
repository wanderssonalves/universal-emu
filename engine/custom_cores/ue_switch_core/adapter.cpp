#include "backend.h"
#include <cstdio>
#include <cstring>

namespace {
retro_environment_t env{};
retro_video_refresh_t video{};
retro_audio_sample_batch_t batch{};
retro_audio_sample_t sample{};
retro_input_poll_t poll{};
retro_input_state_t input{};
retro_hw_render_callback hw{};
retro_rumble_interface rumble{};
retro_sensor_interface sensor{};
bool loaded{}, attached{}, vk_mode{}, has_rumble{}, has_sensor{};
bool hot_swap_valid{};
bool hot_swap_docked = true;
uint8_t hot_swap_profile = 1;
unsigned video_width = 1280;
unsigned video_height = 720;

void sync_switch_vars() {
    if (!env) return;
    bool updated = false;
    if (!env(RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE, &updated) || !updated) return;
    retro_variable var{"ue_switch_docked_mode", nullptr};
    if (env(RETRO_ENVIRONMENT_GET_VARIABLE, &var) && var.value) {
        hot_swap_docked = (std::strcmp(var.value, "handheld") != 0);
        hot_swap_valid = true;
    }
    retro_variable pvar{"ue_switch_controller_profile", nullptr};
    if (env(RETRO_ENVIRONMENT_GET_VARIABLE, &pvar) && pvar.value) {
        if (std::strcmp(pvar.value, "handheld") == 0) hot_swap_profile = 0;
        else if (std::strcmp(pvar.value, "pro") == 0) hot_swap_profile = 1;
        else if (std::strcmp(pvar.value, "dual_joycon") == 0) hot_swap_profile = 2;
        else if (std::strcmp(pvar.value, "joycon_right") == 0) hot_swap_profile = 3;
        else if (std::strcmp(pvar.value, "joycon_left") == 0) hot_swap_profile = 4;
        hot_swap_valid = true;
    }
}

void detach() {
    if (attached) switch_detach_gl();
    attached = false;
}

void attach() {
    detach();
    if (loaded) attached = switch_attach_gl(hw.get_proc_address);
    if (loaded && !attached) env(RETRO_ENVIRONMENT_SHUTDOWN, nullptr);
}

size_t audio(const int16_t* data, size_t count) {
    if (!data) return 0;
    if (batch) return batch(data, count);
    if (!sample) return 0;
    for (size_t i = 0; i < count; ++i) sample(data[2*i], data[2*i+1]);
    return count;
}
}

unsigned retro_api_version() { return RETRO_API_VERSION; }
void retro_set_environment(retro_environment_t f) { env = f; }
void retro_set_video_refresh(retro_video_refresh_t f) { video = f; }
void retro_set_audio_sample(retro_audio_sample_t f) { sample = f; }
void retro_set_audio_sample_batch(retro_audio_sample_batch_t f) { batch = f; }
void retro_set_input_poll(retro_input_poll_t f) { poll = f; }
void retro_set_input_state(retro_input_state_t f) { input = f; }
void retro_get_system_info(retro_system_info* info) {
    if (info) *info = {"Universal Emu Switch", "0.2", "nsp|xci|nca|nro", true, false};
}
void retro_get_system_av_info(retro_system_av_info* info) {
    switch_get_dimensions(&video_width, &video_height);
    if (info) *info = {{video_width, video_height, video_width, video_height, 16.0f/9.0f}, {60.0, 48000.0}};
}
void retro_init() {}
bool retro_load_game(const retro_game_info* game) {
    if (loaded || !game || !game->path || !*game->path || !env ||
        !video || !poll || !input || (!batch && !sample)) return false;
    const char *system = nullptr, *saves = nullptr;
    if (!env(RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY, &system) || !system || !*system ||
        !env(RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY, &saves) || !saves || !*saves) return false;
    loaded = switch_open(game->path, system, saves);
    if (!loaded) return false;
    has_rumble = env(RETRO_ENVIRONMENT_GET_RUMBLE_INTERFACE, &rumble) && rumble.set_rumble_state != nullptr;
    switch_set_rumble_callback(has_rumble ? rumble.set_rumble_state : nullptr);
    has_sensor = env(RETRO_ENVIRONMENT_GET_SENSOR_INTERFACE, &sensor) &&
                 sensor.set_sensor_state != nullptr &&
                 sensor.get_sensor_input != nullptr;
    if (has_sensor) {
        sensor.set_sensor_state(0, RETRO_SENSOR_ACCELEROMETER_ENABLE, 60);
        sensor.set_sensor_state(0, RETRO_SENSOR_GYROSCOPE_ENABLE, 60);
    }
    switch_get_dimensions(&video_width, &video_height);
    vk_mode = switch_is_vulkan();
    if (vk_mode) {
        unsigned fmt = RETRO_PIXEL_FORMAT_XRGB8888;
        if (!env(RETRO_ENVIRONMENT_SET_PIXEL_FORMAT, &fmt)) {
            switch_close();
            loaded = false;
            return false;
        }
        attached = false;
        return true;
    }
    hw = {};
    hw.context_type = RETRO_HW_CONTEXT_OPENGL_CORE;
    hw.version_major = 4;
    hw.version_minor = 5;
    hw.bottom_left_origin = true;
    hw.context_reset = attach;
    hw.context_destroy = detach;
    if (!env(RETRO_ENVIRONMENT_SET_HW_RENDER, &hw) ||
        !hw.get_proc_address || !hw.get_current_framebuffer) {
        switch_close();
        loaded = false;
        return false;
    }
    return true;
}
void retro_run() {
    if (vk_mode && !attached) {
        if (loaded) attached = switch_attach_vk();
        if (!attached) { env(RETRO_ENVIRONMENT_SHUTDOWN, nullptr); return; }
    }
    if (!attached) return;
    poll();
    sync_switch_vars();
    SwitchPadInput pads[4]{};
    if (hot_swap_valid) {
        pads[0].reserved[0] = static_cast<uint8_t>(0x80u | ((hot_swap_profile & 0x07u) << 1) | (hot_swap_docked ? 1u : 0u));
    }
    if (input(0, RETRO_DEVICE_POINTER, 0, RETRO_DEVICE_ID_POINTER_PRESSED)) {
        pads[0].reserved[1] = 1;
    }
    for (unsigned p = 0; p < 4; ++p) {
        uint16_t mask = 0;
        for (unsigned i = 0; i < 16; ++i)
            if (input(p, RETRO_DEVICE_JOYPAD, 0, i)) mask |= static_cast<uint16_t>(1u << i);
        const int16_t lx = input(p, RETRO_DEVICE_ANALOG, RETRO_DEVICE_INDEX_ANALOG_LEFT, RETRO_DEVICE_ID_ANALOG_X);
        const int16_t ly = input(p, RETRO_DEVICE_ANALOG, RETRO_DEVICE_INDEX_ANALOG_LEFT, RETRO_DEVICE_ID_ANALOG_Y);
        const int16_t rx = input(p, RETRO_DEVICE_ANALOG, RETRO_DEVICE_INDEX_ANALOG_RIGHT, RETRO_DEVICE_ID_ANALOG_X);
        const int16_t ry = input(p, RETRO_DEVICE_ANALOG, RETRO_DEVICE_INDEX_ANALOG_RIGHT, RETRO_DEVICE_ID_ANALOG_Y);
        pads[p].buttons = mask;
        pads[p].lx = lx;
        pads[p].ly = ly;
        pads[p].rx = rx;
        pads[p].ry = ry;
        pads[p].connected = (p == 0 || mask != 0 || lx != 0 || ly != 0 || rx != 0 || ry != 0) ? 1 : 0;
        if (has_sensor && p == 0) {
            pads[p].has_motion = 1;
            pads[p].accel[0] = sensor.get_sensor_input(0, RETRO_SENSOR_ACCELEROMETER_X);
            pads[p].accel[1] = sensor.get_sensor_input(0, RETRO_SENSOR_ACCELEROMETER_Y);
            pads[p].accel[2] = sensor.get_sensor_input(0, RETRO_SENSOR_ACCELEROMETER_Z);
            pads[p].gyro[0] = sensor.get_sensor_input(0, RETRO_SENSOR_GYROSCOPE_X);
            pads[p].gyro[1] = sensor.get_sensor_input(0, RETRO_SENSOR_GYROSCOPE_Y);
            pads[p].gyro[2] = sensor.get_sensor_input(0, RETRO_SENSOR_GYROSCOPE_Z);
        }
    }
    if (vk_mode) {
        const void* pixels = nullptr;
        unsigned w = video_width, h = video_height;
        const int ready = switch_frame_vk(&pixels, &w, &h, pads, audio);
        if (ready < 0) { detach(); env(RETRO_ENVIRONMENT_SHUTDOWN, nullptr); return; }
        if (ready && pixels) video(pixels, w, h, static_cast<size_t>(w) * 4);
        else video(nullptr, video_width, video_height, 0);
        return;
    }
    const int ready = switch_frame(hw.get_current_framebuffer(), pads, audio);
    if (ready < 0) { detach(); env(RETRO_ENVIRONMENT_SHUTDOWN, nullptr); return; }
    video(ready ? RETRO_HW_FRAME_BUFFER_VALID : nullptr, video_width, video_height, 0);
}
void retro_reset() { if (loaded) switch_reset(); }
void retro_unload_game() {
    if (has_sensor) {
        sensor.set_sensor_state(0, RETRO_SENSOR_ACCELEROMETER_DISABLE, 0);
        sensor.set_sensor_state(0, RETRO_SENSOR_GYROSCOPE_DISABLE, 0);
        has_sensor = false;
    }
    has_rumble = false;
    switch_set_rumble_callback(nullptr);
    detach();
    if (loaded) switch_close();
    loaded = false;
}
void retro_deinit() { retro_unload_game(); }
size_t retro_serialize_size() { return 0; }
bool retro_serialize(void*, size_t) { return false; }
bool retro_unserialize(const void*, size_t) { return false; }
void* retro_get_memory_data(unsigned) { return nullptr; }
size_t retro_get_memory_size(unsigned) { return 0; }
void retro_set_controller_port_device(unsigned, unsigned) {}
void retro_cheat_reset() {}
void retro_cheat_set(unsigned, bool, const char*) {}
bool retro_load_game_special(unsigned, const retro_game_info*, size_t) { return false; }
unsigned retro_get_region() { return RETRO_REGION_NTSC; }
