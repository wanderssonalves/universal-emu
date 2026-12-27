//! Sessão de emulação em thread dedicada (60 FPS) com comandos lock-free e Save States.

use std::collections::HashMap;
use std::ffi::{c_uint, CString};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering};
use std::sync::{Arc, Mutex, RwLock};
use std::thread::{self, JoinHandle};
use std::time::{Duration, Instant};

use crossbeam_channel::{bounded, unbounded, Sender};
use libloading::Library;
use thiserror::Error;

use crate::audio::{set_fast_forward_multiplier, AudioRing};
use crate::callbacks::{
    audio_sample_batch_callback, audio_sample_callback, clear_all_rumble, clear_context,
    current_fps, environment_callback, get_memory_map_descriptors, input_poll_callback,
    input_state_callback, install_context, notify_hw_context_destroy, notify_hw_context_reset,
    set_audio_volume, set_switch_mode, set_system_av_info, swap_disc, tick_motion_and_touch,
    trigger_shake_or_touch, update_analog_axes, update_input_bitmask, video_refresh_callback,
    CallbackContext,
};
use crate::ffi_types::*;
use crate::rewind::{default_rewind_enabled, RewindBuffer, REWIND_CAPTURE_INTERVAL_FRAMES};
use crate::state_io::{read_state_validated, write_state_atomic, StateOpResult, StateOpStatus};
use crate::video::{FrameBuffer, PixelFormat};

static NEXT_SESSION_ID: AtomicU64 = AtomicU64::new(1);
static NEXT_OP_ID: AtomicU64 = AtomicU64::new(1);

// This exact Pac-Man Collection 40th Anniversary dump sets the unsupported
// high mapper bit 0x0800. ProSystem then treats a banked cart as linear.
// Retain SuperGame (0x02) and never edit the user's file or other carts.
fn normalize_prosystem_header(core: &Path, bytes: &mut [u8]) {
    use sha1::{Digest, Sha1};
    if core.file_stem().is_some_and(|s| s.eq_ignore_ascii_case("prosystem_libretro"))
        && bytes.len() == 128 + 131072
        && bytes[53..55] == [8, 2]
        && format!("{:x}", Sha1::digest(&*bytes)) == "3830154cd50c0355e55a13611377377fa6442972"
    {
        bytes[53] = 0;
    }
}

fn is_dolphin_core(path: &Path) -> bool {
    path.file_stem()
        .and_then(|name| name.to_str())
        .is_some_and(|name| {
            name.eq_ignore_ascii_case("dolphin_libretro")
                || name.eq_ignore_ascii_case("dolphin_libretro_android")
        })
}

fn dolphin_needs_nunchuk(rom_path: &Path) -> bool {
    use std::io::Read;

    let mut header = [0; 28];
    std::fs::File::open(rom_path)
        .and_then(|mut file| file.read_exact(&mut header))
        .is_ok()
        && header.starts_with(b"RMG")
        && header[0x18..] == [0x5d, 0x1c, 0x9e, 0xa3]
}

unsafe fn load_core_library(path: &Path) -> Result<Arc<Library>, libloading::Error> {
    #[cfg(target_os = "windows")]
    if is_dolphin_core(path) {
        use std::collections::HashMap;
        use std::sync::OnceLock;

        // Some Dolphin builds finish libretro teardown but hang in FreeLibrary.
        // Keep one reference per DLL and reuse its code across sessions.
        static DOLPHIN_LIBRARIES: OnceLock<Mutex<HashMap<PathBuf, Arc<Library>>>> = OnceLock::new();
        let mut libraries = DOLPHIN_LIBRARIES
            .get_or_init(Mutex::default)
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner());
        let key = path.canonicalize().unwrap_or_else(|_| path.to_owned());
        if let Some(library) = libraries.get(&key) {
            return Ok(Arc::clone(library));
        }
        let library = Arc::new(Library::new(path)?);
        libraries.insert(key, Arc::clone(&library));
        return Ok(library);
    }

    Library::new(path).map(Arc::new)
}

pub fn next_op_id() -> u64 {
    NEXT_OP_ID.fetch_add(1, Ordering::SeqCst)
}

/// Retorna `true` se o usuário está autenticado no RetroAchievements com modo Hardcore ativo.
pub fn is_ra_hardcore_active() -> bool {
    retroachievements::get_user_info().is_some_and(|u| u.hardcore)
}

/// Retorna `true` apenas para cores que realmente exigem BIOS/firmware obrigatória.
pub fn core_requires_mandatory_bios(core_id: &str) -> bool {
    let norm = core_id.trim().to_ascii_lowercase();
    let stem = norm
        .strip_prefix("lib")
        .unwrap_or(&norm)
        .strip_suffix("_libretro_android")
        .or_else(|| norm.strip_prefix("lib").unwrap_or(&norm).strip_suffix("_libretro"))
        .unwrap_or(norm.strip_prefix("lib").unwrap_or(&norm));
    matches!(
        stem,
        "mednafen_saturn"
            | "pcsx2"
            | "lrps2"
            | "ue_ps3"
            | "rpcs3"
            | "ue_vita"
            | "vita3k"
            | "ue_switch"
            | "ryujinx"
            | "ue_wiiu"
            | "cemu"
    )
}

/// Retorna `true` apenas para cores 2D leves (8-bit/16-bit) cujo estado pode ser
/// serializado periodicamente em tempo real sem causar engasgos no frame loop.
pub fn core_supports_realtime_rewind(core_id: &str) -> bool {
    let lower = core_id.trim().to_ascii_lowercase();
    let without_ext = lower
        .strip_suffix(".so")
        .or_else(|| lower.strip_suffix(".dll"))
        .or_else(|| lower.strip_suffix(".dylib"))
        .unwrap_or(&lower);
    let sanitized = crate::callbacks::sanitize_core_id(without_ext);
    let normalized = sanitized.strip_prefix("lib").unwrap_or(&sanitized);
    matches!(
        normalized,
        "fceumm"
            | "snes9x"
            | "gambatte"
            | "mgba"
            | "genesis_plus_gx"
            | "picodrive"
            | "stella"
            | "prosystem"
            | "mednafen_ngp"
            | "mednafen_vb"
    )
}

fn try_capture_rewind_frame<FSz, FSer>(
    rewind_supported: bool,
    rewind_serialize_supported: &mut Option<bool>,
    rewind_buf: &mut RewindBuffer,
    hardcore_active: bool,
    serialize_size: FSz,
    serialize: FSer,
) where
    FSz: FnOnce() -> usize,
    FSer: FnOnce(&mut [u8]) -> bool,
{
    if !rewind_supported
        || !rewind_buf.is_enabled()
        || *rewind_serialize_supported == Some(false)
    {
        return;
    }
    if hardcore_active {
        if !rewind_buf.is_empty() {
            rewind_buf.clear();
        }
        return;
    }
    let size = serialize_size();
    if size == 0 || size > crate::rewind::MAX_SNAPSHOT_BYTES {
        *rewind_serialize_supported = Some(false);
        rewind_buf.clear();
        return;
    }
    *rewind_serialize_supported = Some(true);
    if rewind_buf.can_capture_size(size) {
        let mut snap = vec![0u8; size];
        if serialize(&mut snap) {
            rewind_buf.push_with_hardcore_guard(snap, false);
        }
    }
}

