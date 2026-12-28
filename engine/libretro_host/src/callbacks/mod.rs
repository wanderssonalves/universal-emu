//! Callbacks C-ABI do libretro encapsulados com segurança de memória.

pub mod core_defaults;
pub mod core_options;
pub mod env_cb;
pub mod input_cb;
pub mod video_audio_cb;

#[cfg(test)]
mod tests;

use std::cell::RefCell;
use std::collections::HashMap;
use std::ffi::{c_char, c_uint, CStr, CString};
use std::sync::atomic::{AtomicBool, AtomicU16, AtomicU64, Ordering};
use std::sync::{Arc, RwLock};

use crate::audio::AudioRing;
use crate::ffi_types::*;
use crate::hw_render::GlOffscreen;
use crate::video::{FrameBuffer, PixelFormat};

pub use core_defaults::{
    default_3d_resolution_scale, get_core_resolution, hw_accel_n64_psp, set_core_resolution,
    set_hw_accel_n64_psp,
};
pub use core_options::{
    get_core_options, get_core_options_json, sanitize_core_id, set_core_option, CoreOptionEntry,
};
pub use env_cb::environment_callback;
pub use input_cb::{
    clear_all_rumble, clear_pointer, input_poll_callback, input_state_callback, poll_rumble,
    rumble_set_state, set_pointer,
};
pub use video_audio_cb::{
    audio_sample_batch_callback, audio_sample_callback, video_refresh_callback,
};

pub(super) static VARS_DIRTY_GLOBAL: AtomicBool = AtomicBool::new(false);
static SKIP_NEXT_VIDEO_READBACK: AtomicBool = AtomicBool::new(false);

// QA owns a single core per process. Some cores use audio/input threads
// without the emulation thread's ACTIVE_CTX.
pub(super) static PROBE_PAD: AtomicU16 = AtomicU16::new(0);
pub(super) static PROBE_RATE: AtomicU64 = AtomicU64::new(0);

pub fn set_skip_next_video_readback(skip: bool) {
    SKIP_NEXT_VIDEO_READBACK.store(skip, Ordering::Relaxed);
}

pub fn take_skip_video_readback() -> bool {
    SKIP_NEXT_VIDEO_READBACK.swap(false, Ordering::Relaxed)
}

fn ensure_shader_cache_dirs(system_dir: &CStr, save_dir: &CStr) {
    if let Ok(sys) = system_dir.to_str() {
        let sys_path = std::path::Path::new(sys);
        let _ = std::fs::create_dir_all(
            sys_path
                .join("dolphin-emu")
                .join("User")
                .join("Cache")
                .join("Shaders"),
        );
        let _ = std::fs::create_dir_all(
            sys_path
                .join("PPSSPP")
                .join("PSP")
                .join("SYSTEM")
                .join("CACHE"),
        );
        let _ = std::fs::create_dir_all(sys_path.join("dc").join("data"));
        let _ = std::fs::create_dir_all(sys_path.join("Citra").join("shaders"));
        let _ = std::fs::create_dir_all(sys_path.join("Citra").join("cache").join("shaders"));
        let _ = std::fs::create_dir_all(sys_path.join("Citra").join("sysdata"));
    }
    if let Ok(sav) = save_dir.to_str() {
        let sav_path = std::path::Path::new(sav);
        let _ = std::fs::create_dir_all(sav_path.join("Citra").join("shaders"));
        let _ = std::fs::create_dir_all(sav_path.join("Citra").join("cache").join("shaders"));
        let _ = std::fs::create_dir_all(sav_path.join("Citra").join("sysdata"));
        let _ = std::fs::create_dir_all(sav_path.join("Mupen64plus").join("cache"));
    }
}

