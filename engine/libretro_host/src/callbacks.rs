//! Callbacks C-ABI do libretro encapsulados com segurança de memória.

use std::cell::RefCell;
use std::collections::HashMap;
use std::ffi::{c_char, c_uint, c_void, CStr, CString};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicI16, AtomicU16, AtomicU64, Ordering};
use std::sync::{Arc, OnceLock, RwLock};

static HW_ACCEL_N64_PSP: AtomicBool = AtomicBool::new(true);
static VARS_DIRTY_GLOBAL: AtomicBool = AtomicBool::new(false);
static CORE_RESOLUTIONS: OnceLock<RwLock<HashMap<String, u32>>> = OnceLock::new();
static CORE_OPTIONS_STORE: OnceLock<RwLock<CoreOptionsStore>> = OnceLock::new();

const MAX_CORE_OPTIONS_COUNT: usize = 2048;

/// Definição normalizada de uma opção de core libretro (v0, v1 ou v2).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CoreOptionEntry {
    pub key: String,
    pub desc: String,
    pub info: String,
    pub category: String,
    pub values: Vec<String>,
    pub default_value: String,
    pub current_value: String,
}

#[derive(Debug, Default)]
struct CoreOptionsStore {
    core_id: String,
    system_dir: Option<PathBuf>,
    entries: Vec<CoreOptionEntry>,
    overrides: HashMap<String, String>,
}

fn core_options_store() -> &'static RwLock<CoreOptionsStore> {
    CORE_OPTIONS_STORE.get_or_init(|| RwLock::new(CoreOptionsStore::default()))
}

pub fn sanitize_core_id(raw: &str) -> String {
    let lower = raw.trim().to_ascii_lowercase();
    let stripped = lower
        .strip_suffix("_libretro_android")
        .or_else(|| lower.strip_suffix("_libretro"))
        .unwrap_or(&lower);
    stripped
        .chars()
        .filter(|c| c.is_ascii_alphanumeric() || *c == '_' || *c == '-')
        .collect()
}

fn core_options_file_path(system_dir: &Path, core_id: &str) -> Option<PathBuf> {
    let clean_id = sanitize_core_id(core_id);
    if clean_id.is_empty() {
        return None;
    }
    let base = match system_dir.parent() {
        Some(p) if !p.as_os_str().is_empty() => p.to_path_buf(),
        _ => system_dir.join(".."),
    };
    Some(base.join("core_options").join(format!("{clean_id}.json")))
}

fn load_persisted_core_options(system_dir: &Path, core_id: &str) -> HashMap<String, String> {
    let Some(path) = core_options_file_path(system_dir, core_id) else {
        return HashMap::new();
    };
    let Ok(raw) = std::fs::read_to_string(&path) else {
        return HashMap::new();
    };
    let Ok(serde_json::Value::Object(map)) = serde_json::from_str::<serde_json::Value>(&raw) else {
        return HashMap::new();
    };
    let mut out = HashMap::with_capacity(map.len());
    for (k, v) in map {
        if let Some(s) = v.as_str() {
            out.insert(k, s.to_string());
        }
    }
    out
}

fn persist_core_options(system_dir: &Path, core_id: &str, overrides: &HashMap<String, String>) {
    let Some(path) = core_options_file_path(system_dir, core_id) else {
        return;
    };
    if let Some(parent) = path.parent() {
        let _ = std::fs::create_dir_all(parent);
    }
    let mut map = serde_json::Map::with_capacity(overrides.len());
    for (k, v) in overrides {
        map.insert(k.clone(), serde_json::Value::String(v.clone()));
    }
    if let Ok(json) = serde_json::to_string_pretty(&serde_json::Value::Object(map)) {
        let _ = std::fs::write(&path, json);
    }
}

fn init_core_options_session(core_id: &str, system_dir: &CStr) {
    let clean_id = sanitize_core_id(core_id);
    let sys_path = system_dir.to_str().ok().map(PathBuf::from);
    let loaded = sys_path
        .as_deref()
        .map(|p| load_persisted_core_options(p, &clean_id))
        .unwrap_or_default();

    if let Ok(mut store) = core_options_store().write() {
        store.core_id = clean_id;
        store.system_dir = sys_path;
        store.entries.clear();
        store.overrides = loaded;
    }
}

fn clear_core_options_session() {
    if let Ok(mut store) = core_options_store().write() {
        store.core_id.clear();
        store.system_dir = None;
        store.entries.clear();
        store.overrides.clear();
    }
}

fn register_core_options(mut entries: Vec<CoreOptionEntry>) {
    if let Ok(mut store) = core_options_store().write() {
        for entry in &mut entries {
            if let Some(overridden) = store.overrides.get(&entry.key) {
                entry.current_value = overridden.clone();
            } else if entry.current_value.is_empty() {
                entry.current_value = entry.default_value.clone();
            }
        }
        store.entries = entries;
    }
}

fn lookup_core_option_override(key: &str) -> Option<String> {
    core_options_store()
        .read()
        .ok()
        .and_then(|store| store.overrides.get(key).cloned())
}