fn format_game_load_error(
    core: &str,
    rom: &str,
    requires_bios: bool,
    reason: &Option<String>,
) -> String {
    if let Some(detail) = reason {
        if !detail.trim().is_empty() {
            return format!("O core '{core}' não conseguiu carregar '{rom}': {detail}");
        }
    }
    if requires_bios {
        format!(
            "O core '{core}' recusou carregar '{rom}'. Verifique se a BIOS/firmware obrigatória está instalada e se o arquivo da ROM está íntegro."
        )
    } else if core.to_ascii_lowercase().contains("citra")
        || core.to_ascii_lowercase().contains("azahar")
    {
        format!(
            "O core '{core}' recusou carregar '{rom}'. Verifique se a ROM de 3DS está descriptografada (.3ds/.cci) e não corrompida (não requer BIOS)."
        )
    } else {
        format!(
            "O core '{core}' recusou carregar '{rom}'. Verifique se o arquivo da ROM está íntegro e no formato suportado (se estiver em .zip, confirme que contém uma ROM válida)."
        )
    }
}

/// Se a ROM apontar para um arquivo `.zip`, extrai a primeira ROM válida para
/// `<save_dir>/.rom_cache/<hash>/<nome_interno>` (protegido contra Zip-Slip)
/// para que cores libretro no Android e Desktop recebam a ROM descompactada.
pub fn prepare_rom_for_core(
    core_id: &str,
    rom_path: &Path,
    save_dir: &Path,
) -> Result<PathBuf, HostError> {
    let is_zip = rom_path
        .extension()
        .and_then(|e| e.to_str())
        .is_some_and(|e| e.eq_ignore_ascii_case("zip"));
    if !is_zip {
        return Ok(rom_path.to_path_buf());
    }

    let rom_name = rom_path
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or("rom.zip")
        .to_string();

    let file = std::fs::File::open(rom_path)?;
    let meta = file.metadata()?;
    let mut archive = zip::ZipArchive::new(file).map_err(|e| HostError::GameLoadFailed {
        core: core_id.to_string(),
        rom: rom_name.clone(),
        requires_bios: false,
        reason: Some(format!("Arquivo .zip inválido ou corrompido ({e}).")),
    })?;

    const IGNORED_EXTS: &[&str] = &[
        "txt", "nfo", "md", "diz", "png", "jpg", "jpeg", "gif", "bmp", "pdf", "xml", "json",
        "html", "htm", "url", "srm", "sav", "state",
    ];
    const PREFERRED_ROM_EXTS: &[&str] = &[
        "gba", "gb", "gbc", "sfc", "smc", "swc", "fig", "nes", "fds", "nds", "dsi", "3ds", "cci",
        "cxi", "cia", "3dsx", "n64", "z64", "v64", "iso", "cso", "chd", "bin", "cue", "md", "gen",
        "smd", "sms", "gg", "a26", "a78", "ngp", "ngc", "vb", "vboy", "pce", "pbp",
    ];

    let mut preferred_idx: Option<(usize, String, u64)> = None;
    let mut fallback_idx: Option<(usize, String, u64)> = None;

    for idx in 0..archive.len() {
        let Ok(entry) = archive.by_index(idx) else {
            continue;
        };
        if entry.is_dir() {
            continue;
        }
        let Some(enclosed) = entry.enclosed_name() else {
            continue;
        };
        if enclosed
            .components()
            .any(|c| c.as_os_str().to_string_lossy().eq_ignore_ascii_case("__MACOSX"))
        {
            continue;
        }
        let Some(fname) = enclosed.file_name().and_then(|n| n.to_str()) else {
            continue;
        };
        if fname.starts_with('.') {
            continue;
        }
        let ext = enclosed
            .extension()
            .and_then(|e| e.to_str())
            .map(|e| e.to_ascii_lowercase())
            .unwrap_or_default();
        if IGNORED_EXTS.contains(&ext.as_str()) {
            continue;
        }
        let size = entry.size();
        if PREFERRED_ROM_EXTS.contains(&ext.as_str()) {
            if preferred_idx.is_none() {
                preferred_idx = Some((idx, fname.to_string(), size));
                break;
            }
        } else if fallback_idx.is_none() {
            fallback_idx = Some((idx, fname.to_string(), size));
        }
    }

    let Some((chosen_idx, inner_name, expected_size)) = preferred_idx.or(fallback_idx) else {
        return Err(HostError::GameLoadFailed {
            core: core_id.to_string(),
            rom: rom_name,
            requires_bios: false,
            reason: Some("O arquivo .zip não contém nenhuma ROM válida.".to_string()),
        });
    };

    // Chave de cache estável baseada no caminho + tamanho do .zip
    let mut hash: u64 = 0xcbf29ce484222325;
    for b in rom_path
        .to_string_lossy()
        .as_bytes()
        .iter()
        .chain(meta.len().to_le_bytes().iter())
    {
        hash ^= *b as u64;
        hash = hash.wrapping_mul(0x100000001b3);
    }

    let cache_dir = save_dir.join(".rom_cache").join(format!("{hash:016x}"));
    std::fs::create_dir_all(&cache_dir)?;
    let out_path = cache_dir.join(&inner_name);

    if let Ok(existing) = std::fs::metadata(&out_path) {
        if existing.is_file() && existing.len() == expected_size && expected_size > 0 {
            return Ok(out_path);
        }
    }

    let mut entry = archive.by_index(chosen_idx).map_err(|e| HostError::GameLoadFailed {
        core: core_id.to_string(),
        rom: rom_name.clone(),
        requires_bios: false,
        reason: Some(format!("Falha ao ler ROM dentro do .zip ({e}).")),
    })?;

    let tmp_path = cache_dir.join(format!(".{inner_name}.tmp"));
    {
        let mut out_file = std::fs::File::create(&tmp_path)?;
        std::io::copy(&mut entry, &mut out_file)?;
    }
    let _ = std::fs::remove_file(&out_path);
    std::fs::rename(&tmp_path, &out_path)?;
    Ok(out_path)
}

fn extract_thread_panic_message(payload: &(dyn std::any::Any + Send)) -> String {
    if let Some(s) = payload.downcast_ref::<&str>() {
        (*s).to_string()
    } else if let Some(s) = payload.downcast_ref::<String>() {
        s.clone()
    } else {
        "panic desconhecido".to_string()
    }
}

fn run_core_with_panic_guard<F>(
    core_name: &str,
    rom_name: &str,
    init_tx: &Sender<Result<(), HostError>>,
    f: F,
) where
    F: FnOnce() -> Result<(), HostError>,
{
    let outcome = std::panic::catch_unwind(std::panic::AssertUnwindSafe(f));
    match outcome {
        Ok(Ok(())) => {}
        Ok(Err(err)) => {
            let _ = init_tx.send(Err(err));
        }
        Err(panic_payload) => {
            let panic_msg = extract_thread_panic_message(panic_payload.as_ref());
            log::error!(
                "[session] Panic interno na thread de emulação (core='{core_name}', rom='{rom_name}'): {panic_msg}"
            );
            let req_bios = core_requires_mandatory_bios(core_name);
            let _ = init_tx.send(Err(HostError::GameLoadFailed {
                core: core_name.to_string(),
                rom: rom_name.to_string(),
                requires_bios: req_bios,
                reason: Some(format!("Panic interno na thread de emulação: {panic_msg}")),
            }));
        }
    }
}

