//! Fachada pública do motor Rust para integração com Flutter (via dart:ffi / flutter_rust_bridge).

pub mod ffi;

use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, OnceLock};
use std::time::Duration;

use core_manager::bios::{self, BiosSpec, BiosValidationResult, CoreFirmwareDiagnostic};
use core_manager::CoreManager;
use library::covers::CoverCache;
use library::scanner::ScannedGame;
use libretro_host::session::next_op_id;
use libretro_host::{
    CoreSession, EmuCommand, FrameBuffer, SessionConfig, StateOpResult, StateOpStatus,
};

static ACTIVE_SESSION: OnceLock<Mutex<Option<Arc<CoreSession>>>> = OnceLock::new();
static LIFECYCLE_LOCK: OnceLock<Mutex<()>> = OnceLock::new();
static NEXT_CONSOLE_ID: std::sync::atomic::AtomicU32 = std::sync::atomic::AtomicU32::new(0);

pub fn set_next_system(system: String) {
    let cid = retroachievements::console_id_from_system(&system);
    NEXT_CONSOLE_ID.store(cid, std::sync::atomic::Ordering::SeqCst);
}

fn session_slot() -> &'static Mutex<Option<Arc<CoreSession>>> {
    ACTIVE_SESSION.get_or_init(|| Mutex::new(None))
}

fn lifecycle_lock() -> &'static Mutex<()> {
    LIFECYCLE_LOCK.get_or_init(|| Mutex::new(()))
}

fn lock_recover<T>(m: &Mutex<T>) -> std::sync::MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|e| e.into_inner())
}

fn active_session() -> Option<Arc<CoreSession>> {
    lock_recover(session_slot()).as_ref().map(Arc::clone)
}