fn lookup_core_option_entry_value(key: &str) -> Option<String> {
    core_options_store().read().ok().and_then(|store| {
        store
            .entries
            .iter()
            .find(|e| e.key == key)
            .map(|e| e.current_value.clone())
            .filter(|v| !v.is_empty())
    })
}

/// Retorna a lista atual de opções registradas pelo core ativo.
pub fn get_core_options() -> Vec<CoreOptionEntry> {
    core_options_store()
        .read()
        .map(|store| store.entries.clone())
        .unwrap_or_default()
}

/// Serializa as opções do core ativo como array JSON de `CoreOptionEntry`.
pub fn get_core_options_json() -> String {
    let entries = get_core_options();
    let json_items: Vec<serde_json::Value> = entries
        .into_iter()
        .map(|e| {
            serde_json::json!({
                "key": e.key,
                "desc": e.desc,
                "info": e.info,
                "category": e.category,
                "values": e.values,
                "default_value": e.default_value,
                "current_value": e.current_value,
            })
        })
        .collect();
    serde_json::to_string(&json_items).unwrap_or_else(|_| "[]".to_string())
}

/// Define uma opção de core em tempo real, persiste em `<system_dir>/../core_options/<core_id>.json`
/// e marca `VARS_DIRTY_GLOBAL = true` para notificar o core via `GET_VARIABLE_UPDATE`.
pub fn set_core_option(key: &str, value: &str) -> bool {
    let trimmed_key = key.trim();
    if trimmed_key.is_empty() {
        return false;
    }

    let snapshot = if let Ok(mut store) = core_options_store().write() {
        store
            .overrides
            .insert(trimmed_key.to_string(), value.to_string());
        for entry in &mut store.entries {
            if entry.key == trimmed_key {
                entry.current_value = value.to_string();
            }
        }
        Some((
            store.system_dir.clone(),
            store.core_id.clone(),
            store.overrides.clone(),
        ))
    } else {
        None
    };

    if let Some((Some(sys_dir), core_id, overrides)) = snapshot {
        persist_core_options(&sys_dir, &core_id, &overrides);
    }

    VARS_DIRTY_GLOBAL.store(true, Ordering::SeqCst);
    true
}

unsafe fn opt_cstr(ptr: *const c_char) -> Option<String> {
    if ptr.is_null() {
        return None;
    }
    CStr::from_ptr(ptr).to_str().ok().map(String::from)
}

unsafe fn parse_core_options_v0(data: *const c_void) -> Vec<CoreOptionEntry> {
    let mut entries = Vec::new();
    let mut ptr = data as *const retro_variable;
    for _ in 0..MAX_CORE_OPTIONS_COUNT {
        let var = &*ptr;
        if var.key.is_null() {
            break;
        }
        if let Some(key) = opt_cstr(var.key) {
            let raw = opt_cstr(var.value).unwrap_or_default();
            let (desc, values_part) = match raw.split_once(';') {
                Some((d, v)) => (d.trim().to_string(), v.trim()),
                None => (raw.trim().to_string(), ""),
            };
            let values: Vec<String> = values_part
                .split('|')
                .map(|s| s.trim())
                .filter(|s| !s.is_empty())
                .map(String::from)
                .collect();
            let default_value = values.first().cloned().unwrap_or_default();
            entries.push(CoreOptionEntry {
                key: key.clone(),
                desc: if desc.is_empty() { key } else { desc },
                info: String::new(),
                category: String::new(),
                values,
                current_value: default_value.clone(),
                default_value,
            });
        }
        ptr = ptr.add(1);
    }
    entries
}

unsafe fn extract_option_values(
    vals: &[retro_core_option_value; RETRO_NUM_CORE_OPTION_VALUES_MAX],
) -> Vec<String> {
    let mut out = Vec::new();
    for v in vals {
        if v.value.is_null() {
            break;
        }
        if let Some(s) = opt_cstr(v.value) {
            out.push(s);
        }
    }
    out
}

unsafe fn parse_core_options_v1(data: *const c_void) -> Vec<CoreOptionEntry> {
    let mut entries = Vec::new();
    let mut ptr = data as *const retro_core_option_definition;
    for _ in 0..MAX_CORE_OPTIONS_COUNT {
        let def = &*ptr;
        if def.key.is_null() {
            break;
        }
        if let Some(key) = opt_cstr(def.key) {
            let desc = opt_cstr(def.desc)
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| key.clone());
            let info = opt_cstr(def.info).unwrap_or_default();
            let values = extract_option_values(&def.values);
            let default_value = opt_cstr(def.default_value)
                .filter(|s| !s.is_empty())
                .or_else(|| values.first().cloned())
                .unwrap_or_default();
            entries.push(CoreOptionEntry {
                key,
                desc,
                info,
                category: String::new(),
                values,
                current_value: default_value.clone(),
                default_value,
            });
        }
        ptr = ptr.add(1);
    }
    entries
}