#[derive(Debug, Error)]
pub enum HostError {
    #[error("Core não encontrado em: {0}")]
    CoreNotFound(PathBuf),
    #[error("ROM não encontrada em: {0}")]
    RomNotFound(PathBuf),
    #[error("Falha ao carregar biblioteca dinâmica: {0}")]
    LibraryLoad(String),
    #[error("Símbolo libretro ausente: {0}")]
    MissingSymbol(String),
    #[error("Versão da API libretro incompatível: esperada {expected}, obtida {actual}")]
    IncompatibleApi { expected: u32, actual: u32 },
    #[error("{}", format_game_load_error(core, rom, *requires_bios, reason))]
    GameLoadFailed {
        core: String,
        rom: String,
        requires_bios: bool,
        reason: Option<String>,
    },
    #[error("Falha ao inicializar contexto gráfico OpenGL/EGL para '{core}': {details}")]
    HwContextResetFailed { core: String, details: String },
    #[error("Erro de I/O: {0}")]
    Io(#[from] std::io::Error),
}

#[derive(Debug, Clone)]
pub enum EmuCommand {
    Pause,
    Resume,
    Reset,
    UpdateInput { port: usize, bitmask: u16 },
    UpdateAnalog {
        port: usize,
        lx: i16,
        ly: i16,
        rx: i16,
        ry: i16,
    },
    SetFastForward(f32),
    SetVolume(f32),
    SwapDisc(u32),
    SetSwitchMode {
        docked: bool,
        controller_profile: u32,
    },
    TriggerShakeOrTouch {
        shake: bool,
        touch: bool,
    },
    SaveState {
        op_id: u64,
        path: PathBuf,
        reply: Option<Sender<StateOpResult>>,
    },
    LoadState {
        op_id: u64,
        path: PathBuf,
        reply: Option<Sender<StateOpResult>>,
    },
    RewindStep {
        reply: Option<Sender<bool>>,
    },
    SetRewindEnabled(bool),
    CheatReset,
    CheatSet {
        index: u32,
        enabled: bool,
        code: String,
    },
    Stop,
}

#[derive(Debug, Clone)]
pub struct SessionConfig {
    pub core_path: PathBuf,
    pub rom_path: PathBuf,
    pub system_dir: PathBuf,
    pub save_dir: PathBuf,
    pub console_id: u32,
}

pub struct CoreSession {
    session_id: u64,
    cmd_tx: Sender<EmuCommand>,
    framebuffer: Arc<RwLock<FrameBuffer>>,
    can_save_state: Arc<AtomicBool>,
    pending_save_ops: Arc<AtomicUsize>,
    worker: Mutex<Option<JoinHandle<()>>>,
}

impl CoreSession {
    pub fn start(config: SessionConfig) -> Result<Self, HostError> {
        if !config.core_path.exists() {
            return Err(HostError::CoreNotFound(config.core_path));
        }
        if !config.rom_path.exists() {
            return Err(HostError::RomNotFound(config.rom_path));
        }

        let session_id = NEXT_SESSION_ID.fetch_add(1, Ordering::SeqCst);
        let (cmd_tx, cmd_rx) = unbounded::<EmuCommand>();
        let (init_tx, init_rx) = bounded::<Result<(), HostError>>(1);
        let framebuffer = Arc::new(RwLock::new(FrameBuffer::default()));
        let fb_clone = Arc::clone(&framebuffer);
        let can_save_state = Arc::new(AtomicBool::new(false));
        let can_save_clone = Arc::clone(&can_save_state);
        let pending_save_ops = Arc::new(AtomicUsize::new(0));
        let pending_clone = Arc::clone(&pending_save_ops);

        let core_name_for_err = config
            .core_path
            .file_stem()
            .and_then(|s| s.to_str())
            .map(crate::callbacks::sanitize_core_id)
            .unwrap_or_else(|| "core".to_string());
        let rom_name_for_err = config
            .rom_path
            .file_name()
            .and_then(|s| s.to_str())
            .unwrap_or("rom")
            .to_string();

        let core_name_for_thread = core_name_for_err.clone();
        let rom_name_for_thread = rom_name_for_err.clone();

        let worker = thread::Builder::new()
            .name("universal-emu-core".to_string())
            .spawn(move || {
                run_core_with_panic_guard(
                    &core_name_for_thread,
                    &rom_name_for_thread,
                    &init_tx,
                    || {
                        run_core_thread(
                            session_id,
                            config,
                            fb_clone,
                            can_save_clone,
                            pending_clone,
                            cmd_rx,
                            init_tx.clone(),
                        )
                    },
                );
                clear_all_rumble();
                crate::winmm_pad::stop_all_rumble();
                clear_context();
            })
            .map_err(HostError::Io)?;

        match init_rx.recv() {
            Ok(Ok(())) => Ok(Self {
                session_id,
                cmd_tx,
                framebuffer,
                can_save_state,
                pending_save_ops,
                worker: Mutex::new(Some(worker)),
            }),
            Ok(Err(e)) => {
                let _ = worker.join();
                Err(e)
            }
            Err(_) => {
                let _ = worker.join();
                Err(HostError::GameLoadFailed {
                    core: core_name_for_err.clone(),
                    rom: rom_name_for_err,
                    requires_bios: core_requires_mandatory_bios(&core_name_for_err),
                    reason: Some("A thread do emulador encerrou inesperadamente durante o boot.".to_string()),
                })
            }
        }
    }

    pub fn session_id(&self) -> u64 {
        self.session_id
    }

    pub fn can_save_state(&self) -> bool {
        self.can_save_state.load(Ordering::SeqCst)
    }

    pub fn send(&self, cmd: EmuCommand) {
        if matches!(cmd, EmuCommand::SaveState { .. }) {
            self.pending_save_ops.fetch_add(1, Ordering::SeqCst);
        }
        if self.cmd_tx.send(cmd).is_err() {
            // Se o canal fechou, evita travar o contador de pending_save_ops
            let _ = self.pending_save_ops.try_update(
                Ordering::SeqCst,
                Ordering::SeqCst,
                |v| Some(v.saturating_sub(1)),
            );
        }
    }

    pub fn save_state_sync(&self, path: PathBuf, timeout: Duration) -> StateOpResult {
        let op_id = next_op_id();
        let (reply_tx, reply_rx) = bounded::<StateOpResult>(1);
        self.pending_save_ops.fetch_add(1, Ordering::SeqCst);
        if self
            .cmd_tx
            .send(EmuCommand::SaveState {
                op_id,
                path,
                reply: Some(reply_tx),
            })
            .is_err()
        {
            let _ = self.pending_save_ops.try_update(
                Ordering::SeqCst,
                Ordering::SeqCst,
                |v| Some(v.saturating_sub(1)),
            );
            return StateOpResult::new(
                self.session_id,
                op_id,
                StateOpStatus::SessionClosed,
                "Sessão de emulação já encerrada.",
            );
        }
        match reply_rx.recv_timeout(timeout) {
            Ok(res) => res,
            Err(crossbeam_channel::RecvTimeoutError::Timeout) => StateOpResult::new(
                self.session_id,
                op_id,
                StateOpStatus::Timeout,
                "Tempo esgotado aguardando confirmação do save state.",
            ),
            Err(crossbeam_channel::RecvTimeoutError::Disconnected) => StateOpResult::new(
                self.session_id,
                op_id,
                StateOpStatus::SessionClosed,
                "Sessão encerrada antes de concluir o save state.",
            ),
        }
    }

    pub fn load_state_sync(&self, path: PathBuf, timeout: Duration) -> StateOpResult {
        let op_id = next_op_id();
        let (reply_tx, reply_rx) = bounded::<StateOpResult>(1);
        if self
            .cmd_tx
            .send(EmuCommand::LoadState {
                op_id,
                path,
                reply: Some(reply_tx),
            })
            .is_err()
        {
            return StateOpResult::new(
                self.session_id,
                op_id,
                StateOpStatus::SessionClosed,
                "Sessão de emulação já encerrada.",
            );
        }
        match reply_rx.recv_timeout(timeout) {
            Ok(res) => res,
            Err(crossbeam_channel::RecvTimeoutError::Timeout) => StateOpResult::new(
                self.session_id,
                op_id,
                StateOpStatus::Timeout,
                "Tempo esgotado aguardando carregamento do save state.",
            ),
            Err(crossbeam_channel::RecvTimeoutError::Disconnected) => StateOpResult::new(
                self.session_id,
                op_id,
                StateOpStatus::SessionClosed,
                "Sessão encerrada antes de concluir o carregamento do save state.",
            ),
        }
    }

