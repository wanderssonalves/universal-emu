#pragma once
#include "libretro.h"

// Boundary for a statically linked NativeAOT backend. Copy paths on open.
// Only call the frontend from the emulation thread, never a GPU/audio worker.
extern "C" {
bool switch_open(const char* path, const char* system, const char* saves);
bool switch_attach_gl(retro_hw_get_proc_address_t resolve);
void switch_detach_gl();
bool switch_frame(uintptr_t framebuffer, const uint16_t* buttons,
                  retro_audio_sample_batch_t audio);
void switch_reset();
void switch_close();
}