/// Estado da thread de emulação acessível pelos callbacks C do libretro.
pub struct CallbackContext {
    pub pixel_format: PixelFormat,
    pub system_dir: CString,
    pub ps2_bios: Option<CString>,
    pub save_dir: CString,
    pub framebuffer: Arc<RwLock<FrameBuffer>>,
    pub audio: AudioRing,
    pub av_info: retro_system_av_info,
    /// Bitmask de entrada por porta (até 4 jogadores).
    pub input_bitmasks: [u16; 4],
    /// Eixos analógicos por porta: `[lx, ly, rx, ry]` em `-32767..=32767`.
    pub analog_axes: [[i16; 4]; 4],
    /// Interface opcional de troca de disco registrada pelo core.
    pub disk_control: Option<retro_disk_control_interface>,
    /// Contexto OpenGL offscreen + callbacks HW Render (para cores 3D).
    pub hw_render: Option<retro_hw_render_callback>,
    pub gl_ctx: Option<GlOffscreen>,
    /// Mapa de memória registrado pelo core para RetroAchievements.
    pub memory_map: Vec<retro_memory_descriptor>,
    /// Modo Switch (true = Docked, false = Handheld) e perfil de controle (0..=4).
    pub switch_docked: bool,
    pub switch_controller_profile: u32,
    pub vars_dirty: bool,
    /// Frames restantes de simulação de Shake (acelerômetro/giroscópio) e Toque (pointer).
    pub shake_frames_remaining: u32,
    pub touch_frames_remaining: u32,
    pub touch_x: i16,
    pub touch_y: i16,
    /// Identificador do core ativo para persistência de opções dinâmicas.
    pub core_id: String,
    /// Cache de `CString` na thread do core para ponteiros estáveis em `GET_VARIABLE`.
    pub var_value_cache: HashMap<String, CString>,
}

thread_local! {
    pub(super) static ACTIVE_CTX: RefCell<Option<CallbackContext>> = const { RefCell::new(None) };
}

pub fn install_context(ctx: CallbackContext) {
    clear_pointer();
    set_skip_next_video_readback(false);
    ensure_shader_cache_dirs(&ctx.system_dir, &ctx.save_dir);
    core_options::init_core_options_session(&ctx.core_id, &ctx.system_dir);
    ACTIVE_CTX.with(|cell| {
        *cell.borrow_mut() = Some(ctx);
    });
}

pub fn clear_context() {
    clear_pointer();
    set_skip_next_video_readback(false);
    core_options::clear_core_options_session();
    ACTIVE_CTX.with(|cell| {
        *cell.borrow_mut() = None;
    });
}

pub fn update_input_bitmask(port: usize, bitmask: u16) {
    if port == 0 && crate::PROBE.get().is_some() {
        PROBE_PAD.store(bitmask, Ordering::Relaxed);
    }
    if port < 4 {
        ACTIVE_CTX.with(|cell| {
            if let Some(ctx) = cell.borrow_mut().as_mut() {
                ctx.input_bitmasks[port] = bitmask;
            }
        });
    }
}

pub fn update_analog_axes(port: usize, lx: f32, ly: f32, rx: f32, ry: f32) {
    if port < 4 {
        let to_i16 = |v: f32| {
            if v.is_nan() {
                0
            } else {
                (v.clamp(-1.0, 1.0) * 32767.0).round() as i16
            }
        };
        ACTIVE_CTX.with(|cell| {
            if let Some(ctx) = cell.borrow_mut().as_mut() {
                ctx.analog_axes[port] = [to_i16(lx), to_i16(ly), to_i16(rx), to_i16(ry)];
            }
        });
    }
}

pub fn get_memory_map_descriptors() -> Vec<retro_memory_descriptor> {
    ACTIVE_CTX.with(|cell| {
        cell.borrow()
            .as_ref()
            .map(|c| c.memory_map.clone())
            .unwrap_or_default()
    })
}

pub fn set_system_av_info(av_info: retro_system_av_info) {
    if crate::PROBE.get().is_some() {
        PROBE_RATE.store(av_info.timing.sample_rate.to_bits(), Ordering::Relaxed);
    }
    ACTIVE_CTX.with(|cell| {
        if let Some(ctx) = cell.borrow_mut().as_mut() {
            ctx.av_info = av_info;
            ctx.audio.set_input_sample_rate(av_info.timing.sample_rate);
        }
    });
}

pub fn set_audio_volume(volume: f32) {
    ACTIVE_CTX.with(|cell| {
        if let Some(ctx) = cell.borrow_mut().as_mut() {
            ctx.audio.set_volume(volume);
        }
    });
}

pub fn set_switch_mode(docked: bool, controller_profile: u32) {
    ACTIVE_CTX.with(|cell| {
        if let Some(ctx) = cell.borrow_mut().as_mut() {
            ctx.switch_docked = docked;
            ctx.switch_controller_profile = controller_profile.min(4);
            ctx.vars_dirty = true;
        }
    });
}

pub fn trigger_shake_or_touch(shake: bool, touch: bool) {
    ACTIVE_CTX.with(|cell| {
        if let Some(ctx) = cell.borrow_mut().as_mut() {
            if shake {
                ctx.shake_frames_remaining = 24; // ~400ms de agitação a 60 FPS
            }
            if touch {
                ctx.touch_frames_remaining = 12; // ~200ms de toque central
                ctx.touch_x = 0;
                ctx.touch_y = 0;
            }
        }
    });
}

