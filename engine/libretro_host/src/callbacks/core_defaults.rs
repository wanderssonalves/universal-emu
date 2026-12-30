//! Tabela centralizada de variáveis padrão de cores, resolução interna 3D e aceleração por hardware.

use std::collections::HashMap;
use std::ffi::c_char;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{OnceLock, RwLock};

use super::{CallbackContext, VARS_DIRTY_GLOBAL};

static HW_ACCEL_N64_PSP: AtomicBool = AtomicBool::new(true);
static CORE_RESOLUTIONS: OnceLock<RwLock<HashMap<String, u32>>> = OnceLock::new();

pub fn set_hw_accel_n64_psp(enabled: bool) {
    HW_ACCEL_N64_PSP.store(enabled, Ordering::SeqCst);
    VARS_DIRTY_GLOBAL.store(true, Ordering::SeqCst);
}

pub fn hw_accel_n64_psp() -> bool {
    HW_ACCEL_N64_PSP.load(Ordering::SeqCst)
}

/// Escala padrão de resolução interna para cores 3D (`1x` Nativo no Android, `2x` no Desktop).
pub fn default_3d_resolution_scale(is_android: bool) -> u32 {
    if is_android {
        1
    } else {
        2
    }
}

fn normalize_resolution_core_key(core_id: &str) -> String {
    let trimmed = core_id.trim().to_ascii_lowercase();
    let stripped = trimmed
        .strip_suffix("_libretro_android")
        .or_else(|| trimmed.strip_suffix("_libretro"))
        .unwrap_or(&trimmed);
    let stripped = stripped.strip_prefix("lib").unwrap_or(stripped);
    match stripped {
        "dolphin" | "gc" | "gamecube" | "wii" => "dolphin".to_string(),
        "ppsspp" | "psp" => "ppsspp".to_string(),
        "citra" | "azahar" | "3ds" | "n3ds" => "citra".to_string(),
        "flycast" | "reicast" | "dreamcast" | "dc" => "flycast".to_string(),
        "mupen64plus_next"
        | "mupen64plus_next_gles3"
        | "mupen64plus-next"
        | "mupen64plus"
        | "n64" => "mupen64plus".to_string(),
        "pcsx2" | "lrps2" | "ps2" => "pcsx2".to_string(),
        "pcsx_rearmed" | "ps1" | "psx" => "pcsx_rearmed".to_string(),
        "play" | "play!" => "play".to_string(),
        other => other.to_string(),
    }
}

pub fn set_core_resolution(core_id: &str, scale: u32) {
    let key = normalize_resolution_core_key(core_id);
    let clamped = scale.clamp(1, 4);
    let lock = CORE_RESOLUTIONS.get_or_init(|| RwLock::new(HashMap::new()));
    if let Ok(mut map) = lock.write() {
        map.insert(key, clamped);
    }
    VARS_DIRTY_GLOBAL.store(true, Ordering::SeqCst);
}

pub fn get_core_resolution(core_id: &str, default_scale: u32) -> u32 {
    let key = normalize_resolution_core_key(core_id);
    CORE_RESOLUTIONS
        .get()
        .and_then(|lock| lock.read().ok())
        .and_then(|map| map.get(&key).copied())
        .unwrap_or(default_scale)
        .clamp(1, 4)
}

/// Resolve valores padrão hardcoded para variáveis conhecidas de cores libretro.
pub(super) fn lookup_hardcoded_core_var(ctx: &CallbackContext, key_bytes: &[u8]) -> *const c_char {
    lookup_hardcoded_core_var_for_platform(ctx, key_bytes, cfg!(target_os = "android"))
}