    pub fn framebuffer(&self) -> Arc<RwLock<FrameBuffer>> {
        Arc::clone(&self.framebuffer)
    }

    pub fn rewind_step_sync(&self, timeout: Duration) -> bool {
        if is_ra_hardcore_active() {
            return false;
        }
        let (reply_tx, reply_rx) = bounded::<bool>(1);
        if self
            .cmd_tx
            .send(EmuCommand::RewindStep {
                reply: Some(reply_tx),
            })
            .is_err()
        {
            return false;
        }
        reply_rx.recv_timeout(timeout).unwrap_or(false)
    }

    fn wait_pending_saves(&self, max_wait: Duration) {
        let deadline = Instant::now() + max_wait;
        while self.pending_save_ops.load(Ordering::SeqCst) > 0 && Instant::now() < deadline {
            thread::sleep(Duration::from_millis(10));
        }
    }

    pub fn shutdown(&self) {
        self.wait_pending_saves(Duration::from_secs(5));
        let _ = self.cmd_tx.send(EmuCommand::Stop);
        if let Ok(mut guard) = self.worker.lock() {
            if let Some(handle) = guard.take() {
                let _ = handle.join();
            }
        }
    }

    pub fn stop(self) {
        self.shutdown();
    }
}

impl Drop for CoreSession {
    fn drop(&mut self) {
        self.shutdown();
    }
}

fn sram_path_for(save_dir: &Path, rom_path: &Path) -> PathBuf {
    let stem = rom_path
        .file_stem()
        .and_then(|s| s.to_str())
        .unwrap_or("game");
    save_dir.join(format!("{stem}.srm"))
}

fn execute_save_state<FSz, FSer>(
    session_id: u64,
    op_id: u64,
    path: &Path,
    serialize_size: FSz,
    serialize: FSer,
) -> StateOpResult
where
    FSz: FnOnce() -> usize,
    FSer: FnOnce(&mut [u8]) -> bool,
{
    let size = serialize_size();
    if size == 0 {
        return StateOpResult::new(
            session_id,
            op_id,
            StateOpStatus::Unsupported,
            "Este core não suporta Save States.",
        );
    }

    let mut buf = vec![0u8; size];
    if !serialize(&mut buf) {
        return StateOpResult::new(
            session_id,
            op_id,
            StateOpStatus::CoreFailed,
            "O core falhou ao serializar o estado atual.",
        );
    }

    match write_state_atomic(path, &buf, op_id) {
        Ok(()) => StateOpResult::new(session_id, op_id, StateOpStatus::Ok, "Save state salvo."),
        Err(err) => StateOpResult::new(session_id, op_id, err.status(), err.message()),
    }
}

fn execute_load_state<FUnset>(
    session_id: u64,
    op_id: u64,
    path: &Path,
    unserialize: FUnset,
) -> StateOpResult
where
    FUnset: FnOnce(&[u8]) -> bool,
{
    let state_bytes = match read_state_validated(path) {
        Ok(bytes) => bytes,
        Err(err) => return StateOpResult::new(session_id, op_id, err.status(), err.message()),
    };

    if !unserialize(&state_bytes) {
        return StateOpResult::new(
            session_id,
            op_id,
            StateOpStatus::IncompatibleState,
            "O core recusou carregar este save state (incompatível ou corrompido).",
        );
    }

    StateOpResult::new(session_id, op_id, StateOpStatus::Ok, "Save state carregado.")
}

fn run_core_thread(
    session_id: u64,
    config: SessionConfig,
    framebuffer: Arc<RwLock<FrameBuffer>>,
    can_save_state: Arc<AtomicBool>,
    pending_save_ops: Arc<AtomicUsize>,
    cmd_rx: crossbeam_channel::Receiver<EmuCommand>,
    init_tx: Sender<Result<(), HostError>>,
) -> Result<(), HostError> {
    unsafe {
        let lib = load_core_library(&config.core_path)
            .map_err(|e| HostError::LibraryLoad(e.to_string()))?;

        macro_rules! sym {
            ($name:literal, $ty:ty) => {
                *lib.get::<$ty>($name)
                    .map_err(|_| HostError::MissingSymbol(String::from_utf8_lossy($name).into()))?
            };
        }

        let retro_api_version = sym!(b"retro_api_version\0", RetroApiVersionFn);
        let retro_get_system_info = sym!(b"retro_get_system_info\0", RetroGetSystemInfoFn);
        let retro_get_system_av_info = sym!(b"retro_get_system_av_info\0", RetroGetSystemAvInfoFn);
        let retro_set_environment = sym!(b"retro_set_environment\0", RetroSetEnvironmentFn);
        let retro_set_video_refresh = sym!(b"retro_set_video_refresh\0", RetroSetVideoRefreshFn);
        let retro_set_audio_sample = sym!(b"retro_set_audio_sample\0", RetroSetAudioSampleFn);
        let retro_set_audio_sample_batch =
            sym!(b"retro_set_audio_sample_batch\0", RetroSetAudioSampleBatchFn);
        let retro_set_input_poll = sym!(b"retro_set_input_poll\0", RetroSetInputPollFn);
        let retro_set_input_state = sym!(b"retro_set_input_state\0", RetroSetInputStateFn);
        let retro_init = sym!(b"retro_init\0", RetroInitFn);
        let retro_deinit = sym!(b"retro_deinit\0", RetroDeinitFn);
        let retro_load_game = sym!(b"retro_load_game\0", RetroLoadGameFn);
        let retro_unload_game = sym!(b"retro_unload_game\0", RetroUnloadGameFn);
        let retro_run = sym!(b"retro_run\0", RetroRunFn);
        let retro_reset = sym!(b"retro_reset\0", RetroResetFn);
        let retro_serialize_size = sym!(b"retro_serialize_size\0", RetroSerializeSizeFn);
        let retro_serialize = sym!(b"retro_serialize\0", RetroSerializeFn);
        let retro_unserialize = sym!(b"retro_unserialize\0", RetroUnserializeFn);
        let retro_get_memory_data = sym!(b"retro_get_memory_data\0", RetroGetMemoryDataFn);
        let retro_get_memory_size = sym!(b"retro_get_memory_size\0", RetroGetMemorySizeFn);
        let retro_set_controller_port_device: Option<RetroSetControllerPortDeviceFn> = lib
            .get::<RetroSetControllerPortDeviceFn>(b"retro_set_controller_port_device\0")
            .ok()
            .map(|s| *s);
        let retro_cheat_reset: Option<RetroCheatResetFn> = lib
            .get::<RetroCheatResetFn>(b"retro_cheat_reset\0")
            .ok()
            .map(|s| *s);
        let retro_cheat_set: Option<RetroCheatSetFn> = lib
            .get::<RetroCheatSetFn>(b"retro_cheat_set\0")
            .ok()
            .map(|s| *s);

        let api_ver = retro_api_version();
        if api_ver != RETRO_API_VERSION {
            return Err(HostError::IncompatibleApi {
                expected: RETRO_API_VERSION,
                actual: api_ver,
            });
        }

        let sys_dir_c = CString::new(config.system_dir.to_string_lossy().as_ref())
            .unwrap_or_else(|_| c".".to_owned());
        let save_dir_c = CString::new(config.save_dir.to_string_lossy().as_ref())
            .unwrap_or_else(|_| c".".to_owned());

        // LRPS2 enumerates the files, but needs the frontend to select a basename.
        // Keep the CString alive until the core has finished deinitializing.
        let ps2_bios = config.core_path.file_stem()
            .and_then(|name| name.to_str())
            .filter(|name| matches!(name.to_ascii_lowercase().as_str(),
                "pcsx2_libretro" | "lrps2_libretro" | "pcsx2_libretro_android" | "lrps2_libretro_android"))
            .and_then(|_| core_manager::bios::diagnose_core_firmware("pcsx2", &config.system_dir)
                .found_files.into_iter().next())
            .and_then(|name| CString::new(name).ok());
        // Garante que system_dir e save_dir existam e sejam graváveis antes do boot do core
        let _ = std::fs::create_dir_all(&config.system_dir);
        let _ = std::fs::create_dir_all(&config.save_dir);

        let core_id = config
            .core_path
            .file_stem()
            .and_then(|s| s.to_str())
            .map(crate::callbacks::sanitize_core_id)
            .unwrap_or_default();
        let rom_display_name = config
            .rom_path
            .file_name()
            .and_then(|s| s.to_str())
            .unwrap_or("rom")
            .to_string();
        let effective_rom_path = prepare_rom_for_core(&core_id, &config.rom_path, &config.save_dir)?;

        install_context(CallbackContext {
            ps2_bios,
            pixel_format: PixelFormat::ZeroRgb1555,
            system_dir: sys_dir_c,
            save_dir: save_dir_c,
            framebuffer,
            audio: AudioRing::new(48_000.0),
            av_info: retro_system_av_info::default(),
            input_bitmasks: [0; 4],
            analog_axes: [[0; 4]; 4],
            disk_control: None,
            hw_render: None,
            gl_ctx: None,
            memory_map: Vec::new(),
            switch_docked: true,
            switch_controller_profile: 1,
            vars_dirty: false,
            shake_frames_remaining: 0,
            touch_frames_remaining: 0,
            touch_x: 0,
            touch_y: 0,
            core_id: core_id.clone(),
            var_value_cache: HashMap::new(),
        });

        // 1. Registrar os 5 callbacks obrigatórios antes de retro_init()
        retro_set_environment(environment_callback);
        retro_set_video_refresh(video_refresh_callback);
        retro_set_audio_sample(audio_sample_callback);
        retro_set_audio_sample_batch(audio_sample_batch_callback);
        retro_set_input_poll(input_poll_callback);
        retro_set_input_state(input_state_callback);

        // 2. Inicializar core
        retro_init();

        let mut sys_info = retro_system_info::default();
        retro_get_system_info(&mut sys_info);

        let rom_path_c = CString::new(effective_rom_path.to_string_lossy().as_ref())
            .unwrap_or_default();
        let rom_bytes = if sys_info.need_fullpath {
            None
        } else {
            let mut bytes = std::fs::read(&effective_rom_path)?;
            normalize_prosystem_header(&config.core_path, &mut bytes);
            Some(bytes)
        };

        let game_info = retro_game_info {
            path: rom_path_c.as_ptr(),
            data: rom_bytes
                .as_ref()
                .map(|b| b.as_ptr() as *const _)
                .unwrap_or(std::ptr::null()),
            size: rom_bytes.as_ref().map(|b| b.len()).unwrap_or(0),
            meta: std::ptr::null(),
        };

        if !retro_load_game(&game_info) {
            retro_deinit();
            return Err(HostError::GameLoadFailed {
                core: core_id.clone(),
                rom: rom_display_name,
                requires_bios: core_requires_mandatory_bios(&core_id),
                reason: None,
            });
        }

        // Conecta explicitamente o controle padrão (RETRO_DEVICE_JOYPAD) nas 4 portas.
        // Cores como PS1, N64, Wii U, PS3 e Vita exigem esta chamada para aceitar inputs.
        if let Some(set_port_device) = retro_set_controller_port_device {
            // Dolphin maps a plain joypad to a Wii Remote without attachments.
            // Super Mario Galaxy needs the Nunchuk for movement.
            let player_one = if is_dolphin_core(&config.core_path)
                && dolphin_needs_nunchuk(&effective_rom_path)
            {
                (3 << 8) | RETRO_DEVICE_JOYPAD
            } else {
                RETRO_DEVICE_JOYPAD
            };
            set_port_device(0, player_one);
            for port in 1..4u32 {
                set_port_device(port, RETRO_DEVICE_JOYPAD);
            }
        }

        let mut av_info = retro_system_av_info::default();
        retro_get_system_av_info(&mut av_info);
        set_system_av_info(av_info);
        if let Err(details) = notify_hw_context_reset() {
            retro_unload_game();
            retro_deinit();
            return Err(HostError::HwContextResetFailed {
                core: core_id,
                details,
            });
        }

        // Carregar SRAM existente (.srm)
        let sram_path = sram_path_for(&config.save_dir, &config.rom_path);
        let sram_size = retro_get_memory_size(RETRO_MEMORY_SAVE_RAM);
        let sram_ptr = retro_get_memory_data(RETRO_MEMORY_SAVE_RAM);
        if !sram_ptr.is_null() && sram_size > 0 && sram_path.exists() {
            if let Ok(saved) = std::fs::read(&sram_path) {
                let len = saved.len().min(sram_size);
                std::ptr::copy_nonoverlapping(saved.as_ptr(), sram_ptr as *mut u8, len);
            }
        }

        // Inicializa regiões de memória para RetroAchievements e carrega o jogo se autenticado
        init_ra_for_session(
            retro_get_memory_data,
            retro_get_memory_size,
            config.console_id,
            &config.rom_path,
        );

        // Consulta suporte a Save States após carregar a ROM.
        // No Android, cores 3DS (citra/azahar) pulam o probe automático durante o boot
        // para nunca bloquear/deadlockar no estado da thread EGL antes do loop de frames.
        #[cfg(target_os = "android")]
        let supports_states = if core_id.contains("citra") || core_id.contains("azahar") {
            false
        } else {
            retro_serialize_size() > 0
        };
        #[cfg(not(target_os = "android"))]
        let supports_states = retro_serialize_size() > 0;
        can_save_state.store(supports_states, Ordering::SeqCst);

        let _ = init_tx.send(Ok(()));

        // 3. Loop principal de 60 FPS (com suporte automático a controles físicos USB/Bluetooth via thread dedicada)
        let mut keyboard_bitmasks = [0u16; 4];
        let mut virtual_analog = [[0i16; 4]; 4];
        let mut paused = false;
        let mut fast_forward = 1.0f32;
        clear_all_rumble();
        crate::winmm_pad::stop_all_rumble();
        set_fast_forward_multiplier(1.0);
        let rewind_supported = core_supports_realtime_rewind(&core_id);
        let mut rewind_serialize_supported: Option<bool> = None;
        let mut rewind_buf = RewindBuffer::new();
        rewind_buf.set_enabled(rewind_supported && default_rewind_enabled());
        let mut frame_counter: u64 = 0;
        let mut running = true;

        #[cfg(target_os = "windows")]
        let _timer_guard = WinTimerGuard::new(1);

        while running {
            let frame_start = Instant::now();

            while let Ok(cmd) = cmd_rx.try_recv() {
                match cmd {
                    EmuCommand::Pause => {
                        paused = true;
                        clear_all_rumble();
                        crate::winmm_pad::stop_all_rumble();
                    }
                    EmuCommand::Resume => paused = false,
                    EmuCommand::Reset => {
                        clear_all_rumble();
                        crate::winmm_pad::stop_all_rumble();
                        retro_reset();
                        retroachievements::reset();
                        rewind_buf.clear();
                    }
                    EmuCommand::UpdateInput { port, bitmask } => {
                        if port < 4 {
                            keyboard_bitmasks[port] = bitmask;
                        }
                        update_input_bitmask(port, bitmask);
                    }
                    EmuCommand::UpdateAnalog {
                        port,
                        lx,
                        ly,
                        rx,
                        ry,
                    } => {
                        if port < 4 {
                            virtual_analog[port] = [lx, ly, rx, ry];
                        }
                        update_analog_axes(
                            port,
                            lx as f32 / 32767.0,
                            ly as f32 / 32767.0,
                            rx as f32 / 32767.0,
                            ry as f32 / 32767.0,
                        );
                    }
                    EmuCommand::SetFastForward(mult) => {
                        fast_forward = mult.clamp(0.5, 8.0);
                        set_fast_forward_multiplier(fast_forward);
                    }
                    EmuCommand::SetVolume(vol) => set_audio_volume(vol),
                    EmuCommand::SwapDisc(index) => {
                        let _ = swap_disc(index);
                    }
                    EmuCommand::SaveState { op_id, path, reply } => {
                        let res = execute_save_state(
                            session_id,
                            op_id,
                            &path,
                            || retro_serialize_size(),
                            |buf| retro_serialize(buf.as_mut_ptr() as *mut _, buf.len()),
                        );
                        can_save_state.store(
                            res.status != StateOpStatus::Unsupported,
                            Ordering::SeqCst,
                        );
                        let _ = pending_save_ops.try_update(
                            Ordering::SeqCst,
                            Ordering::SeqCst,
                            |v| Some(v.saturating_sub(1)),
                        );
                        if let Some(tx) = reply {
                            let _ = tx.send(res);
                        }
                    }
                    EmuCommand::LoadState { op_id, path, reply } => {
                        let res = execute_load_state(session_id, op_id, &path, |bytes| {
                            retro_unserialize(bytes.as_ptr() as *const _, bytes.len())
                        });
                        if let Some(tx) = reply {
                            let _ = tx.send(res);
                        }
                    }
                    EmuCommand::SetSwitchMode {
                        docked,
                        controller_profile,
                    } => {
                        set_switch_mode(docked, controller_profile);
                        if let Some(set_port_device) = retro_set_controller_port_device {
                            let dev = ((controller_profile.min(4)) << 8) | RETRO_DEVICE_JOYPAD;
                            set_port_device(0, dev);
                        }
                    }
                    EmuCommand::TriggerShakeOrTouch { shake, touch } => {
                        trigger_shake_or_touch(shake, touch);
                    }
                    EmuCommand::RewindStep { reply } => {
                        let ok = if !rewind_supported || is_ra_hardcore_active() {
                            false
                        } else if let Some(snapshot) = rewind_buf.pop() {
                            retro_unserialize(snapshot.as_ptr() as *const _, snapshot.len())
                        } else {
                            false
                        };
                        if let Some(tx) = reply {
                            let _ = tx.send(ok);
                        }
                    }
                    EmuCommand::SetRewindEnabled(enabled) => {
                        rewind_buf.set_enabled(rewind_supported && enabled);
                    }
                    EmuCommand::CheatReset => {
                        if let Some(cheat_reset) = retro_cheat_reset {
                            cheat_reset();
                        }
                    }
                    EmuCommand::CheatSet {
                        index,
                        enabled,
                        code,
                    } => {
                        if enabled && is_ra_hardcore_active() {
                            log::warn!(
                                "[libretro_host] Cheat bloqueado na thread do core: RetroAchievements Hardcore ativo"
                            );
                        } else if let Some(cheat_set) = retro_cheat_set {
                            if let Ok(code_c) = CString::new(code) {
                                cheat_set(index as c_uint, enabled, code_c.as_ptr());
                            }
                        }
                    }
                    EmuCommand::Stop => running = false,
                }
            }

            if !running {
                // Drena quaisquer SaveStates pendentes na fila antes de encerrar;
                // LoadStates pendentes recebem SessionClosed.
                while let Ok(cmd) = cmd_rx.try_recv() {
                    match cmd {
                        EmuCommand::SaveState { op_id, path, reply } => {
                            let res = execute_save_state(
                                session_id,
                                op_id,
                                &path,
                                || retro_serialize_size(),
                                |buf| retro_serialize(buf.as_mut_ptr() as *mut _, buf.len()),
                            );
                            let _ = pending_save_ops.try_update(
                                Ordering::SeqCst,
                                Ordering::SeqCst,
                                |v| Some(v.saturating_sub(1)),
                            );
                            if let Some(tx) = reply {
                                let _ = tx.send(res);
                            }
                        }
                        EmuCommand::LoadState {
                            op_id,
                            reply: Some(tx),
                            ..
                        } => {
                            let _ = tx.send(StateOpResult::new(
                                session_id,
                                op_id,
                                StateOpStatus::SessionClosed,
                                "Sessão encerrada antes de carregar o save state.",
                            ));
                        }
                        EmuCommand::RewindStep { reply: Some(tx) } => {
                            let _ = tx.send(false);
                        }
                        _ => {}
                    }
                }
                break;
            }

            if paused {
                retroachievements::idle();
                thread::sleep(Duration::from_millis(16));
                continue;
            }

            // Combina input do teclado/touch com gamepads físicos (XInput + gilrs + WinMM + HID)
            let ports = if crate::PROBE.get().is_some() {
                Default::default()
            } else {
                crate::winmm_pad::poll_all_ports()
            };
            for port in 0..4 {
                let p = ports[port];
                let kb = keyboard_bitmasks[port];
                update_input_bitmask(port, kb | p.bitmask);

                // Se não há movimento no analógico esquerdo físico, usa o analógico virtual
                // (touch/FFI) ou espelha o D-Pad do teclado para o analógico esquerdo.
                let va = virtual_analog[port];
                let (mut lx, mut ly) = (p.lx, p.ly);
                if lx.abs() < 0.05 && ly.abs() < 0.05 {
                    if va[0] != 0 || va[1] != 0 {
                        lx = va[0] as f32 / 32767.0;
                        ly = va[1] as f32 / 32767.0;
                    } else {
                        if (kb & (1 << RETRO_DEVICE_ID_JOYPAD_LEFT)) != 0 {
                            lx -= 1.0;
                        }
                        if (kb & (1 << RETRO_DEVICE_ID_JOYPAD_RIGHT)) != 0 {
                            lx += 1.0;
                        }
                        if (kb & (1 << RETRO_DEVICE_ID_JOYPAD_UP)) != 0 {
                            ly -= 1.0;
                        }
                        if (kb & (1 << RETRO_DEVICE_ID_JOYPAD_DOWN)) != 0 {
                            ly += 1.0;
                        }
                    }
                }
                let (mut rx, mut ry) = (p.rx, p.ry);
                if rx.abs() < 0.05 && ry.abs() < 0.05 && (va[2] != 0 || va[3] != 0) {
                    rx = va[2] as f32 / 32767.0;
                    ry = va[3] as f32 / 32767.0;
                }
                update_analog_axes(port, lx, ly, rx, ry);
            }

            retro_run();
            tick_motion_and_touch();
            retroachievements::do_frame();

            frame_counter = frame_counter.wrapping_add(1);
            if rewind_supported
                && frame_counter.is_multiple_of(REWIND_CAPTURE_INTERVAL_FRAMES)
                && rewind_buf.is_enabled()
            {
                try_capture_rewind_frame(
                    rewind_supported,
                    &mut rewind_serialize_supported,
                    &mut rewind_buf,
                    is_ra_hardcore_active(),
                    || retro_serialize_size(),
                    |snap| retro_serialize(snap.as_mut_ptr() as *mut _, snap.len()),
                );
            }

            let target_fps = (current_fps() * fast_forward as f64).max(1.0);
            let frame_duration = Duration::from_secs_f64(1.0 / target_fps);
            let elapsed = frame_start.elapsed();
            if elapsed < frame_duration {
                #[cfg(target_os = "android")]
                {
                    // No Android, evita spin_loop ativo para não travar um núcleo Big ARM em 100%
                    // e provocar thermal throttling.
                    thread::sleep(frame_duration - elapsed);
                }
                #[cfg(not(target_os = "android"))]
                {
                    let remaining = frame_duration - elapsed;
                    if remaining > Duration::from_millis(2) {
                        thread::sleep(remaining - Duration::from_millis(2));
                    }
                    while frame_start.elapsed() < frame_duration {
                        std::hint::spin_loop();
                    }
                }
            }
            // Quando elapsed >= frame_duration (frame atrasou), não dorme nem acumula dívida de tempo:
            // a próxima iteração reinicia frame_start = Instant::now() limpo.
        }

        // Persistir SRAM ao encerrar
        let sram_size = retro_get_memory_size(RETRO_MEMORY_SAVE_RAM);
        let sram_ptr = retro_get_memory_data(RETRO_MEMORY_SAVE_RAM);
        if !sram_ptr.is_null() && sram_size > 0 {
            let _ = std::fs::create_dir_all(&config.save_dir);
            let slice = std::slice::from_raw_parts(sram_ptr as *const u8, sram_size);
            let _ = std::fs::write(&sram_path, slice);
        }

        clear_all_rumble();
        crate::winmm_pad::stop_all_rumble();
        set_fast_forward_multiplier(1.0);
        retroachievements::unload_game();
        clear_ra_memory_fns();
        notify_hw_context_destroy();
        retro_unload_game();
        retro_deinit();
        if let Some(probe) = crate::PROBE.get() {
            probe.deinitialized();
        }
    }

    Ok(())
}

#[cfg(target_os = "windows")]
struct WinTimerGuard(u32);

#[cfg(target_os = "windows")]
impl WinTimerGuard {
    fn new(ms: u32) -> Self {
        #[link(name = "winmm")]
        extern "system" {
            fn timeBeginPeriod(uPeriod: u32) -> u32;
        }
        unsafe { timeBeginPeriod(ms) };
        Self(ms)
    }
}

#[cfg(target_os = "windows")]
impl Drop for WinTimerGuard {
    fn drop(&mut self) {
        #[link(name = "winmm")]
        extern "system" {
            fn timeEndPeriod(uPeriod: u32) -> u32;
        }
        unsafe { timeEndPeriod(self.0) };
    }
}

static RA_GET_MEM_DATA: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);
static RA_GET_MEM_SIZE: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);