pub fn tick_motion_and_touch() {
    ACTIVE_CTX.with(|cell| {
        if let Some(ctx) = cell.borrow_mut().as_mut() {
            if ctx.shake_frames_remaining > 0 {
                ctx.shake_frames_remaining -= 1;
            }
            if ctx.touch_frames_remaining > 0 {
                ctx.touch_frames_remaining -= 1;
            }
        }
    });
}

/// Executa a sequência padrão libretro de troca de disco (ejetar -> selecionar índice -> fechar).
pub fn swap_disc(index: u32) -> bool {
    let iface = ACTIVE_CTX.with(|cell| cell.borrow().as_ref().and_then(|c| c.disk_control));
    let Some(dc) = iface else {
        log::warn!("[libretro_host] Core não registrou interface de troca de disco");
        return false;
    };

    unsafe {
        if let Some(get_num) = dc.get_num_images {
            let num = get_num();
            if index >= num {
                log::warn!(
                    "[libretro_host] Índice de disco inválido: {} (total: {})",
                    index,
                    num
                );
                return false;
            }
        }

        if let Some(set_eject) = dc.set_eject_state {
            if !set_eject(true) {
                log::warn!("[libretro_host] Falha ao ejetar disco atual");
                return false;
            }
        }

        let swapped = if let Some(set_idx) = dc.set_image_index {
            set_idx(index as c_uint)
        } else {
            false
        };

        if let Some(set_eject) = dc.set_eject_state {
            let _ = set_eject(false);
        }

        swapped
    }
}

pub fn current_fps() -> f64 {
    ACTIVE_CTX.with(|cell| {
        cell.borrow()
            .as_ref()
            .map(|c| c.av_info.timing.fps)
            .filter(|&fps| fps > 1.0)
            .unwrap_or(60.0)
    })
}

/// Retorna o ID do framebuffer OpenGL atual para cores com HW render.
///
/// # Safety
/// Deve ser chamado apenas pela thread do core libretro com contexto ativo.
pub unsafe extern "C" fn hw_get_current_framebuffer() -> usize {
    ACTIVE_CTX.with(|cell| {
        cell.borrow()
            .as_ref()
            .and_then(|c| c.gl_ctx.as_ref())
            .map(|gl| gl.fbo as usize)
            .unwrap_or(0)
    })
}

pub fn notify_hw_context_reset() -> Result<(), String> {
    let reset_fn = ACTIVE_CTX.with(|cell| {
        let mut borrow = cell.borrow_mut();
        let Some(ctx) = borrow.as_mut() else {
            return Err("Contexto interno de callbacks ausente durante context_reset.".to_string());
        };
        if let Some(gl) = ctx.gl_ctx.as_mut() {
            let g = ctx.av_info.geometry;
            let w = g.max_width.max(g.base_width).max(640);
            let h = g.max_height.max(g.base_height).max(480);
            if !gl.ensure_size(w, h) {
                return Err(format!(
                    "Falha ao alocar FBO OpenGL/EGL offscreen ({w}x{h}). Verifique suporte a OpenGL ES 3.0/EGL do dispositivo."
                ));
            }
        }
        Ok(ctx.hw_render.and_then(|hw| hw.context_reset))
    })?;
    if let Some(f) = reset_fn {
        unsafe { f() };
    }
    Ok(())
}

pub fn notify_hw_context_destroy() {
    let destroy_fn = ACTIVE_CTX.with(|cell| {
        cell.borrow()
            .as_ref()
            .and_then(|c| c.hw_render)
            .and_then(|hw| hw.context_destroy)
    });
    if let Some(f) = destroy_fn {
        unsafe { f() };
    }
}

/// Callback de log libretro.
///
/// # Safety
/// `fmt` deve ser nulo ou apontar para uma string C terminada em NUL válida.
pub unsafe extern "C" fn log_callback(level: c_uint, fmt: *const c_char) {
    if fmt.is_null() {
        return;
    }
    if let Ok(msg) = CStr::from_ptr(fmt).to_str() {
        match level {
            RETRO_LOG_DEBUG => log::debug!("[core] {}", msg.trim_end()),
            RETRO_LOG_INFO => log::info!("[core] {}", msg.trim_end()),
            RETRO_LOG_WARN => log::warn!("[core] {}", msg.trim_end()),
            _ => log::error!("[core] {}", msg.trim_end()),
        }
    }
}