unsafe fn parse_core_options_v2(data: *const c_void) -> Vec<CoreOptionEntry> {
    let v2 = &*(data as *const retro_core_options_v2);
    let mut categories: HashMap<String, String> = HashMap::new();
    if !v2.categories.is_null() {
        let mut cat_ptr = v2.categories;
        for _ in 0..MAX_CORE_OPTIONS_COUNT {
            let cat = &*cat_ptr;
            if cat.key.is_null() {
                break;
            }
            if let Some(ckey) = opt_cstr(cat.key) {
                let cdesc = opt_cstr(cat.desc)
                    .filter(|s| !s.is_empty())
                    .unwrap_or_else(|| ckey.clone());
                categories.insert(ckey, cdesc);
            }
            cat_ptr = cat_ptr.add(1);
        }
    }

    let mut entries = Vec::new();
    if !v2.definitions.is_null() {
        let mut def_ptr = v2.definitions;
        for _ in 0..MAX_CORE_OPTIONS_COUNT {
            let def = &*def_ptr;
            if def.key.is_null() {
                break;
            }
            if let Some(key) = opt_cstr(def.key) {
                let desc = opt_cstr(def.desc_categorized)
                    .filter(|s| !s.is_empty())
                    .or_else(|| opt_cstr(def.desc).filter(|s| !s.is_empty()))
                    .unwrap_or_else(|| key.clone());
                let info = opt_cstr(def.info_categorized)
                    .filter(|s| !s.is_empty())
                    .or_else(|| opt_cstr(def.info).filter(|s| !s.is_empty()))
                    .unwrap_or_default();
                let category = opt_cstr(def.category_key)
                    .filter(|s| !s.is_empty())
                    .map(|ck| categories.get(&ck).cloned().unwrap_or(ck))
                    .unwrap_or_default();
                let values = extract_option_values(&def.values);
                let default_value = opt_cstr(def.default_value)
                    .filter(|s| !s.is_empty())
                    .or_else(|| values.first().cloned())
                    .unwrap_or_default();
                entries.push(CoreOptionEntry {
                    key,
                    desc,
                    info,
                    category,
                    values,
                    current_value: default_value.clone(),
                    default_value,
                });
            }
            def_ptr = def_ptr.add(1);
        }
    }
    entries
}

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
        "play" | "play!" => "play".to_string(),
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
    /// Identificador do core ativo para persistência de opções dinâmicas.
    pub core_id: String,
    /// Cache de `CString` na thread do core para ponteiros estáveis em `GET_VARIABLE`.
    pub var_value_cache: HashMap<String, CString>,
}

thread_local! {
    static ACTIVE_CTX: RefCell<Option<CallbackContext>> = const { RefCell::new(None) };
}

pub fn install_context(ctx: CallbackContext) {
    clear_pointer();
    ensure_shader_cache_dirs(&ctx.system_dir, &ctx.save_dir);
    init_core_options_session(&ctx.core_id, &ctx.system_dir);
    ACTIVE_CTX.with(|cell| {
        *cell.borrow_mut() = Some(ctx);
    });
}

pub fn clear_context() {
    clear_pointer();
    clear_core_options_session();
    ACTIVE_CTX.with(|cell| {
        *cell.borrow_mut() = None;
    });
}

// Estado contínuo de Stylus / Pointer (`RETRO_DEVICE_POINTER`) em atômicos lock-free
// para atualização imediata a partir da UI sem latência de fila.
static POINTER_PRESSED: AtomicBool = AtomicBool::new(false);
static POINTER_X: AtomicI16 = AtomicI16::new(0);
static POINTER_Y: AtomicI16 = AtomicI16::new(0);

/// Atualiza o estado contínuo da Stylus / Pointer (`x, y` em `-32767..=32767`).
pub fn set_pointer(pressed: bool, x: i16, y: i16) {
    POINTER_X.store(x, Ordering::Relaxed);
    POINTER_Y.store(y, Ordering::Relaxed);
    POINTER_PRESSED.store(pressed, Ordering::Release);
}

