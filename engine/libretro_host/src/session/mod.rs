//! Sessão de emulação em thread dedicada (60 FPS) com comandos lock-free e Save States.

pub mod rom_prep;
pub mod thread_perf;
pub mod worker_loop;

#[cfg(test)]
mod tests;

use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, AtomicU64, AtomicUsize, Ordering};
use std::sync::{Arc, Mutex, RwLock};
use std::thread::{self, JoinHandle};
use std::time::{Duration, Instant};

use crossbeam_channel::{bounded, unbounded, Sender};
use thiserror::Error;

use crate::callbacks::{clear_all_rumble, clear_context};
use crate::state_io::{StateOpResult, StateOpStatus};
use crate::video::FrameBuffer;

pub use rom_prep::{
    core_requires_mandatory_bios, core_supports_realtime_rewind, prepare_rom_for_core,
};
pub use worker_loop::{
    auto_frameskip_mode, last_frame_time_us, readback_skip_total, reset_perf_counters,
    set_auto_frameskip_mode,
};

static NEXT_SESSION_ID: AtomicU64 = AtomicU64::new(1);
static NEXT_OP_ID: AtomicU64 = AtomicU64::new(1);

pub fn next_op_id() -> u64 {
    NEXT_OP_ID.fetch_add(1, Ordering::SeqCst)
}

/// Retorna `true` se o usuário está autenticado no RetroAchievements com modo Hardcore ativo.
pub fn is_ra_hardcore_active() -> bool {
    retroachievements::is_active()
        && retroachievements::get_user_info().is_some_and(|u| u.hardcore)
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

fn extract_thread_panic_message(payload: &(dyn std::any::Any + Send)) -> String {
    if let Some(s) = payload.downcast_ref::<&str>() {
        (*s).to_string()
    } else if let Some(s) = payload.downcast_ref::<String>() {
        s.clone()
    } else {
        "panic desconhecido".to_string()
    }
}

pub(super) fn run_core_with_panic_guard<F>(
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
                thread_perf::apply_emulation_thread_perf();
                run_core_with_panic_guard(
                    &core_name_for_thread,
                    &rom_name_for_thread,
                    &init_tx,
                    || {
                        worker_loop::run_core_thread(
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
                    reason: Some(
                        "A thread do emulador encerrou inesperadamente durante o boot.".to_string(),
                    ),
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