fn clear_ra_memory_fns() {
    use std::sync::atomic::Ordering;
    RA_GET_MEM_DATA.store(0, Ordering::SeqCst);
    RA_GET_MEM_SIZE.store(0, Ordering::SeqCst);
}

unsafe extern "C" fn ra_get_core_memory_info(
    id: u32,
    info: *mut retroachievements::rc_libretro_core_memory_info_t,
) {
    use std::sync::atomic::Ordering;
    if info.is_null() {
        return;
    }
    let data_addr = RA_GET_MEM_DATA.load(Ordering::SeqCst);
    let size_addr = RA_GET_MEM_SIZE.load(Ordering::SeqCst);
    if data_addr == 0 || size_addr == 0 {
        (*info).data = std::ptr::null_mut();
        (*info).size = 0;
        return;
    }
    let get_data: RetroGetMemoryDataFn = std::mem::transmute(data_addr);
    let get_size: RetroGetMemorySizeFn = std::mem::transmute(size_addr);
    (*info).data = get_data(id) as *mut u8;
    (*info).size = get_size(id);
}

unsafe fn init_ra_for_session(
    get_data: RetroGetMemoryDataFn,
    get_size: RetroGetMemorySizeFn,
    console_id: u32,
    rom_path: &Path,
) {
    use std::sync::atomic::Ordering;
    RA_GET_MEM_DATA.store(get_data as usize, Ordering::SeqCst);
    RA_GET_MEM_SIZE.store(get_size as usize, Ordering::SeqCst);

    let descriptors = get_memory_map_descriptors();
    let ffi_descs: Vec<retroachievements::retro_memory_descriptor_ffi> = descriptors
        .iter()
        .map(|d| retroachievements::retro_memory_descriptor_ffi {
            flags: d.flags,
            ptr: d.ptr,
            offset: d.offset,
            start: d.start,
            select: d.select,
            disconnect: d.disconnect,
            len: d.len,
            addrspace: d.addrspace,
        })
        .collect();
    let mmap = retroachievements::retro_memory_map_ffi {
        descriptors: if ffi_descs.is_empty() {
            std::ptr::null()
        } else {
            ffi_descs.as_ptr()
        },
        num_descriptors: ffi_descs.len() as u32,
    };
    let mmap_ptr = if ffi_descs.is_empty() {
        std::ptr::null()
    } else {
        &mmap as *const _
    };
    retroachievements::init_libretro_memory(mmap_ptr, Some(ra_get_core_memory_info), console_id);

    if console_id != 0 && retroachievements::get_user_info().is_some() {
        let rom_str = rom_path.to_string_lossy().into_owned();
        thread::spawn(move || {
            if let Err(err) = retroachievements::load_game(console_id, &rom_str) {
                log::warn!("[retroachievements] Falha ao carregar jogo: {}", err);
            }
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::time::{SystemTime, UNIX_EPOCH};

    fn test_temp_dir(name: &str) -> PathBuf {
        let nanos = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        std::env::temp_dir().join(format!("ue_sess_{name}_{nanos}"))
    }

    #[test]
    fn unrelated_a78_mapper_is_never_rewritten() {
        let mut bytes = vec![0; 128 + 131072];
        bytes[53..55].copy_from_slice(&[8, 2]);
        let original = bytes.clone();
        normalize_prosystem_header(Path::new("prosystem_libretro.dll"), &mut bytes);
        assert_eq!(bytes, original);
        normalize_prosystem_header(Path::new("prosystem_libretro.dll"), &mut []);
    }

    #[test]
    fn dolphin_uses_nunchuk_for_galaxy_wii_disc() {
        let dir = test_temp_dir("dolphin_nunchuk");
        fs::create_dir_all(&dir).unwrap();
        let rom = dir.join("game.nkit.iso");
        let mut header = [0; 28];
        header[..6].copy_from_slice(b"RMGE01");
        header[0x18..].copy_from_slice(&[0x5d, 0x1c, 0x9e, 0xa3]);
        fs::write(&rom, header).unwrap();
        assert!(dolphin_needs_nunchuk(&rom));

        header[..6].copy_from_slice(b"RMCE01");
        fs::write(&rom, header).unwrap();
        assert!(!dolphin_needs_nunchuk(&rom));
        fs::remove_dir_all(&dir).unwrap();
    }

    #[test]
    fn save_state_unsupported_core_returns_unsupported() {
        let dir = test_temp_dir("unsupported");
        let path = dir.join("slot1.state");
        let res = execute_save_state(42, 7, &path, || 0, |_| unreachable!());
        assert_eq!(res.session_id, 42);
        assert_eq!(res.op_id, 7);
        assert_eq!(res.status, StateOpStatus::Unsupported);
        assert!(!path.exists());
    }

    #[test]
    fn save_state_core_failure_returns_core_failed() {
        let dir = test_temp_dir("core_fail");
        let path = dir.join("slot1.state");
        let res = execute_save_state(10, 11, &path, || 128, |_| false);
        assert_eq!(res.status, StateOpStatus::CoreFailed);
        assert!(!path.exists());
    }

    #[test]
    fn save_and_load_state_roundtrip_and_incompatible_rejection() {
        let dir = test_temp_dir("roundtrip");
        let path = dir.join("slot1.state");
        let payload = b"emulator-state-bytes-v1";

        let save_res = execute_save_state(5, 100, &path, || payload.len(), |buf| {
            buf.copy_from_slice(payload);
            true
        });
        assert_eq!(save_res.status, StateOpStatus::Ok);
        assert_eq!(save_res.session_id, 5);
        assert_eq!(save_res.op_id, 100);

        let mut loaded = Vec::new();
        let load_ok = execute_load_state(5, 101, &path, |bytes| {
            loaded.extend_from_slice(bytes);
            true
        });
        assert_eq!(load_ok.status, StateOpStatus::Ok);
        assert_eq!(loaded, payload);

        let load_reject = execute_load_state(5, 102, &path, |_| false);
        assert_eq!(load_reject.status, StateOpStatus::IncompatibleState);

        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn non_bios_cores_never_blame_bios_and_hw_reset_reports_egl() {
        assert!(!core_requires_mandatory_bios("mgba"));
        assert!(!core_requires_mandatory_bios("libmgba_libretro_android"));
        assert!(!core_requires_mandatory_bios("citra"));
        assert!(!core_requires_mandatory_bios("snes9x"));
        assert!(core_requires_mandatory_bios("pcsx2"));
        assert!(core_requires_mandatory_bios("mednafen_saturn"));

        let gba_err = HostError::GameLoadFailed {
            core: "mgba".to_string(),
            rom: "emerald.gba".to_string(),
            requires_bios: core_requires_mandatory_bios("mgba"),
            reason: None,
        }
        .to_string();
        assert!(!gba_err.to_ascii_lowercase().contains("bios"));

        let citra_err = HostError::GameLoadFailed {
            core: "citra".to_string(),
            rom: "game.3ds".to_string(),
            requires_bios: core_requires_mandatory_bios("citra"),
            reason: None,
        }
        .to_string();
        assert!(citra_err.contains("descriptografada"));

        let hw_err = HostError::HwContextResetFailed {
            core: "citra".to_string(),
            details: "EGL_BAD_MATCH".to_string(),
        }
        .to_string();
        assert!(hw_err.contains("OpenGL/EGL"));
        assert!(!hw_err.to_ascii_lowercase().contains("bios"));
    }

    #[test]
    fn prepare_rom_for_core_extracts_gba_from_zip() {
        use std::io::Write;
        let dir = test_temp_dir("zip_rom");
        fs::create_dir_all(&dir).unwrap();
        let zip_path = dir.join("pokemon_emerald.zip");
        {
            let f = fs::File::create(&zip_path).unwrap();
            let mut z = zip::ZipWriter::new(f);
            let opts = zip::write::SimpleFileOptions::default();
            z.start_file("readme.txt", opts).unwrap();
            z.write_all(b"info").unwrap();
            z.start_file("folder/emerald.gba", opts).unwrap();
            z.write_all(b"GBA_ROM_DATA_1234").unwrap();
            z.finish().unwrap();
        }

        let extracted = prepare_rom_for_core("mgba", &zip_path, &dir).unwrap();
        assert_eq!(
            extracted.file_name().and_then(|n| n.to_str()),
            Some("emerald.gba")
        );
        assert_eq!(fs::read(&extracted).unwrap(), b"GBA_ROM_DATA_1234");
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn session_startup_panic_reports_readable_error_without_hanging() {
        let (init_tx, init_rx) = bounded::<Result<(), HostError>>(1);
        let handle = thread::spawn(move || {
            run_core_with_panic_guard("mgba", "emerald.gba", &init_tx, || {
                panic!("ndk-context not initialized");
            });
        });

        let result = init_rx
            .recv_timeout(Duration::from_secs(2))
            .expect("init_rx must receive panic error without hanging");
        handle.join().expect("worker thread must not unwind past guard");

        let err_msg = result.expect_err("expected HostError on panic").to_string();
        assert!(
            err_msg.contains("Panic interno na thread de emulação: ndk-context not initialized"),
            "unexpected error message: {err_msg}"
        );
        assert!(!err_msg.to_ascii_lowercase().contains("bios"));
    }

    #[test]
    fn core_supports_realtime_rewind_whitelists_only_lightweight_2d_cores() {
        let supported_2d = [
            "mgba",
            "libmgba_libretro_android",
            "snes9x",
            "fceumm",
            "gambatte",
            "genesis_plus_gx",
            "picodrive",
            "stella",
            "prosystem",
            "mednafen_ngp",
            "mednafen_vb",
        ];
        for core in supported_2d {
            assert!(
                core_supports_realtime_rewind(core),
                "expected realtime rewind enabled for 2D core '{core}'"
            );
        }

        let unsupported_heavy = [
            "melonds",
            "citra",
            "libcitra_libretro_android",
            "azahar",
            "libazahar_libretro_android",
            "ppsspp",
            "mupen64plus_next",
            "mupen64plus_next_gles3",
            "libmupen64plus_next_gles3_libretro_android",
            "pcsx_rearmed",
            "mednafen_saturn",
            "flycast",
            "dolphin",
            "pcsx2",
            "lrps2",
            "play",
        ];
        for core in unsupported_heavy {
            assert!(
                !core_supports_realtime_rewind(core),
                "expected realtime rewind disabled for heavy/3D core '{core}'"
            );
        }
    }

    #[test]
    fn rewind_capture_skips_heavy_cores_and_caches_unsupported_serialize_size() {
        // 1) Quando !core_supports_realtime_rewind, nunca invoca retro_serialize_size / retro_serialize,
        // mesmo que rewind_buf.is_enabled() seja true.
        let mut buf = RewindBuffer::new();
        buf.set_enabled(true);
        let mut serialize_supported = None;
        try_capture_rewind_frame(
            core_supports_realtime_rewind("libcitra_libretro_android"),
            &mut serialize_supported,
            &mut buf,
            false,
            || panic!("retro_serialize_size must never be called for unsupported 3D cores"),
            |_| panic!("retro_serialize must never be called for unsupported 3D cores"),
        );
        assert_eq!(serialize_supported, None);
        assert!(buf.is_empty());

        // 2) Em core 2D elegível, se retro_serialize_size() retornar 0 na primeira checagem,
        // cacheia Some(false) e nunca repete a chamada nos frames seguintes.
        let mut size_calls = 0usize;
        try_capture_rewind_frame(
            core_supports_realtime_rewind("mgba"),
            &mut serialize_supported,
            &mut buf,
            false,
            || {
                size_calls += 1;
                0
            },
            |_| panic!("retro_serialize must not be called when size == 0"),
        );
        assert_eq!(size_calls, 1);
        assert_eq!(serialize_supported, Some(false));
        try_capture_rewind_frame(
            true,
            &mut serialize_supported,
            &mut buf,
            false,
            || panic!("retro_serialize_size must not be called after caching Some(false)"),
            |_| unreachable!(),
        );

        // 3) Se retro_serialize_size() exceder MAX_SNAPSHOT_BYTES, também cacheia Some(false).
        let mut oversize_supported = None;
        let mut oversize_calls = 0usize;
        try_capture_rewind_frame(
            true,
            &mut oversize_supported,
            &mut buf,
            false,
            || {
                oversize_calls += 1;
                crate::rewind::MAX_SNAPSHOT_BYTES + 1
            },
            |_| panic!("retro_serialize must not be called when size > MAX_SNAPSHOT_BYTES"),
        );
        assert_eq!(oversize_calls, 1);
        assert_eq!(oversize_supported, Some(false));
        try_capture_rewind_frame(
            true,
            &mut oversize_supported,
            &mut buf,
            false,
            || panic!("retro_serialize_size must not be repeated for oversized game"),
            |_| unreachable!(),
        );

        // 4) Em core 2D elegível com tamanho válido, cacheia Some(true) e captura snapshot.
        let mut ok_supported = None;
        try_capture_rewind_frame(
            true,
            &mut ok_supported,
            &mut buf,
            false,
            || 64,
            |dst| {
                dst.fill(0x5A);
                true
            },
        );
        assert_eq!(ok_supported, Some(true));
        assert_eq!(buf.len(), 1);
    }
}