/// Reseta o estado contínuo da Stylus / Pointer.
pub fn clear_pointer() {
    POINTER_PRESSED.store(false, Ordering::Release);
    POINTER_X.store(0, Ordering::Relaxed);
    POINTER_Y.store(0, Ordering::Relaxed);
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
            | RETRO_ENVIRONMENT_SET_SUPPORT_NO_GAME
            | RETRO_ENVIRONMENT_SET_SERIALIZATION_QUIRKS
            | 65587 /* RETRO_ENVIRONMENT_GET_INPUT_BITMASKS */ => true,
            RETRO_ENVIRONMENT_SET_VARIABLES => {
                if data.is_null() {
                    register_core_options(Vec::new());
                    return true;
                }
                let entries = parse_core_options_v0(data);
                register_core_options(entries);
                true
            }
            RETRO_ENVIRONMENT_SET_CORE_OPTIONS => {
                if data.is_null() {
                    return false;
                }
                let entries = parse_core_options_v1(data);
                register_core_options(entries);
                true
            }
            RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2 => {
                if data.is_null() {
                    return false;
                }
                let entries = parse_core_options_v2(data);
                register_core_options(entries);
                true
            }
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
                    let key_cstr = CStr::from_ptr(var.key);
                    let key_str = key_cstr.to_str().ok();

                    // 1. Override dinâmico definido pelo usuário / persistido em disco tem prioridade máxima.
                    if let Some(overridden) = key_str.and_then(lookup_core_option_override) {
                        if let Ok(cval) = CString::new(overridden) {
                            let k = key_str.unwrap_or_default().to_string();
                            let needs_update = ctx
                                .var_value_cache
                                .get(&k)
                                .map(|existing| existing.as_bytes() != cval.as_bytes())
                                .unwrap_or(true);
                            if needs_update {
                                ctx.var_value_cache.insert(k.clone(), cval);
                            }
                            ctx.var_value_cache
                                .get(&k)
                                .map_or(std::ptr::null(), |c| c.as_ptr())
                        } else {
                            std::ptr::null()
                        }
                    } else {
                        let default_3d_scale =
                            default_3d_resolution_scale(cfg!(target_os = "android"));
                        let hardcoded = match key_cstr.to_bytes() {
                            b"pcsx2_bios" => ctx.ps2_bios.as_ref().map_or(std::ptr::null(), |name| name.as_ptr()),
                            // PSP (PPSSPP)
                            b"ppsspp_backend" => c"opengl".as_ptr(),
                            b"ppsspp_software_rendering" => {
                                if hw_accel_n64_psp() { c"disabled".as_ptr() } else { c"enabled".as_ptr() }
                            }
                            b"ppsspp_internal_resolution" => {
                                match get_core_resolution("ppsspp", default_3d_scale) {
                                    1 => c"480x272".as_ptr(),
                                    2 => c"960x544".as_ptr(),
                                    _ => c"1440x816".as_ptr(),
                                }
                            }
                            b"ppsspp_gpu_hardware_transform" => c"enabled".as_ptr(),
                            b"ppsspp_vertex_cache" => c"enabled".as_ptr(),
                            b"ppsspp_lazy_texture_caching" => c"enabled".as_ptr(),
                            b"ppsspp_fast_memory" => c"enabled".as_ptr(),
                            b"ppsspp_auto_frameskip" => c"disabled".as_ptr(),
                            // Nintendo 64 (Mupen64Plus-Next)
                            b"mupen64plus-rdp-plugin" => {
                                if hw_accel_n64_psp() { c"gliden64".as_ptr() } else { c"angrylion".as_ptr() }
                            }
                            b"mupen64plus-rsp-plugin" => {
                                if hw_accel_n64_psp() { c"hle".as_ptr() } else { c"parallel".as_ptr() }
                            }
                            b"mupen64plus-43screensize" => {
                                match get_core_resolution("mupen64plus", default_3d_scale) {
                                    1 => c"640x480".as_ptr(),
                                    3 => c"1920x1440".as_ptr(),
                                    _ => c"1280x960".as_ptr(),
                                }
                            }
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
                                if cfg!(target_os = "android") {
                                    c"Off".as_ptr()
                                } else {
                                    c"Software".as_ptr()
                                }
                            }
                            b"mupen64plus-CountPerOp" => c"0".as_ptr(),
                            // PS1 (PCSX ReARMed)
                            b"pcsx_rearmed_drc" => c"enabled".as_ptr(),
                            b"pcsx_rearmed_neon_interlace_enable" => c"enabled".as_ptr(),
                            b"pcsx_rearmed_neon_enhancement_enable" => c"disabled".as_ptr(),
                            // PS2 (PCSX2 / LRPS2 & Play!)
                            b"pcsx2_upscale_multiplier" => {
                                match get_core_resolution("pcsx2", default_3d_scale) {
                                    1 => c"1".as_ptr(),
                                    3 => c"3".as_ptr(),
                                    _ => c"2".as_ptr(),
                                }
                            }
                            b"play_res_multi" | b"play_res_factor" => {
                                match get_core_resolution("play", default_3d_scale) {
                                    1 => c"1x".as_ptr(),
                                    3 => c"4x".as_ptr(),
                                    _ => c"2x".as_ptr(),
                                }
                            }
                            // Nintendo 3DS (Citra)
                            b"citra_resolution_factor" => {
                                match get_core_resolution("citra", default_3d_scale) {
                                    1 => c"1x (Native)".as_ptr(),
                                    2 => c"2x (800x480)".as_ptr(),
                                    _ => c"3x (1200x720)".as_ptr(),
                                }
                            }
                            b"citra_use_cpu_jit" => c"enabled".as_ptr(),
                            b"citra_use_hw_renderer" => c"enabled".as_ptr(),
                            b"citra_use_hw_shader" => c"enabled".as_ptr(),
                            b"citra_use_shader_jit" => c"enabled".as_ptr(),
                            b"citra_shaders_accurate_mul" => c"disabled".as_ptr(),
                            b"citra_use_acc_geo_shaders" => c"disabled".as_ptr(),
                            b"citra_use_vsync_new" => c"disabled".as_ptr(),
                            b"citra_audio_stretching" => c"enabled".as_ptr(),
                            b"citra_layout_option" => c"Default Top-Bottom Screen".as_ptr(),
                            b"citra_swap_screen" => c"Top".as_ptr(),
                            // GameCube / Wii (Dolphin)
                            b"dolphin_efb_scale" => {
                                match get_core_resolution("dolphin", default_3d_scale) {
                                    1 => c"x1 (640 x 528)".as_ptr(),
                                    3 => c"x3 (1920 x 1584)".as_ptr(),
                                    _ => c"x2 (1280 x 1056)".as_ptr(),
                                }
                            }
                            b"dolphin_shader_compilation_mode" => {
                                if cfg!(target_os = "android") {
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
                            b"reicast_threaded_rendering" | b"flycast_threaded_rendering" => {
                                c"enabled".as_ptr()
                            }
                            b"reicast_alpha_sorting" | b"flycast_alpha_sorting" => {
                                c"per-triangle (normal)".as_ptr()
                            }
                            b"reicast_mipmapping" | b"flycast_mipmapping" => {
                                if cfg!(target_os = "android") {
                                    c"disabled".as_ptr()
                                } else {
                                    std::ptr::null()
                                }
                            }
                            // Nintendo DS (melonDS)
                            b"melonds_threaded_renderer" => c"enabled".as_ptr(),
                            b"melonds_jit_enable" => c"enabled".as_ptr(),
                            b"melonds_opengl_renderer" => {
                                if cfg!(target_os = "android") {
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
                        };

                        if !hardcoded.is_null() {
                            hardcoded
                        } else if let Some(val) = key_str.and_then(lookup_core_option_entry_value) {
                            if let Ok(cval) = CString::new(val) {
                                let k = key_str.unwrap_or_default().to_string();
                                let needs_update = ctx
                                    .var_value_cache
                                    .get(&k)
                                    .map(|existing| existing.as_bytes() != cval.as_bytes())
                                    .unwrap_or(true);
                                if needs_update {
                                    ctx.var_value_cache.insert(k.clone(), cval);
                                }
                                ctx.var_value_cache
                                    .get(&k)
                                    .map_or(std::ptr::null(), |c| c.as_ptr())
                            } else {
                                std::ptr::null()
                            }
                        } else {
                            std::ptr::null()
                        }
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
                    *(data as *mut c_uint) = 2;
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
                    fb.bottom_left_origin = flip_y;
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
            fb.bottom_left_origin = false;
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
            6 /* RETRO_DEVICE_POINTER */ => {
                let live_pressed = POINTER_PRESSED.load(Ordering::Acquire);
                let pulse_pressed = ctx.touch_frames_remaining > 0;
                match id {
                    0 /* RETRO_DEVICE_ID_POINTER_X */ => {
                        if live_pressed {
                            POINTER_X.load(Ordering::Relaxed)
                        } else {
                            ctx.touch_x
                        }
                    }
                    1 /* RETRO_DEVICE_ID_POINTER_Y */ => {
                        if live_pressed {
                            POINTER_Y.load(Ordering::Relaxed)
                        } else {
                            ctx.touch_y
                        }
                    }
                    2 /* RETRO_DEVICE_ID_POINTER_PRESSED */ => {
                        i16::from(live_pressed || pulse_pressed)
                    }
                    _ => 0,
                }
            }
            _ => 0,
        }
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    static CALLBACK_TEST_LOCK: std::sync::Mutex<()> = std::sync::Mutex::new(());

    fn lock_callback_tests() -> std::sync::MutexGuard<'static, ()> {
        CALLBACK_TEST_LOCK
            .lock()
            .unwrap_or_else(|e| e.into_inner())
    }

    fn install_test_context(ps2_bios: Option<CString>) {
        install_context(CallbackContext {
            pixel_format: PixelFormat::ZeroRgb1555,
            system_dir: CString::new(".").unwrap(),
            ps2_bios,
            save_dir: CString::new(".").unwrap(),
            framebuffer: Arc::new(RwLock::new(FrameBuffer::default())),
            audio: AudioRing::new_silent(48_000.0),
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
            core_id: String::new(),
            var_value_cache: HashMap::new(),
        });
    }

    #[test]
    fn lrps2_receives_selected_bios_for_current_session_only() {
        let _guard = lock_callback_tests();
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
        let _guard = lock_callback_tests();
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
        let _guard = lock_callback_tests();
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
        let _guard = lock_callback_tests();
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

    fn install_test_context_with_core(core_id: &str, system_dir: &Path) {
        install_context(CallbackContext {
            pixel_format: PixelFormat::ZeroRgb1555,
            system_dir: CString::new(system_dir.to_string_lossy().as_ref()).unwrap(),
            ps2_bios: None,
            save_dir: CString::new(system_dir.to_string_lossy().as_ref()).unwrap(),
            framebuffer: Arc::new(RwLock::new(FrameBuffer::default())),
            audio: AudioRing::new_silent(48_000.0),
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
            core_id: core_id.to_string(),
            var_value_cache: HashMap::new(),
        });
    }

    #[test]
    fn core_options_v0_v1_v2_parsing_and_dirty_flag_persistence() {
        let _guard = lock_callback_tests();
        let nanos = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let root = std::env::temp_dir().join(format!("ue_core_opts_{nanos}"));
        let sys_dir = root.join("system");
        std::fs::create_dir_all(&sys_dir).unwrap();

        install_test_context_with_core("snes9x_libretro", &sys_dir);

        // Verifica versão reportada = 2
        let mut opts_ver: c_uint = 0;
        unsafe {
            assert!(environment_callback(
                RETRO_ENVIRONMENT_GET_CORE_OPTIONS_VERSION,
                (&mut opts_ver as *mut c_uint).cast(),
            ));
        }
        assert_eq!(opts_ver, 2);

        // --- v0: RETRO_ENVIRONMENT_SET_VARIABLES ---
        let v0_vars = [
            retro_variable {
                key: c"snes9x_aspect".as_ptr(),
                value: c"Preferred aspect ratio; 4:3|8:7|uncorrected".as_ptr(),
            },
            retro_variable {
                key: std::ptr::null(),
                value: std::ptr::null(),
            },
        ];
        unsafe {
            assert!(environment_callback(
                RETRO_ENVIRONMENT_SET_VARIABLES,
                v0_vars.as_ptr() as *mut c_void,
            ));
        }
        let entries_v0 = get_core_options();
        assert_eq!(entries_v0.len(), 1);
        assert_eq!(entries_v0[0].key, "snes9x_aspect");
        assert_eq!(entries_v0[0].desc, "Preferred aspect ratio");
        assert_eq!(entries_v0[0].values, vec!["4:3", "8:7", "uncorrected"]);
        assert_eq!(entries_v0[0].default_value, "4:3");
        assert_eq!(entries_v0[0].current_value, "4:3");

        // --- v1: RETRO_ENVIRONMENT_SET_CORE_OPTIONS ---
        let mut v1_def = retro_core_option_definition {
            key: c"snes9x_overclock".as_ptr(),
            desc: c"Reduce Slowdown".as_ptr(),
            info: c"Overclock SuperFX".as_ptr(),
            default_value: c"compatible".as_ptr(),
            ..Default::default()
        };
        v1_def.values[0] = retro_core_option_value {
            value: c"disabled".as_ptr(),
            label: c"Disabled".as_ptr(),
        };
        v1_def.values[1] = retro_core_option_value {
            value: c"compatible".as_ptr(),
            label: c"Compatible".as_ptr(),
        };
        let v1_defs = [v1_def, retro_core_option_definition::default()];
        unsafe {
            assert!(environment_callback(
                RETRO_ENVIRONMENT_SET_CORE_OPTIONS,
                v1_defs.as_ptr() as *mut c_void,
            ));
        }
        let entries_v1 = get_core_options();
        assert_eq!(entries_v1.len(), 1);
        assert_eq!(entries_v1[0].key, "snes9x_overclock");
        assert_eq!(entries_v1[0].desc, "Reduce Slowdown");
        assert_eq!(entries_v1[0].info, "Overclock SuperFX");
        assert_eq!(entries_v1[0].values, vec!["disabled", "compatible"]);
        assert_eq!(entries_v1[0].default_value, "compatible");
        assert_eq!(entries_v1[0].current_value, "compatible");

        // --- v2: RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2 ---
        let v2_cats = [
            retro_core_option_v2_category {
                key: c"video".as_ptr(),
                desc: c"Video Settings".as_ptr(),
                info: c"Display options".as_ptr(),
            },
            retro_core_option_v2_category::default(),
        ];
        let mut v2_def = retro_core_option_v2_definition {
            key: c"snes9x_blargg".as_ptr(),
            desc: c"Blargg NTSC Filter".as_ptr(),
            desc_categorized: c"NTSC Filter".as_ptr(),
            info: c"Legacy info".as_ptr(),
            info_categorized: c"Applies NTSC video filter".as_ptr(),
            category_key: c"video".as_ptr(),
            default_value: c"disabled".as_ptr(),
            ..Default::default()
        };
        v2_def.values[0] = retro_core_option_value {
            value: c"disabled".as_ptr(),
            label: c"Disabled".as_ptr(),
        };
        v2_def.values[1] = retro_core_option_value {
            value: c"rgb".as_ptr(),
            label: c"RGB".as_ptr(),
        };
        let v2_defs = [v2_def, retro_core_option_v2_definition::default()];
        let v2_bundle = retro_core_options_v2 {
            categories: v2_cats.as_ptr(),
            definitions: v2_defs.as_ptr(),
        };
        unsafe {
            assert!(environment_callback(
                RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2,
                (&v2_bundle as *const retro_core_options_v2) as *mut c_void,
            ));
        }
        let entries_v2 = get_core_options();
        assert_eq!(entries_v2.len(), 1);
        assert_eq!(entries_v2[0].key, "snes9x_blargg");
        assert_eq!(entries_v2[0].desc, "NTSC Filter");
        assert_eq!(entries_v2[0].info, "Applies NTSC video filter");
        assert_eq!(entries_v2[0].category, "Video Settings");
        assert_eq!(entries_v2[0].values, vec!["disabled", "rgb"]);
        assert_eq!(entries_v2[0].current_value, "disabled");

        // --- set_core_option marca VARS_DIRTY_GLOBAL e atualiza GET_VARIABLE ---
        let mut updated = false;
        unsafe {
            // Limpa qualquer estado anterior
            let _ = environment_callback(
                RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE,
                (&mut updated as *mut bool).cast(),
            );
        }
        assert!(set_core_option("snes9x_blargg", "rgb"));
        unsafe {
            assert!(environment_callback(
                RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE,
                (&mut updated as *mut bool).cast(),
            ));
            assert!(updated, "GET_VARIABLE_UPDATE deve retornar true após set_core_option");

            let mut var = retro_variable {
                key: c"snes9x_blargg".as_ptr(),
                value: std::ptr::null(),
            };
            assert!(environment_callback(
                RETRO_ENVIRONMENT_GET_VARIABLE,
                (&mut var as *mut retro_variable).cast(),
            ));
            assert!(!var.value.is_null());
            assert_eq!(CStr::from_ptr(var.value).to_str().unwrap(), "rgb");
        }

        // Verifica persistência em <system_dir>/../core_options/<core_id>.json
        let persisted = root.join("core_options").join("snes9x.json");
        assert!(persisted.is_file());

        // Nova sessão deve recarregar o override persistido automaticamente
        clear_context();
        install_test_context_with_core("snes9x_libretro", &sys_dir);
        unsafe {
            assert!(environment_callback(
                RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2,
                (&v2_bundle as *const retro_core_options_v2) as *mut c_void,
            ));
        }
        let reloaded = get_core_options();
        assert_eq!(reloaded[0].current_value, "rgb");

        clear_context();
        let _ = std::fs::remove_dir_all(&root);
    }

    #[test]
    fn continuous_pointer_updates_lock_free_and_resets_on_clear() {
        let _guard = lock_callback_tests();
        install_test_context(None);
        unsafe {
            assert_eq!(input_state_callback(0, 6, 0, 2), 0);
            set_pointer(true, 12345, -24576);
            assert_eq!(input_state_callback(0, 6, 0, 0), 12345);
            assert_eq!(input_state_callback(0, 6, 0, 1), -24576);
            assert_eq!(input_state_callback(0, 6, 0, 2), 1);

            set_pointer(false, 12345, -24576);
            assert_eq!(input_state_callback(0, 6, 0, 2), 0);

            // Pulse touch fallback continua funcionando.
            trigger_shake_or_touch(false, true);
            assert_eq!(input_state_callback(0, 6, 0, 2), 1);
            assert_eq!(input_state_callback(0, 6, 0, 0), 0);
            assert_eq!(input_state_callback(0, 6, 0, 1), 0);
        }
        clear_context();
        assert!(!POINTER_PRESSED.load(Ordering::Acquire));
    }

    #[test]
    fn dual_screen_cores_expose_deterministic_top_bottom_defaults() {
        let _guard = lock_callback_tests();
        install_test_context(None);
        let expected = [
            (c"melonds_screen_layout", "Top/Bottom"),
            (c"melonds_screen_gap", "0"),
            (c"melonds_touch_mode", "Touch"),
            (c"melonds_mic_input", "Blow Noise"),
            (c"citra_layout_option", "Default Top-Bottom Screen"),
            (c"citra_swap_screen", "Top"),
        ];
        unsafe {
            for (key, want) in expected {
                let mut var = retro_variable {
                    key: key.as_ptr(),
                    value: std::ptr::null(),
                };
                assert!(environment_callback(
                    RETRO_ENVIRONMENT_GET_VARIABLE,
                    (&mut var as *mut retro_variable).cast(),
                ));
                assert!(!var.value.is_null());
                assert_eq!(CStr::from_ptr(var.value).to_str().unwrap(), want);
            }
        }
        clear_context();
    }

    #[test]
    fn hw_accel_n64_psp_starts_enabled_and_supports_explicit_toggle() {
        let _guard = lock_callback_tests();
        assert!(hw_accel_n64_psp(), "HW_ACCEL_N64_PSP must default to true");
        install_test_context(None);

        let query_var = |key: &CStr| -> String {
            let mut var = retro_variable {
                key: key.as_ptr(),
                value: std::ptr::null(),
            };
            unsafe {
                assert!(environment_callback(
                    RETRO_ENVIRONMENT_GET_VARIABLE,
                    (&mut var as *mut retro_variable).cast(),
                ));
                assert!(!var.value.is_null());
                CStr::from_ptr(var.value).to_str().unwrap().to_string()
            }
        };

        assert_eq!(query_var(c"mupen64plus-rdp-plugin"), "gliden64");
        assert_eq!(query_var(c"mupen64plus-rsp-plugin"), "hle");
        assert_eq!(query_var(c"mupen64plus-ThreadedRenderer"), "True");
        assert_eq!(query_var(c"mupen64plus-EnableShadersStorage"), "True");
        assert_eq!(query_var(c"mupen64plus-EnableCopyColorToRDRAM"), "Async");
        assert_eq!(query_var(c"mupen64plus-CountPerOp"), "0");

        assert_eq!(query_var(c"ppsspp_software_rendering"), "disabled");
        assert_eq!(query_var(c"ppsspp_backend"), "opengl");
        assert_eq!(query_var(c"ppsspp_gpu_hardware_transform"), "enabled");
        assert_eq!(query_var(c"ppsspp_vertex_cache"), "enabled");
        assert_eq!(query_var(c"ppsspp_lazy_texture_caching"), "enabled");
        assert_eq!(query_var(c"ppsspp_fast_memory"), "enabled");
        assert_eq!(query_var(c"ppsspp_auto_frameskip"), "disabled");

        // Explicit toggle remains functional
        set_hw_accel_n64_psp(false);
        assert!(!hw_accel_n64_psp());
        assert_eq!(query_var(c"mupen64plus-rdp-plugin"), "angrylion");
        assert_eq!(query_var(c"ppsspp_software_rendering"), "enabled");

        set_hw_accel_n64_psp(true);
        assert!(hw_accel_n64_psp());
        assert_eq!(query_var(c"mupen64plus-rdp-plugin"), "gliden64");
        assert_eq!(query_var(c"ppsspp_software_rendering"), "disabled");

        clear_context();
    }

    #[test]
    fn default_3d_resolution_scale_is_platform_smart() {
        assert_eq!(default_3d_resolution_scale(true), 1);
        assert!(default_3d_resolution_scale(false) >= 2);
    }

    #[test]
    fn mobile_and_3d_core_performance_defaults_respect_user_overrides() {
        let _guard = lock_callback_tests();
        install_test_context(None);

        let expected = [
            (c"melonds_threaded_renderer", "enabled"),
            (c"melonds_jit_enable", "enabled"),
            (c"citra_use_cpu_jit", "enabled"),
            (c"citra_use_hw_renderer", "enabled"),
            (c"citra_use_hw_shader", "enabled"),
            (c"citra_use_shader_jit", "enabled"),
            (c"citra_shaders_accurate_mul", "disabled"),
            (c"citra_use_acc_geo_shaders", "disabled"),
            (c"citra_use_vsync_new", "disabled"),
            (c"citra_audio_stretching", "enabled"),
            (c"pcsx_rearmed_drc", "enabled"),
            (c"pcsx_rearmed_neon_interlace_enable", "enabled"),
            (c"pcsx_rearmed_neon_enhancement_enable", "disabled"),
            (c"reicast_threaded_rendering", "enabled"),
            (c"flycast_threaded_rendering", "enabled"),
            (c"reicast_alpha_sorting", "per-triangle (normal)"),
            (c"flycast_alpha_sorting", "per-triangle (normal)"),
            (c"dolphin_wait_for_shaders", "disabled"),
            (c"dolphin_efb_to_texture", "enabled"),
            (c"dolphin_CPUThread", "enabled"),
        ];

        unsafe {
            for (key, want) in expected {
                let mut var = retro_variable {
                    key: key.as_ptr(),
                    value: std::ptr::null(),
                };
                assert!(environment_callback(
                    RETRO_ENVIRONMENT_GET_VARIABLE,
                    (&mut var as *mut retro_variable).cast(),
                ));
                assert!(!var.value.is_null(), "missing value for {:?}", key);
                assert_eq!(CStr::from_ptr(var.value).to_str().unwrap(), want);
            }

            // User override via Core Options sheet must always take precedence over defaults.
            assert!(set_core_option("citra_shaders_accurate_mul", "enabled"));
            assert!(set_core_option("pcsx_rearmed_neon_enhancement_enable", "enabled"));

            let mut citra_mul = retro_variable {
                key: c"citra_shaders_accurate_mul".as_ptr(),
                value: std::ptr::null(),
            };
            assert!(environment_callback(
                RETRO_ENVIRONMENT_GET_VARIABLE,
                (&mut citra_mul as *mut retro_variable).cast(),
            ));
            assert_eq!(CStr::from_ptr(citra_mul.value).to_str().unwrap(), "enabled");

            let mut pcsx_enh = retro_variable {
                key: c"pcsx_rearmed_neon_enhancement_enable".as_ptr(),
                value: std::ptr::null(),
            };
            assert!(environment_callback(
                RETRO_ENVIRONMENT_GET_VARIABLE,
                (&mut pcsx_enh as *mut retro_variable).cast(),
            ));
            assert_eq!(CStr::from_ptr(pcsx_enh.value).to_str().unwrap(), "enabled");
        }

        clear_context();
    }

    #[test]
    fn software_video_refresh_marks_top_left_origin() {
        let _guard = lock_callback_tests();
        let fb = Arc::new(RwLock::new(FrameBuffer {
            width: 0,
            height: 0,
            frame_id: 0,
            bottom_left_origin: true,
            pixels_rgba: Vec::new(),
        }));
        install_context(CallbackContext {
            pixel_format: PixelFormat::Xrgb8888,
            system_dir: CString::new(".").unwrap(),
            ps2_bios: None,
            save_dir: CString::new(".").unwrap(),
            framebuffer: Arc::clone(&fb),
            audio: AudioRing::new_silent(48_000.0),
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
            core_id: String::new(),
            var_value_cache: HashMap::new(),
        });

        let px = 0x00112233u32.to_le_bytes();
        unsafe {
            video_refresh_callback(px.as_ptr().cast(), 1, 1, 4);
        }

        let guard = fb.read().unwrap();
        assert_eq!(guard.width, 1);
        assert_eq!(guard.height, 1);
        assert_eq!(guard.frame_id, 1);
        assert!(!guard.bottom_left_origin);
        assert_eq!(guard.pixels_rgba, vec![0x11, 0x22, 0x33, 255]);
        drop(guard);
        clear_context();
    }
}