fn send_command(cmd: EmuCommand) {
    if let Some(session) = active_session() {
        session.send(cmd);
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

pub fn diagnose_core_firmware(core_id: String, system_dir: String) -> CoreFirmwareDiagnostic {
    bios::diagnose_core_firmware(&core_id, PathBuf::from(system_dir).as_path())
}

// --- Backup / Exportação de Saves ---

fn write_dir_to_zip<W: std::io::Write + std::io::Seek>(
    base_dir: &std::path::Path,
    current_dir: &std::path::Path,
    dest_zip: &std::path::Path,
    zip: &mut zip::ZipWriter<W>,
    options: zip::write::SimpleFileOptions,
) -> Result<usize, String> {
    let mut count = 0usize;
    let entries = std::fs::read_dir(current_dir).map_err(|e| e.to_string())?;
    for entry in entries {
        let entry = entry.map_err(|e| e.to_string())?;
        let path = entry.path();
        if path == dest_zip {
            continue;
        }
        let file_type = entry.file_type().map_err(|e| e.to_string())?;
        if file_type.is_symlink() {
            continue;
        }
        if file_type.is_dir() {
            count += write_dir_to_zip(base_dir, &path, dest_zip, zip, options)?;
        } else if file_type.is_file() {
            let rel = path
                .strip_prefix(base_dir)
                .map_err(|e| e.to_string())?
                .to_string_lossy()
                .replace('\\', "/");
            zip.start_file(rel, options).map_err(|e| e.to_string())?;
            let mut f = std::fs::File::open(&path).map_err(|e| e.to_string())?;
            std::io::copy(&mut f, zip).map_err(|e| e.to_string())?;
            count += 1;
        }
    }
    Ok(count)
}

/// Compacta todos os arquivos da pasta `save_dir` em um arquivo ZIP em `dest_zip_path`.
/// Retorna o número de arquivos exportados em caso de sucesso.
pub fn export_saves_zip(save_dir: String, dest_zip_path: String) -> Result<usize, String> {
    let src = PathBuf::from(&save_dir);
    if !src.is_dir() {
        return Err(format!("Pasta de saves não encontrada: '{save_dir}'"));
    }
    let dest = PathBuf::from(&dest_zip_path);
    if let Some(parent) = dest.parent() {
        if !parent.as_os_str().is_empty() {
            std::fs::create_dir_all(parent).map_err(|e| e.to_string())?;
        }
    }

    let file = std::fs::File::create(&dest).map_err(|e| e.to_string())?;
    let mut zip = zip::ZipWriter::new(file);
    let options = zip::write::SimpleFileOptions::default()
        .compression_method(zip::CompressionMethod::Deflated);

    let count = write_dir_to_zip(&src, &src, &dest, &mut zip, options)?;
    zip.finish().map_err(|e| e.to_string())?;
    Ok(count)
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

fn check_dolphin_system_files(rom_path: &Path, system_dir: &Path) -> Result<(), String> {
    use std::io::Read;

    let mut header = [0; 32];
    let is_gamecube = std::fs::File::open(rom_path)
        .and_then(|mut file| file.read_exact(&mut header))
        .is_ok()
        && header[0x1c..] == [0xc2, 0x33, 0x9f, 0x3d];
    if !is_gamecube {
        return Ok(());
    }

    let sys = system_dir.join("dolphin-emu").join("Sys");
    let missing: Vec<_> = [
        "GC/font_western.bin",
        "GC/font_japanese.bin",
        "codehandler.bin",
    ]
    .into_iter()
    .filter(|name| {
        !sys.join(name)
            .metadata()
            .is_ok_and(|file| file.is_file() && file.len() > 0)
    })
    .collect();
    if missing.is_empty() {
        return Ok(());
    }
    Err(format!(
        "Arquivos de sistema do Dolphin ausentes ou vazios ({}). Extraia a pasta dolphin-emu/Sys do pacote oficial Dolphin.zip do Libretro para '{}'.",
        missing.join(", "),
        system_dir.display()
    ))
}

fn stop_emulation_inner() {
    let taken = lock_recover(session_slot()).take();
    if let Some(session) = taken {
        session.shutdown();
    }
}

pub fn start_emulation(
    core_path: String,
    rom_path: String,
    system_dir: String,
    save_dir: String,
) -> Result<(), String> {
    let _lifecycle = lock_recover(lifecycle_lock());
    let console_id = NEXT_CONSOLE_ID.swap(0, std::sync::atomic::Ordering::SeqCst);
    let core_path = PathBuf::from(core_path);
    let rom_path = PathBuf::from(rom_path);
    let system_dir = PathBuf::from(system_dir);
    let is_dolphin = core_path
        .file_stem()
        .and_then(|stem| stem.to_str())
        .is_some_and(|stem| {
            stem.eq_ignore_ascii_case("dolphin_libretro")
                || stem.eq_ignore_ascii_case("dolphin_libretro_android")
        });
    if is_dolphin {
        check_dolphin_system_files(&rom_path, &system_dir)?;
    }

    // Encerra deterministicamente qualquer sessão anterior antes de iniciar outra,
    // sem manter ACTIVE_SESSION bloqueado durante o join() da thread antiga.
    stop_emulation_inner();

    let session = CoreSession::start(SessionConfig {
        core_path,
        rom_path,
        system_dir,
        save_dir: PathBuf::from(save_dir),
        console_id,
    })
    .map_err(|e| e.to_string())?;

    *lock_recover(session_slot()) = Some(Arc::new(session));
    Ok(())
}

pub fn stop_emulation() {
    let _lifecycle = lock_recover(lifecycle_lock());
    stop_emulation_inner();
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

pub fn set_switch_mode(docked: bool, controller_profile: u32) {
    send_command(EmuCommand::SetSwitchMode {
        docked,
        controller_profile: controller_profile.min(4),
    });
}

pub fn trigger_shake_or_touch(shake: bool, touch: bool) {
    send_command(EmuCommand::TriggerShakeOrTouch { shake, touch });
}

pub fn can_save_state() -> bool {
    active_session()
        .map(|s| s.can_save_state())
        .unwrap_or(false)
}

pub fn current_session_id() -> u64 {
    active_session().map(|s| s.session_id()).unwrap_or(0)
}

pub fn save_state(path: String) {
    send_command(EmuCommand::SaveState {
        op_id: next_op_id(),
        path: PathBuf::from(path),
        reply: None,
    });
}

pub fn load_state(path: String) {
    send_command(EmuCommand::LoadState {
        op_id: next_op_id(),
        path: PathBuf::from(path),
        reply: None,
    });
}

pub fn save_state_confirmed(
    path: String,
    expected_session_id: u64,
    timeout_ms: u32,
) -> StateOpResult {
    let Some(session) = active_session() else {
        return StateOpResult::new(
            0,
            next_op_id(),
            StateOpStatus::SessionClosed,
            "Nenhuma sessão de emulação ativa.",
        );
    };
    if expected_session_id != 0 && session.session_id() != expected_session_id {
        return StateOpResult::new(
            session.session_id(),
            next_op_id(),
            StateOpStatus::SessionClosed,
            "Sessão alterada ou encerrada antes do save state.",
        );
    }
    let timeout = Duration::from_millis(if timeout_ms == 0 { 5000 } else { timeout_ms as u64 });
    session.save_state_sync(PathBuf::from(path), timeout)
}

pub fn load_state_confirmed(
    path: String,
    expected_session_id: u64,
    timeout_ms: u32,
) -> StateOpResult {
    let Some(session) = active_session() else {
        return StateOpResult::new(
            0,
            next_op_id(),
            StateOpStatus::SessionClosed,
            "Nenhuma sessão de emulação ativa.",
        );
    };
    if expected_session_id != 0 && session.session_id() != expected_session_id {
        return StateOpResult::new(
            session.session_id(),
            next_op_id(),
            StateOpStatus::SessionClosed,
            "Sessão alterada ou encerrada antes de carregar o save state.",
        );
    }
    let timeout = Duration::from_millis(if timeout_ms == 0 { 5000 } else { timeout_ms as u64 });
    session.load_state_sync(PathBuf::from(path), timeout)
}

pub fn latest_frame() -> Option<FrameBuffer> {
    let session = active_session()?;
    let fb = session.framebuffer();
    let read = fb.read().ok()?;
    Some(read.clone())
}

// --- RetroAchievements ---

pub fn ra_login_with_password(username: String, password: String) -> Result<String, String> {
    let info = retroachievements::login_with_password(&username, &password)?;
    serde_json::to_string(&info).map_err(|e| e.to_string())
}

pub fn ra_login_with_token(username: String, token: String) -> Result<String, String> {
    let info = retroachievements::login_with_token(&username, &token)?;
    serde_json::to_string(&info).map_err(|e| e.to_string())
}

pub fn ra_logout() {
    retroachievements::logout();
}

pub fn ra_get_user_info() -> Option<String> {
    let info = retroachievements::get_user_info()?;
    serde_json::to_string(&info).ok()
}

pub fn ra_set_hardcore(enabled: bool) {
    retroachievements::set_hardcore(enabled);
}

pub fn ra_get_game_summary() -> Option<String> {
    let summary = retroachievements::get_game_summary()?;
    serde_json::to_string(&summary).ok()
}

pub fn ra_poll_events() -> String {
    let events = retroachievements::poll_events();
    serde_json::to_string(&events).unwrap_or_else(|_| "[]".to_string())
}

pub fn ra_preview_game(system: String, rom_path: String) -> Result<String, String> {
    let cid = retroachievements::console_id_from_system(&system);
    if cid == 0 {
        return Err("Sistema sem suporte ao RetroAchievements".to_string());
    }
    let summary = retroachievements::load_game(cid, &rom_path)?;
    let json = serde_json::to_string(&summary).map_err(|e| e.to_string())?;
    if session_slot().lock().map(|g| g.is_none()).unwrap_or(true) {
        retroachievements::unload_game();
    }
    Ok(json)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::time::{SystemTime, UNIX_EPOCH};

    #[test]
    fn dolphin_diagnostic_requires_nonempty_system_assets() {
        let nanos = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let root = std::env::temp_dir().join(format!("ue_bridge_dolphin_{nanos}"));
        let sys = root.join("dolphin-emu/Sys");
        let gamecube = root.join("game.nkit.iso");
        let wii = root.join("wii.nkit.iso");
        fs::create_dir_all(sys.join("GC")).unwrap();
        let mut header = [0; 32];
        header[0x1c..].copy_from_slice(&[0xc2, 0x33, 0x9f, 0x3d]);
        fs::write(&gamecube, header).unwrap();
        header[0x1c..].fill(0);
        header[0x18..0x1c].copy_from_slice(&[0x5d, 0x1c, 0x9e, 0xa3]);
        fs::write(&wii, header).unwrap();
        fs::write(sys.join("GC/font_japanese.bin"), b"font").unwrap();
        fs::write(sys.join("GC/font_western.bin"), []).unwrap();
        fs::write(sys.join("codehandler.bin"), b"code").unwrap();

        let error = start_emulation(
            "dolphin_libretro.dll".to_owned(),
            gamecube.to_string_lossy().into_owned(),
            root.to_string_lossy().into_owned(),
            "unused".to_owned(),
        )
        .unwrap_err();
        assert!(error.contains("GC/font_western.bin"));
        assert!(error.contains("Dolphin.zip"));
        assert!(!error.contains("GC/font_japanese.bin"));
        assert!(check_dolphin_system_files(&wii, &root).is_ok());

        fs::write(sys.join("GC/font_western.bin"), b"font").unwrap();
        assert!(check_dolphin_system_files(&gamecube, &root).is_ok());
        fs::remove_dir_all(&root).unwrap();
    }

    #[test]
    fn export_saves_zip_archives_nested_files() {
        let nanos = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let root = std::env::temp_dir().join(format!("ue_bridge_zip_{nanos}"));
        let saves = root.join("saves");
        let sub = saves.join("gba");
        fs::create_dir_all(&sub).unwrap();
        fs::write(saves.join("game1.srm"), b"sram_data").unwrap();
        fs::write(sub.join("game2.sav"), b"sav_data").unwrap();

        let dest_zip = root.join("backup.zip");
        let count = export_saves_zip(
            saves.to_string_lossy().into_owned(),
            dest_zip.to_string_lossy().into_owned(),
        )
        .unwrap();
        assert_eq!(count, 2);

        let f = fs::File::open(&dest_zip).unwrap();
        let mut archive = zip::ZipArchive::new(f).unwrap();
        assert_eq!(archive.len(), 2);
        let mut names: Vec<String> = (0..archive.len())
            .map(|i| archive.by_index(i).unwrap().name().to_string())
            .collect();
        names.sort();
        assert_eq!(names, vec!["game1.srm", "gba/game2.sav"]);

        let _ = fs::remove_dir_all(&root);
    }

    #[test]
    fn save_and_load_state_without_active_session_return_session_closed() {
        assert_eq!(current_session_id(), 0);
        assert!(!can_save_state());

        let save_res = save_state_confirmed("slot1.state".to_string(), 0, 500);
        assert_eq!(save_res.status, StateOpStatus::SessionClosed);
        assert_eq!(save_res.session_id, 0);
        assert!(save_res.op_id > 0);

        let load_res = load_state_confirmed("slot1.state".to_string(), 99, 500);
        assert_eq!(load_res.status, StateOpStatus::SessionClosed);
        assert_eq!(load_res.session_id, 0);
        assert!(load_res.op_id > save_res.op_id);
    }

    #[test]
    fn sequential_start_stop_leaves_no_orphan_session() {
        stop_emulation();
        assert!(active_session().is_none());
        assert_eq!(current_session_id(), 0);

        for idx in 0..3 {
            let err = start_emulation(
                format!("nonexistent_core_{idx}.dll"),
                format!("nonexistent_rom_{idx}.bin"),
                ".".to_string(),
                ".".to_string(),
            );
            assert!(err.is_err());
            assert!(active_session().is_none());
            assert_eq!(current_session_id(), 0);

            stop_emulation();
            assert!(active_session().is_none());
            assert_eq!(current_session_id(), 0);
        }
    }
}
