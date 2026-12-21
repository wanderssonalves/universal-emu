//! Callbacks C-ABI do libretro encapsulados com segurança de memória.

use std::cell::RefCell;
use std::collections::HashMap;
use std::ffi::{c_char, c_uint, c_void, CStr, CString};
use std::sync::atomic::{AtomicBool, AtomicU16, AtomicU64, Ordering};
use std::sync::{Arc, OnceLock, RwLock};

static HW_ACCEL_N64_PSP: AtomicBool = AtomicBool::new(false);
static VARS_DIRTY_GLOBAL: AtomicBool = AtomicBool::new(false);
static CORE_RESOLUTIONS: OnceLock<RwLock<HashMap<String, u32>>> = OnceLock::new();

pub fn set_hw_accel_n64_psp(enabled: bool) {
    HW_ACCEL_N64_PSP.store(enabled, Ordering::SeqCst);
}

pub fn hw_accel_n64_psp() -> bool {
    HW_ACCEL_N64_PSP.load(Ordering::SeqCst)
}

fn normalize_resolution_core_key(core_id: &str) -> String {
    let trimmed = core_id.trim().to_ascii_lowercase();
    let stripped = trimmed.strip_suffix("_libretro").unwrap_or(&trimmed);
    match stripped {
        "dolphin" | "gc" | "gamecube" | "wii" => "dolphin".to_string(),
        "ppsspp" | "psp" => "ppsspp".to_string(),
        "citra" | "3ds" | "n3ds" => "citra".to_string(),
        "flycast" | "reicast" | "dreamcast" | "dc" => "flycast".to_string(),
        "mupen64plus_next" | "mupen64plus-next" | "mupen64plus" | "n64" => {
            "mupen64plus".to_string()
        }
        other => other.to_string(),
    }
}

pub fn set_core_resolution(core_id: &str, scale: u32) {
    let key = normalize_resolution_core_key(core_id);
    let clamped = scale.clamp(1, 3);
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
        .clamp(1, 3)
}

fn ensure_shader_cache_dirs(system_dir: &CStr, save_dir: &CStr) {
    if let Ok(sys) = system_dir.to_str() {
        let sys_path = std::path::Path::new(sys);
        let _ = std::fs::create_dir_all(sys_path.join("dolphin-emu").join("User").join("Cache").join("Shaders"));
        let _ = std::fs::create_dir_all(sys_path.join("PPSSPP").join("PSP").join("SYSTEM").join("CACHE"));
        let _ = std::fs::create_dir_all(sys_path.join("dc").join("data"));
    }
    if let Ok(sav) = save_dir.to_str() {
        let sav_path = std::path::Path::new(sav);
        let _ = std::fs::create_dir_all(sav_path.join("Citra").join("shaders"));
        let _ = std::fs::create_dir_all(sav_path.join("Mupen64plus").join("cache"));
    }
}

use crate::audio::AudioRing;
use crate::ffi_types::*;
use crate::hw_render::{get_proc_address, GlOffscreen};
use crate::video::{convert_to_rgba8888, FrameBuffer, PixelFormat};

const RETRO_HW_CONTEXT_OPENGLES_VERSION: c_uint = 5;

const fn preferred_hw_render_context() -> c_uint {
    #[cfg(target_os = "android")]
    {
        RETRO_HW_CONTEXT_OPENGLES3
    }
    #[cfg(target_os = "windows")]
    {
        RETRO_HW_CONTEXT_OPENGL_CORE
    }
    #[cfg(not(any(target_os = "android", target_os = "windows")))]
    {
        RETRO_HW_CONTEXT_OPENGL
    }
}