/// Resolve valores padrão hardcoded parametrizados pela plataforma (`is_android`).
pub(crate) fn lookup_hardcoded_core_var_for_platform(
    ctx: &CallbackContext,
    key_bytes: &[u8],
    is_android: bool,
) -> *const c_char {
    let default_3d_scale = default_3d_resolution_scale(is_android);
    match key_bytes {
        b"pcsx2_bios" => ctx
            .ps2_bios
            .as_ref()
            .map_or(std::ptr::null(), |name| name.as_ptr()),
        // PSP (PPSSPP)
        b"ppsspp_backend" => c"opengl".as_ptr(),
        b"ppsspp_software_rendering" => {
            if hw_accel_n64_psp() {
                c"disabled".as_ptr()
            } else {
                c"enabled".as_ptr()
            }
        }
        b"ppsspp_internal_resolution" => match get_core_resolution("ppsspp", default_3d_scale) {
            1 => c"480x272".as_ptr(),
            2 => c"960x544".as_ptr(),
            3 => c"1440x816".as_ptr(),
            _ => c"1920x1088".as_ptr(),
        },
        b"ppsspp_gpu_hardware_transform" => c"enabled".as_ptr(),
        b"ppsspp_vertex_cache" => c"enabled".as_ptr(),
        b"ppsspp_lazy_texture_caching" => c"enabled".as_ptr(),
        b"ppsspp_fast_memory" => c"enabled".as_ptr(),
        b"ppsspp_auto_frameskip" => c"disabled".as_ptr(),
        b"ppsspp_block_transfer_gpu" => c"enabled".as_ptr(),
        b"ppsspp_texture_filtering" => c"auto".as_ptr(),
        b"ppsspp_anisotropic_filtering" => {
            if get_core_resolution("ppsspp", default_3d_scale) >= 2 {
                c"4x".as_ptr()
            } else {
                c"off".as_ptr()
            }
        }
        b"ppsspp_spline_quality" => {
            if is_android {
                c"low".as_ptr()
            } else {
                std::ptr::null()
            }
        }
        b"ppsspp_duplicate_frames" => {
            if is_android {
                c"disabled".as_ptr()
            } else {
                std::ptr::null()
            }
        }
        // Nintendo 64 (Mupen64Plus-Next)
        b"mupen64plus-rdp-plugin" => {
            if hw_accel_n64_psp() {
                c"gliden64".as_ptr()
            } else {
                c"angrylion".as_ptr()
            }
        }
        b"mupen64plus-rsp-plugin" => {
            if hw_accel_n64_psp() {
                c"hle".as_ptr()
            } else {
                c"parallel".as_ptr()
            }
        }
        b"mupen64plus-43screensize" => match get_core_resolution("mupen64plus", default_3d_scale) {
            1 => c"640x480".as_ptr(),
            3 => c"1920x1440".as_ptr(),
            _ => c"1280x960".as_ptr(),
        },
        b"mupen64plus-169screensize" => {
            match get_core_resolution("mupen64plus", default_3d_scale) {
                1 => c"640x360".as_ptr(),
                3 => c"1920x1080".as_ptr(),
                _ => c"1280x720".as_ptr(),
            }
        }
        b"mupen64plus-EnableShadersStorage" => c"True".as_ptr(),
        b"mupen64plus-ThreadedRenderer" => c"True".as_ptr(),
        b"mupen64plus-EnableCopyColorToRDRAM" => c"Async".as_ptr(),
        b"mupen64plus-EnableCopyDepthToRDRAM" => {
            if is_android {
                c"Off".as_ptr()
            } else {
                c"Software".as_ptr()
            }
        }
        b"mupen64plus-CountPerOp" => c"0".as_ptr(),
        b"mupen64plus-MultiSampling" => {
            if is_android {
                c"0".as_ptr()
            } else {
                std::ptr::null()
            }
        }
        b"mupen64plus-FXAA" => {
            if is_android {
                c"0".as_ptr()
            } else {
                std::ptr::null()
            }
        }
        b"mupen64plus-HybridFilter" => {
            if is_android {
                c"False".as_ptr()
            } else {
                std::ptr::null()
            }
        }
        b"mupen64plus-BilinearMode" => c"standard".as_ptr(),
        // PS1 (PCSX ReARMed) & SNES (Snes9x)
        b"pcsx_rearmed_drc" => c"enabled".as_ptr(),
        b"pcsx_rearmed_async_cd" => c"enabled".as_ptr(),
        b"pcsx_rearmed_neon_interlace_enable" => c"enabled".as_ptr(),
        b"pcsx_rearmed_neon_enhancement_enable" => {
            if get_core_resolution("pcsx_rearmed", 1) >= 2 {
                c"enabled".as_ptr()
            } else {
                c"disabled".as_ptr()
            }
        }
        b"snes9x_blargg" => {
            if is_android {
                c"disabled".as_ptr()
            } else {
                std::ptr::null()
            }
        }
        // PS2 (PCSX2 / LRPS2 & Play!)
        b"pcsx2_upscale_multiplier" => match get_core_resolution("pcsx2", default_3d_scale) {
            1 => c"1".as_ptr(),
            3 => c"3".as_ptr(),
            _ => c"2".as_ptr(),
        },
        b"play_res_multi" | b"play_res_factor" => {
            match get_core_resolution("play", default_3d_scale) {
                1 => c"1x".as_ptr(),
                3 => c"4x".as_ptr(),
                _ => c"2x".as_ptr(),
            }
        }
        // Nintendo 3DS (Citra) — exact keys verified against libcitra_libretro_android.so
        b"citra_resolution_factor" => match get_core_resolution("citra", default_3d_scale) {
            1 => c"1x (Native)".as_ptr(),
            2 => c"2x".as_ptr(),
            3 => c"3x".as_ptr(),
            _ => c"4x".as_ptr(),
        },
        b"citra_is_new_3ds" => c"enabled".as_ptr(),
        b"citra_use_cpu_jit" => c"enabled".as_ptr(),
        b"citra_use_hw_renderer" => c"enabled".as_ptr(),
        b"citra_use_hw_shaders" | b"citra_use_hw_shader" => c"enabled".as_ptr(),
        b"citra_use_shader_jit" => c"enabled".as_ptr(),
        // Adreno/Mali GLES glProgramBinary cache in older citra_libretro can produce
        // blank white/black screens; disable disk binary cache on Android.
        b"citra_use_hw_shader_cache" | b"citra_use_disk_shader_cache" => {
            if is_android {
                c"disabled".as_ptr()
            } else {
                c"enabled".as_ptr()
            }
        }
        b"citra_use_async_shader_compilation" => c"enabled".as_ptr(),
        b"citra_use_async_presentation" => c"enabled".as_ptr(),
        b"citra_use_acc_mul" | b"citra_shaders_accurate_mul" => c"enabled".as_ptr(),
        b"citra_use_acc_geo_shaders" => c"disabled".as_ptr(),
        b"citra_touch_touchscreen" => c"enabled".as_ptr(),
        b"citra_mouse_touchscreen" => {
            if is_android {
                c"disabled".as_ptr()
            } else {
                c"enabled".as_ptr()
            }
        }
        b"citra_render_touchscreen" => c"disabled".as_ptr(),
        b"citra_texture_sampling" => c"GameControlled".as_ptr(),
        b"citra_render_3d" => c"off".as_ptr(),
        b"citra_factor_3d" => c"0".as_ptr(),
        b"citra_filter_mode" => c"enabled".as_ptr(),
        b"citra_texture_filter" => c"none".as_ptr(),
        b"citra_custom_textures" => c"disabled".as_ptr(),
        b"citra_use_vsync_new" => c"disabled".as_ptr(),
        b"citra_audio_stretching" => c"enabled".as_ptr(),
        b"citra_layout_option" => c"Default Top-Bottom Screen".as_ptr(),
        b"citra_swap_screen" => c"Top".as_ptr(),
        // GameCube / Wii (Dolphin)
        b"dolphin_efb_scale" => match get_core_resolution("dolphin", default_3d_scale) {
            1 => c"x1 (640 x 528)".as_ptr(),
            2 => c"x2 (1280 x 1056)".as_ptr(),
            3 => c"x3 (1920 x 1584)".as_ptr(),
            _ => c"x4 (2560 x 2112)".as_ptr(),
        },
        b"dolphin_anisotropy" => {
            if get_core_resolution("dolphin", default_3d_scale) >= 2 {
                c"4x".as_ptr()
            } else {
                c"1x".as_ptr()
            }
        }
        b"dolphin_shader_compilation_mode" => {
            if is_android {
                c"a-sync Skip Rendering".as_ptr()
            } else {
                c"a-sync UberShaders".as_ptr()
            }
        }
        b"dolphin_wait_for_shaders" => c"disabled".as_ptr(),
        b"dolphin_efb_to_texture" => c"enabled".as_ptr(),
        b"dolphin_CPUThread" => c"enabled".as_ptr(),
        // Dreamcast (Flycast / Reicast)
        b"reicast_internal_resolution" | b"flycast_internal_resolution" => {
            match get_core_resolution("flycast", default_3d_scale) {
                1 => c"640x480".as_ptr(),
                3 => c"1920x1440".as_ptr(),
                _ => c"1280x960".as_ptr(),
            }
        }
        b"reicast_threaded_rendering" | b"flycast_threaded_rendering" => c"enabled".as_ptr(),
        b"reicast_alpha_sorting" | b"flycast_alpha_sorting" => c"per-triangle (normal)".as_ptr(),
        b"reicast_mipmapping" | b"flycast_mipmapping" => {
            if is_android {
                c"disabled".as_ptr()
            } else {
                std::ptr::null()
            }
        }
        // Nintendo DS (melonDS)
        b"melonds_threaded_renderer" => c"enabled".as_ptr(),
        b"melonds_jit_enable" => c"enabled".as_ptr(),
        b"melonds_opengl_renderer" => {
            if is_android {
                c"disabled".as_ptr()
            } else {
                std::ptr::null()
            }
        }
        b"melonds_opengl_resolution" => c"3x native (768x576)".as_ptr(),
        b"melonds_screen_layout" => c"Top/Bottom".as_ptr(),
        b"melonds_screen_gap" => c"0".as_ptr(),
        b"melonds_touch_mode" => c"Touch".as_ptr(),
        b"melonds_mic_input" => c"Blow Noise".as_ptr(),
        b"cemu_gpu_api" | b"vita3k_backend_renderer" | b"rpcs3_renderer" => c"OpenGL".as_ptr(),
        b"cemu_next_screen_layout_button" => c"Select + R3".as_ptr(),
        b"melonds_boot_directly" => c"enabled".as_ptr(),
        b"melonds_console_mode" => c"DS".as_ptr(),
        b"ue_switch_docked_mode" => {
            if ctx.switch_docked {
                c"docked".as_ptr()
            } else {
                c"handheld".as_ptr()
            }
        }
        b"ue_switch_controller_profile" => match ctx.switch_controller_profile {
            0 => c"handheld".as_ptr(),
            1 => c"pro".as_ptr(),
            2 => c"dual_joycon".as_ptr(),
            3 => c"joycon_right".as_ptr(),
            4 => c"joycon_left".as_ptr(),
            _ => c"pro".as_ptr(),
        },
        _ => std::ptr::null(),
    }
}
