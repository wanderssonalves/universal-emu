//! Fachada pública do motor Rust para integração com Flutter (via dart:ffi / flutter_rust_bridge).

pub mod ffi;

use std::path::PathBuf;
use std::sync::{Mutex, OnceLock};

use core_manager::bios::{self, BiosSpec, BiosValidationResult};
use core_manager::CoreManager;
use library::covers::CoverCache;
use library::scanner::ScannedGame;
use libretro_host::{CoreSession, EmuCommand, FrameBuffer, SessionConfig};

static ACTIVE_SESSION: OnceLock<Mutex<Option<CoreSession>>> = OnceLock::new();

fn session_slot() -> &'static Mutex<Option<CoreSession>> {
    ACTIVE_SESSION.get_or_init(|| Mutex::new(None))
}

fn send_command(cmd: EmuCommand) {
    if let Ok(guard) = session_slot().lock() {
        if let Some(session) = guard.as_ref() {
            session.send(cmd);
        }
    }
}

// --- Gerenciador de Cores ---

pub fn is_core_installed(cores_dir: String, core_id: String) -> bool {
    let manager = CoreManager::new(PathBuf::from(cores_dir));
    manager.is_installed(&core_id)
}

pub fn install_core(
    cores_dir: String,
    catalog_json: String,
    core_id: String,
) -> Result<String, String> {
    let catalog =
        CoreManager::load_catalog_from_str(&catalog_json).map_err(|e| e.to_string())?;
    let manager = CoreManager::new(PathBuf::from(cores_dir));
    let path = manager
        .install_core(&catalog, &core_id)
        .map_err(|e| e.to_string())?;
    Ok(path.to_string_lossy().into_owned())
}

pub fn remove_core(cores_dir: String, core_id: String) -> Result<(), String> {
    let manager = CoreManager::new(PathBuf::from(cores_dir));
    manager.remove_core(&core_id).map_err(|e| e.to_string())
}

// --- Validação de BIOS ---

pub fn known_bios_specs() -> Vec<BiosSpec> {
    bios::known_bios_specs()
}

pub fn validate_bios(path: String, expected_md5: String) -> Result<BiosValidationResult, String> {
    bios::validate_bios_file(PathBuf::from(path).as_path(), &expected_md5)
        .map_err(|e| e.to_string())
}

pub fn validate_known_bios(path: String) -> Result<BiosValidationResult, String> {
    bios::validate_known_bios(PathBuf::from(path).as_path()).map_err(|e| e.to_string())
}

// --- Biblioteca e Capas ---

pub fn scan_roms(roms_dir: String, allowed_extensions: Vec<String>) -> Vec<String> {
    library::scan_directory(PathBuf::from(roms_dir).as_path(), &allowed_extensions)
        .unwrap_or_default()
        .into_iter()
        .filter_map(|p| p.to_str().map(String::from))
        .collect()
}

pub fn scan_and_group_roms(
    roms_dir: String,
    allowed_extensions: Vec<String>,
) -> Result<Vec<ScannedGame>, String> {
    library::scanner::scan_and_group(PathBuf::from(roms_dir).as_path(), &allowed_extensions)
        .map_err(|e| e.to_string())
}

pub fn fetch_cover(
    cache_root: String,
    system: String,
    title: String,
    crc32: String,
) -> Result<String, String> {
    let cache = CoverCache::new(PathBuf::from(cache_root));
    let path = cache
        .fetch_or_cached(&system, &title, &crc32)
        .map_err(|e| e.to_string())?;
    Ok(path.to_string_lossy().into_owned())
}

// --- Sessão de Emulação ---

pub fn start_emulation(
    core_path: String,
    rom_path: String,
    system_dir: String,
    save_dir: String,
) -> Result<(), String> {
    let session = CoreSession::start(SessionConfig {
        core_path: PathBuf::from(core_path),
        rom_path: PathBuf::from(rom_path),
        system_dir: PathBuf::from(system_dir),
        save_dir: PathBuf::from(save_dir),
    })
    .map_err(|e| e.to_string())?;

    if let Ok(mut guard) = session_slot().lock() {
        *guard = Some(session);
    }
    Ok(())
}

pub fn stop_emulation() {
    if let Ok(mut guard) = session_slot().lock() {
        if let Some(session) = guard.take() {
            session.stop();
        }
    }
}

pub fn pause_emulation() {
    send_command(EmuCommand::Pause);
}

pub fn resume_emulation() {
    send_command(EmuCommand::Resume);
}

pub fn reset_emulation() {
    send_command(EmuCommand::Reset);
}

pub fn send_input(port: usize, bitmask: u16) {
    send_command(EmuCommand::UpdateInput { port, bitmask });
}

pub fn set_fast_forward(multiplier: f32) {
    send_command(EmuCommand::SetFastForward(multiplier));
}

pub fn set_volume(volume: f32) {
    send_command(EmuCommand::SetVolume(volume));
}

pub fn swap_disc(disc_index: u32) {
    send_command(EmuCommand::SwapDisc(disc_index));
}

pub fn save_state(path: String) {
    send_command(EmuCommand::SaveState(PathBuf::from(path)));
}

pub fn load_state(path: String) {
    send_command(EmuCommand::LoadState(PathBuf::from(path)));
}

pub fn latest_frame() -> Option<FrameBuffer> {
    let guard = session_slot().lock().ok()?;
    let session = guard.as_ref()?;
    let fb = session.framebuffer();
    let read = fb.read().ok()?;
    Some(read.clone())
}