/// Valida o tipo/versão do contexto HW Render solicitado pelo core e retorna o perfil
/// `(major, minor)` a repassar para `GlOffscreen::new` (ou `None` se o pedido for inválido).
fn resolve_hw_render_profile(hw: &retro_hw_render_callback) -> Option<Option<(u32, u32)>> {
    match hw.context_type {
        RETRO_HW_CONTEXT_OPENGL => {
            #[cfg(target_os = "android")]
            {
                None
            }
            #[cfg(not(target_os = "android"))]
            {
                Some(None)
            }
        }
        RETRO_HW_CONTEXT_OPENGL_CORE => {
            #[cfg(target_os = "android")]
            {
                None
            }
            #[cfg(not(target_os = "android"))]
            {
                Some((hw.version_major > 0).then_some((hw.version_major, hw.version_minor)))
            }
        }
        RETRO_HW_CONTEXT_OPENGLES2 => {
            #[cfg(target_os = "android")]
            {
                Some(Some((2, 0)))
            }
            #[cfg(not(target_os = "android"))]
            {
                Some(None)
            }
        }
        RETRO_HW_CONTEXT_OPENGLES3 => {
            #[cfg(target_os = "android")]
            {
                Some(Some((3, 0)))
            }
            #[cfg(not(target_os = "android"))]
            {
                Some(None)
            }
        }
        RETRO_HW_CONTEXT_OPENGLES_VERSION => {
            let valid = (hw.version_major == 2 && hw.version_minor == 0)
                || (hw.version_major == 3 && hw.version_minor <= 2);
            if !valid {
                return None;
            }
            #[cfg(target_os = "android")]
            {
                Some(Some((hw.version_major, hw.version_minor)))
            }
            #[cfg(not(target_os = "android"))]
            {
                Some(None)
            }
        }
        _ => None,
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
}

thread_local! {
    static ACTIVE_CTX: RefCell<Option<CallbackContext>> = const { RefCell::new(None) };
}

pub fn install_context(ctx: CallbackContext) {
    ensure_shader_cache_dirs(&ctx.system_dir, &ctx.save_dir);
    ACTIVE_CTX.with(|cell| {
        *cell.borrow_mut() = Some(ctx);
    });
}

pub fn clear_context() {
    ACTIVE_CTX.with(|cell| {
        *cell.borrow_mut() = None;
    });
}

// QA owns a single core per process. Some cores use audio/input threads
// without the emulation thread's ACTIVE_CTX.
static PROBE_PAD: AtomicU16 = AtomicU16::new(0);
static PROBE_RATE: AtomicU64 = AtomicU64::new(0);

// Intensidade de vibração (rumble) por porta (0..4) em atomics lock-free.
static RUMBLE_STRONG: [AtomicU16; 4] = [
    AtomicU16::new(0),
    AtomicU16::new(0),
    AtomicU16::new(0),
    AtomicU16::new(0),
];
static RUMBLE_WEAK: [AtomicU16; 4] = [
    AtomicU16::new(0),
    AtomicU16::new(0),
    AtomicU16::new(0),
    AtomicU16::new(0),
];

/// Retorna a intensidade atual `(strong, weak)` de vibração da porta (`0..4`).
pub fn poll_rumble(port: usize) -> (u16, u16) {
    if port >= 4 {
        return (0, 0);
    }
    (
        RUMBLE_STRONG[port].load(Ordering::Relaxed),
        RUMBLE_WEAK[port].load(Ordering::Relaxed),
    )
}

/// Zera a intensidade de vibração (strong e weak) em todas as 4 portas.
pub fn clear_all_rumble() {
    for port in 0..4 {
        RUMBLE_STRONG[port].store(0, Ordering::Relaxed);
        RUMBLE_WEAK[port].store(0, Ordering::Relaxed);
    }
}

/// Callback libretro de controle de vibração (`retro_set_rumble_state_t`).
///
/// # Safety
/// Chamado pelo core libretro para ajustar os motores strong/weak da porta informada.
pub unsafe extern "C" fn rumble_set_state(
    port: c_uint,
    effect: c_uint,
    strength: u16,
) -> bool {
    if port >= 4 {
        return false;
    }
    match effect {
        RETRO_RUMBLE_STRONG => {
            RUMBLE_STRONG[port as usize].store(strength, Ordering::Relaxed);
            true
        }
        RETRO_RUMBLE_WEAK => {
            RUMBLE_WEAK[port as usize].store(strength, Ordering::Relaxed);
            true
        }
        _ => false,
    }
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

#[repr(C)]
struct RetroSensorInterface {
    set_sensor_state: unsafe extern "C" fn(c_uint, c_uint, c_uint) -> bool,
    get_sensor_input: unsafe extern "C" fn(c_uint, c_uint) -> f32,
}

unsafe extern "C" fn sensor_set_state(_port: c_uint, _action: c_uint, _rate: c_uint) -> bool {
    true
}

unsafe extern "C" fn sensor_get_input(port: c_uint, id: c_uint) -> f32 {
    if port != 0 {
        return 0.0;
    }
    ACTIVE_CTX.with(|cell| {
        let borrow = cell.borrow();
        let Some(ctx) = borrow.as_ref() else {
            return 0.0;
        };
        let rem = ctx.shake_frames_remaining;
        if rem == 0 {
            // Gravidade padrão em repouso (eixo Y = -1.0 G)
            return if id == 1 { -1.0 } else { 0.0 };
        }
        let phase = (rem as f32) * 1.1;
        let wave = phase.sin();
        match id {
            0 /* ACCEL_X */ => wave * 3.5,
            1 /* ACCEL_Y */ => -1.0 + wave.cos() * 2.5,
            2 /* ACCEL_Z */ => wave * 2.0,
            3 /* GYRO_X */ => wave * 8.0,
            4 /* GYRO_Y */ => wave.cos() * 6.0,
            5 /* GYRO_Z */ => wave * 4.0,
            _ => 0.0,
        }
    })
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

pub fn notify_hw_context_reset() -> bool {
    let reset_fn = ACTIVE_CTX.with(|cell| {
        let mut borrow = cell.borrow_mut();
        let ctx = borrow.as_mut()?;
        if let Some(gl) = ctx.gl_ctx.as_mut() {
            let g = ctx.av_info.geometry;
            if !gl.ensure_size(g.max_width.max(g.base_width).max(640),
                               g.max_height.max(g.base_height).max(480)) {
                return None;
            }
        }
        Some(ctx.hw_render.and_then(|hw| hw.context_reset))
    });
    let Some(reset_fn) = reset_fn else { return false };
    if let Some(f) = reset_fn {
        unsafe { f() };
    }
    true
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

/// Callback de ambiente libretro (`RETRO_ENVIRONMENT_*`).
///
/// # Safety
/// `data` deve obedecer ao contrato de ponteiro/tipo definido pela especificação libretro para `cmd`.
pub unsafe extern "C" fn environment_callback(cmd: c_uint, data: *mut c_void) -> bool {
    ACTIVE_CTX.with(|cell| {
        let mut borrow = cell.borrow_mut();
        let Some(ctx) = borrow.as_mut() else {
            return false;
        };

        match cmd {
            RETRO_ENVIRONMENT_GET_CAN_DUPE => {
                if data.is_null() {
                    return false;
                }
                *(data as *mut bool) = true;
                true
            }
            RETRO_ENVIRONMENT_SET_PIXEL_FORMAT => {
                if data.is_null() {
                    return false;
                }
                let fmt = *(data as *const c_uint);
                if let Some(pf) = PixelFormat::from_retro(fmt) {
                    ctx.pixel_format = pf;
                    true
                } else {
                    false
                }
            }
            RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY => {
                if data.is_null() {
                    return false;
                }
                *(data as *mut *const c_char) = ctx.system_dir.as_ptr();
                true
            }
            RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY => {
                if data.is_null() {
                    return false;
                }
                *(data as *mut *const c_char) = ctx.save_dir.as_ptr();
                true
            }
            RETRO_ENVIRONMENT_GET_LOG_INTERFACE => {
                if data.is_null() {
                    return false;
                }
                (*(data as *mut retro_log_callback)).log = log_callback;
                true
            }
            RETRO_ENVIRONMENT_SET_INPUT_DESCRIPTORS
            | RETRO_ENVIRONMENT_SET_CONTROLLER_INFO
            | RETRO_ENVIRONMENT_SET_ROTATION
            | RETRO_ENVIRONMENT_SET_PERFORMANCE_LEVEL
            | RETRO_ENVIRONMENT_SET_VARIABLES
            | RETRO_ENVIRONMENT_SET_SUPPORT_NO_GAME
            | RETRO_ENVIRONMENT_SET_SERIALIZATION_QUIRKS
            | 65587 /* RETRO_ENVIRONMENT_GET_INPUT_BITMASKS */ => true,
            RETRO_ENVIRONMENT_SET_MEMORY_MAPS => {
                if !data.is_null() {
                    let mmap = &*(data as *const retro_memory_map);
                    if !mmap.descriptors.is_null() && mmap.num_descriptors > 0 {
                        let slice = std::slice::from_raw_parts(
                            mmap.descriptors,
                            mmap.num_descriptors as usize,
                        );
                        ctx.memory_map = slice.to_vec();
                    }
                }
                true
            }
            RETRO_ENVIRONMENT_GET_VARIABLE => {
                let Some(var) = (data as *mut retro_variable).as_mut() else {
                    return true;
                };
                var.value = if var.key.is_null() {
                    std::ptr::null()
                } else {
                    match CStr::from_ptr(var.key).to_bytes() {
                        b"pcsx2_bios" => ctx.ps2_bios.as_ref().map_or(std::ptr::null(), |name| name.as_ptr()),
                        b"ppsspp_backend" => c"opengl".as_ptr(),
                        b"ppsspp_software_rendering" => {
                            if hw_accel_n64_psp() { c"disabled".as_ptr() } else { c"enabled".as_ptr() }
                        }
                        b"ppsspp_internal_resolution" => match get_core_resolution("ppsspp", 3) {
                            1 => c"480x272".as_ptr(),
                            2 => c"960x544".as_ptr(),
                            _ => c"1440x816".as_ptr(),
                        },
                        b"ppsspp_lazy_texture_caching" => c"enabled".as_ptr(),
                        b"ppsspp_gpu_hardware_transform" => c"enabled".as_ptr(),
                        b"mupen64plus-rdp-plugin" => {
                            if hw_accel_n64_psp() { c"gliden64".as_ptr() } else { c"angrylion".as_ptr() }
                        }
                        b"mupen64plus-43screensize" => match get_core_resolution("mupen64plus", 2) {
                            1 => c"640x480".as_ptr(),
                            3 => c"1920x1440".as_ptr(),
                            _ => c"1280x960".as_ptr(),
                        },
                        b"mupen64plus-169screensize" => match get_core_resolution("mupen64plus", 2) {
                            1 => c"640x360".as_ptr(),
                            3 => c"1920x1080".as_ptr(),
                            _ => c"1280x720".as_ptr(),
                        },
                        b"mupen64plus-EnableShadersStorage" => c"True".as_ptr(),
                        b"mupen64plus-ThreadedRenderer" => c"True".as_ptr(),
                        b"pcsx_rearmed_neon_enhancement_enable" => c"enabled".as_ptr(),
                        b"pcsx2_upscale_multiplier" => c"2".as_ptr(),
                        b"citra_resolution_factor" => match get_core_resolution("citra", 3) {
                            1 => c"1x (Native)".as_ptr(),
                            2 => c"2x (800x480)".as_ptr(),
                            _ => c"3x (1200x720)".as_ptr(),
                        },
                        b"citra_use_shader_jit" => c"enabled".as_ptr(),
                        b"citra_use_hw_shader" => c"enabled".as_ptr(),
                        b"citra_use_acc_geo_shaders" => c"enabled".as_ptr(),
                        b"dolphin_efb_scale" => match get_core_resolution("dolphin", 2) {
                            1 => c"x1 (640 x 528)".as_ptr(),
                            3 => c"x3 (1920 x 1584)".as_ptr(),
                            _ => c"x2 (1280 x 1056)".as_ptr(),
                        },
                        b"dolphin_shader_compilation_mode" => c"a-sync UberShaders".as_ptr(),
                        b"dolphin_wait_for_shaders" => c"disabled".as_ptr(),
                        b"reicast_internal_resolution" => match get_core_resolution("flycast", 2) {
                            1 => c"640x480".as_ptr(),
                            3 => c"1920x1440".as_ptr(),
                            _ => c"1280x960".as_ptr(),
                        },
                        b"reicast_threaded_rendering" => c"enabled".as_ptr(),
                        b"melonds_opengl_resolution" => c"3x native (768x576)".as_ptr(),
                        b"cemu_gpu_api" | b"vita3k_backend_renderer" | b"rpcs3_renderer" => c"OpenGL".as_ptr(),
                        b"cemu_next_screen_layout_button" => c"Select + R3".as_ptr(),
                        b"melonds_boot_directly" => c"enabled".as_ptr(),
                        b"melonds_console_mode" => c"DS".as_ptr(),
                        b"ue_switch_docked_mode" => {
                            if ctx.switch_docked { c"docked".as_ptr() } else { c"handheld".as_ptr() }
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
                };
                !var.value.is_null()
            }
            RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE => {
                if !data.is_null() {
                    let global_dirty = VARS_DIRTY_GLOBAL.swap(false, Ordering::SeqCst);
                    *(data as *mut bool) = ctx.vars_dirty || global_dirty;
                    ctx.vars_dirty = false;
                }
                true
            }
            RETRO_ENVIRONMENT_GET_RUMBLE_INTERFACE => {
                if data.is_null() {
                    return false;
                }
                (*(data as *mut retro_rumble_interface)).set_rumble_state = Some(rumble_set_state);
                true
            }
            RETRO_ENVIRONMENT_GET_SENSOR_INTERFACE | 25 => {
                if data.is_null() {
                    return false;
                }
                let iface = &mut *(data as *mut RetroSensorInterface);
                iface.set_sensor_state = sensor_set_state;
                iface.get_sensor_input = sensor_get_input;
                true
            }
            RETRO_ENVIRONMENT_GET_CORE_ASSETS_DIRECTORY | RETRO_ENVIRONMENT_GET_LIBRETRO_PATH => {
                if data.is_null() {
                    return false;
                }
                *(data as *mut *const c_char) = ctx.system_dir.as_ptr();
                true
            }
            RETRO_ENVIRONMENT_GET_LANGUAGE => {
                if !data.is_null() {
                    *(data as *mut c_uint) = 0; // English default
                }
                true
            }
            RETRO_ENVIRONMENT_GET_AUDIO_VIDEO_ENABLE | 47 => {
                if !data.is_null() {
                    *(data as *mut c_uint) = 3; // Video + Audio enabled
                }
                true
            }
            RETRO_ENVIRONMENT_GET_CORE_OPTIONS_VERSION => {
                if !data.is_null() {
                    *(data as *mut c_uint) = 0;
                }
                true
            }
            RETRO_ENVIRONMENT_GET_PREFERRED_HW_RENDER => {
                if data.is_null() {
                    return false;
                }
                *(data as *mut c_uint) = preferred_hw_render_context();
                true
            }
            RETRO_ENVIRONMENT_SET_HW_RENDER => {
                if data.is_null() {
                    return false;
                }
                let cb = &mut *(data as *mut retro_hw_render_callback);
                let Some(requested) = resolve_hw_render_profile(cb) else {
                    return false;
                };
                if ctx
                    .hw_render
                    .as_ref()
                    .is_some_and(|old| resolve_hw_render_profile(old) != Some(requested))
                {
                    return false;
                }
                if ctx.gl_ctx.is_none() {
                    let Some(gl) = GlOffscreen::new(640, 480, requested) else {
                        return false;
                    };
                    ctx.gl_ctx = Some(gl);
                }
                cb.get_current_framebuffer = Some(hw_get_current_framebuffer);
                cb.get_proc_address = Some(get_proc_address);
                ctx.hw_render = Some(*cb);
                true
            }
            RETRO_ENVIRONMENT_SET_DISK_CONTROL_INTERFACE => {
                if data.is_null() {
                    return false;
                }
                ctx.disk_control = Some(*(data as *const retro_disk_control_interface));
                true
            }
            RETRO_ENVIRONMENT_SET_GEOMETRY => {
                if data.is_null() {
                    return false;
                }
                let g = *(data as *const retro_game_geometry);
                if let Some(gl) = ctx.gl_ctx.as_mut() {
                    if !gl.ensure_size(g.base_width, g.base_height) {
                        return false;
                    }
                }
                ctx.av_info.geometry = g;
                true
            }
            RETRO_ENVIRONMENT_SET_SYSTEM_AV_INFO => {
                if data.is_null() {
                    return false;
                }
                let av = *(data as *const retro_system_av_info);
                if let Some(gl) = ctx.gl_ctx.as_mut() {
                    let g = av.geometry;
                    if !gl.ensure_size(g.max_width.max(g.base_width), g.max_height.max(g.base_height)) {
                        return false;
                    }
                }
                ctx.av_info = av;
                if crate::PROBE.get().is_some() {
                    PROBE_RATE.store(av.timing.sample_rate.to_bits(), Ordering::Relaxed);
                }
                ctx.audio.set_input_sample_rate(av.timing.sample_rate);
                true
            }
            _ => false,
        }
    })
}

/// Callback de atualização de vídeo libretro.
///
/// # Safety
/// Quando `data` não for nulo nem `RETRO_HW_FRAME_BUFFER_VALID`, deve apontar para ao menos
/// `pitch * height` bytes legíveis no formato de pixel negociado com o core.
pub unsafe extern "C" fn video_refresh_callback(
    data: *const c_void,
    width: c_uint,
    height: c_uint,
    pitch: usize,
) {
    // Frame dupe: reutilizar último framebuffer válido.
    if data.is_null() || width == 0 || height == 0 {
        return;
    }

    // HW Render (OpenGL FBO): lê os pixels renderizados na GPU direto para RGBA8888.
    if data == RETRO_HW_FRAME_BUFFER_VALID {
        ACTIVE_CTX.with(|cell| {
            let mut borrow = cell.borrow_mut();
            let Some(ctx) = borrow.as_mut() else {
                return;
            };
            let flip_y = ctx
                .hw_render
                .map(|hw| hw.bottom_left_origin)
                .unwrap_or(true);
            if let Some(ref mut gl) = ctx.gl_ctx {
                // Realocar aqui descarta a imagem já desenhada. Prepare o próximo quadro.
                if !gl.fits(width, height) {
                    gl.ensure_size(width, height);
                    return;
                }
                if let Ok(mut fb) = ctx.framebuffer.write() {
                    fb.width = width;
                    fb.height = height;
                    fb.frame_id = fb.frame_id.wrapping_add(1);
                    gl.read_rgba(width, height, flip_y, &mut fb.pixels_rgba);
                    if let Some(probe) = crate::PROBE.get() {
                        let t = &ctx.av_info.timing;
                        probe.video(&fb, t.fps, t.sample_rate);
                    }
                };
            }
        });
        return;
    }

    if pitch == 0 {
        return;
    }

    ACTIVE_CTX.with(|cell| {
        let borrow = cell.borrow();
        let Some(ctx) = borrow.as_ref() else {
            return;
        };

        let total_bytes = pitch.saturating_mul(height as usize);
        let src = std::slice::from_raw_parts(data as *const u8, total_bytes);

        if let Ok(mut fb) = ctx.framebuffer.write() {
            fb.width = width;
            fb.height = height;
            fb.frame_id = fb.frame_id.wrapping_add(1);
            convert_to_rgba8888(
                src,
                width as usize,
                height as usize,
                pitch,
                ctx.pixel_format,
                &mut fb.pixels_rgba,
            );
            if let Some(probe) = crate::PROBE.get() {
                let t = &ctx.av_info.timing;
                probe.video(&fb, t.fps, t.sample_rate);
            }
        };
    });
}

/// Callback de amostra de áudio estéreo libretro.
///
/// # Safety
/// Deve ser chamado apenas na thread de execução do core libretro.
pub unsafe extern "C" fn audio_sample_callback(left: i16, right: i16) {
    if let Some(probe) = crate::PROBE.get() {
        probe.pcm(&[left, right], f64::from_bits(PROBE_RATE.load(Ordering::Relaxed)));
        return;
    }
    ACTIVE_CTX.with(|cell| {
        if let Some(ctx) = cell.borrow_mut().as_mut() {
            ctx.audio.push_sample(left, right);
        }
    });
}

/// Callback de lote de áudio estéreo libretro.
///
/// # Safety
/// Quando `data` não for nulo e `frames > 0`, `data` deve apontar para ao menos `frames * 2` valores `i16` legíveis.
pub unsafe extern "C" fn audio_sample_batch_callback(data: *const i16, frames: usize) -> usize {
    if data.is_null() || frames == 0 {
        return 0;
    }
    if let Some(probe) = crate::PROBE.get() {
        let samples = std::slice::from_raw_parts(data, frames * 2);
        probe.pcm(samples, f64::from_bits(PROBE_RATE.load(Ordering::Relaxed)));
        return frames;
    }
    ACTIVE_CTX.with(|cell| {
        if let Some(ctx) = cell.borrow_mut().as_mut() {
            let samples = std::slice::from_raw_parts(data, frames * 2);
            ctx.audio.push_batch(samples) / 2
        } else {
            0
        }
    })
}

/// Callback de polling de entrada libretro.
///
/// # Safety
/// Deve ser chamado apenas na thread de execução do core libretro.
pub unsafe extern "C" fn input_poll_callback() {
    // Input é atualizado assincronamente via EmuCommand::UpdateInput.
}

/// Callback de leitura de estado de entrada libretro.
///
/// # Safety
/// Deve ser chamado apenas na thread de execução do core libretro.
pub unsafe extern "C" fn input_state_callback(
    port: c_uint,
    device: c_uint,
    index: c_uint,
    id: c_uint,
) -> i16 {
    if port >= 4 {
        return 0;
    }
    if port == 0 && device & 0xff == RETRO_DEVICE_JOYPAD {
        if let Some(probe) = crate::PROBE.get() {
            let pad = PROBE_PAD.load(Ordering::Relaxed);
            if id == 256 {
                probe.input(pad);
                return pad as i16;
            }
            let pressed = pad & 1u16.checked_shl(id).unwrap_or(0);
            probe.input(pressed);
            return i16::from(pressed != 0);
        }
    }
    ACTIVE_CTX.with(|cell| {
        let borrow = cell.borrow();
        let Some(ctx) = borrow.as_ref() else {
            return 0;
        };
        match device & 0xFF {
            RETRO_DEVICE_JOYPAD => {
                if id == 256 {
                    // RETRO_DEVICE_ID_JOYPAD_MASK
                    return ctx.input_bitmasks[port as usize] as i16;
                }
                if id < 16 && (ctx.input_bitmasks[port as usize] & (1 << id)) != 0 {
                    1
                } else {
                    0
                }
            }
            5 /* RETRO_DEVICE_ANALOG */ => {
                if index < 2 && id < 2 {
                    let value = ctx.analog_axes[port as usize][(index as usize) * 2 + (id as usize)];
                    // The host mirrors D-pad right onto the left stick.
                    if port == 0 && index == 0 && id == 0 && value > 0 {
                        if let Some(probe) = crate::PROBE.get() {
                            probe.input(ctx.input_bitmasks[0] & (1 << RETRO_DEVICE_ID_JOYPAD_RIGHT));
                        }
                    }
                    value
                } else if index == 2 && id < 16 {
                    // RETRO_DEVICE_INDEX_ANALOG_BUTTON (ex.: gatilhos analógicos L2/R2)
                    if (ctx.input_bitmasks[port as usize] & (1 << id)) != 0 {
                        32767
                    } else {
                        0
                    }
                } else {
                    0
                }
            }
            6 /* RETRO_DEVICE_POINTER */ => match id {
                0 /* RETRO_DEVICE_ID_POINTER_X */ => ctx.touch_x,
                1 /* RETRO_DEVICE_ID_POINTER_Y */ => ctx.touch_y,
                2 /* RETRO_DEVICE_ID_POINTER_PRESSED */
                    if ctx.touch_frames_remaining > 0 =>
                {
                    1
                }
                _ => 0,
            },
            _ => 0,
        }
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn install_test_context(ps2_bios: Option<CString>) {
        install_context(CallbackContext {
            pixel_format: PixelFormat::ZeroRgb1555,
            system_dir: CString::new(".").unwrap(),
            ps2_bios,
            save_dir: CString::new(".").unwrap(),
            framebuffer: Arc::new(RwLock::new(FrameBuffer::default())),
            audio: AudioRing::new(48_000.0),
            av_info: retro_system_av_info::default(),
            input_bitmasks: [0; 4],
            analog_axes: [[0; 4]; 4],
            disk_control: None,
            hw_render: None,
            gl_ctx: None,
            memory_map: Vec::new(),
            switch_docked: false,
            switch_controller_profile: 0,
            vars_dirty: false,
            shake_frames_remaining: 0,
            touch_frames_remaining: 0,
            touch_x: 0,
            touch_y: 0,
        });
    }

    #[test]
    fn lrps2_receives_selected_bios_for_current_session_only() {
        let mut option = retro_variable {
            key: c"pcsx2_bios".as_ptr(),
            value: std::ptr::null(),
        };
        for name in [Some(c"console.bin"), None] {
            install_test_context(name.map(CStr::to_owned));
            unsafe {
                assert_eq!(environment_callback(
                    RETRO_ENVIRONMENT_GET_VARIABLE,
                    (&mut option as *mut retro_variable).cast(),
                ), name.is_some());
                if let Some(expected) = name {
                    assert!(!option.value.is_null());
                    assert_eq!(CStr::from_ptr(option.value), expected);
                } else {
                    assert!(option.value.is_null());
                }
            }
            clear_context();
        }
    }

    #[test]
    fn experimental_sensor_command_exposes_simulated_motion() {
        unsafe extern "C" fn set_sensor_stub(_: c_uint, _: c_uint, _: c_uint) -> bool {
            false
        }
        unsafe extern "C" fn get_sensor_stub(_: c_uint, _: c_uint) -> f32 {
            0.0
        }
        install_test_context(None);
        let mut sensors = RetroSensorInterface {
            set_sensor_state: set_sensor_stub,
            get_sensor_input: get_sensor_stub,
        };
        unsafe {
            assert!(environment_callback(
                RETRO_ENVIRONMENT_GET_SENSOR_INTERFACE,
                (&mut sensors as *mut RetroSensorInterface).cast(),
            ));
            assert!((sensors.set_sensor_state)(0, 0, 60));
            assert_eq!((sensors.get_sensor_input)(0, 1), -1.0);
            trigger_shake_or_touch(true, false);
            assert_ne!((sensors.get_sensor_input)(0, 0), 0.0);
        }
        clear_context();
    }

    #[test]
    fn preferred_hw_render_matches_target_platform() {
        install_test_context(None);
        let mut preferred: c_uint = 0;
        unsafe {
            assert!(!environment_callback(
                RETRO_ENVIRONMENT_GET_PREFERRED_HW_RENDER,
                std::ptr::null_mut(),
            ));
            assert!(environment_callback(
                RETRO_ENVIRONMENT_GET_PREFERRED_HW_RENDER,
                (&mut preferred as *mut c_uint).cast(),
            ));
        }
        #[cfg(target_os = "android")]
        assert_eq!(preferred, RETRO_HW_CONTEXT_OPENGLES3);
        #[cfg(target_os = "windows")]
        assert_eq!(preferred, RETRO_HW_CONTEXT_OPENGL_CORE);
        clear_context();
    }

    #[test]
    fn hw_render_profile_validates_gles_versions() {
        let mk = |context_type: c_uint, major: c_uint, minor: c_uint| retro_hw_render_callback {
            context_type,
            version_major: major,
            version_minor: minor,
            ..Default::default()
        };

        assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES2, 0, 0)).is_some());
        assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES3, 0, 0)).is_some());
        assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 2, 0)).is_some());
        assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 3, 0)).is_some());
        assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 3, 1)).is_some());
        assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 3, 2)).is_some());

        // Versões inválidas devem ser rejeitadas
        assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 0, 0)).is_none());
        assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 1, 1)).is_none());
        assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 2, 1)).is_none());
        assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 3, 3)).is_none());
        assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 4, 0)).is_none());
        assert!(resolve_hw_render_profile(&mk(99, 0, 0)).is_none());
    }

    #[test]
    fn rumble_interface_updates_and_clears_lock_free_atomics() {
        clear_all_rumble();
        install_test_context(None);
        let mut iface = retro_rumble_interface::default();

        unsafe {
            assert!(!environment_callback(
                RETRO_ENVIRONMENT_GET_RUMBLE_INTERFACE,
                std::ptr::null_mut(),
            ));
            assert!(environment_callback(
                RETRO_ENVIRONMENT_GET_RUMBLE_INTERFACE,
                (&mut iface as *mut retro_rumble_interface).cast(),
            ));
            let set_state = iface.set_rumble_state.expect("rumble callback registered");

            assert!(set_state(0, RETRO_RUMBLE_STRONG, 42000));
            assert!(set_state(0, RETRO_RUMBLE_WEAK, 15000));
            assert!(set_state(3, RETRO_RUMBLE_STRONG, u16::MAX));
            assert!(!set_state(4, RETRO_RUMBLE_STRONG, 1000));
            assert!(!set_state(0, 99, 1000));
        }

        assert_eq!(poll_rumble(0), (42000, 15000));
        assert_eq!(poll_rumble(3), (u16::MAX, 0));
        assert_eq!(poll_rumble(4), (0, 0));

        clear_all_rumble();
        assert_eq!(poll_rumble(0), (0, 0));
        assert_eq!(poll_rumble(3), (0, 0));
        clear_context();
    }
}
