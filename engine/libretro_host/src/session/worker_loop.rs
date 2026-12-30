//! Loop principal da thread de emulação, Save/Load States, SRAM, Rewind e frame pacing.

use std::collections::HashMap;
use std::ffi::{c_uint, CString};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicU32, AtomicU64, AtomicUsize, Ordering};
use std::sync::{Arc, RwLock};
use std::thread;
use std::time::{Duration, Instant};

use crossbeam_channel::Sender;

use crate::audio::{set_fast_forward_multiplier, AudioRing};
use crate::callbacks::{
    audio_sample_batch_callback, audio_sample_callback, clear_all_rumble, current_fps,
    environment_callback, get_memory_map_descriptors, input_poll_callback, input_state_callback,
    install_context, notify_hw_context_destroy, notify_hw_context_reset, set_audio_volume,
    set_skip_next_video_readback, set_switch_mode, set_system_av_info, swap_disc,
    tick_motion_and_touch, trigger_shake_or_touch, update_analog_axes, update_input_bitmask,
    video_refresh_callback, CallbackContext,
};
use crate::ffi_types::*;
use crate::rewind::{default_rewind_enabled, RewindBuffer, REWIND_CAPTURE_INTERVAL_FRAMES};
use crate::state_io::{read_state_validated, write_state_atomic, StateOpResult, StateOpStatus};
use crate::video::{FrameBuffer, PixelFormat};

use super::rom_prep::{
    core_requires_mandatory_bios, core_supports_realtime_rewind, dolphin_needs_nunchuk,
    is_dolphin_core, load_core_library, normalize_prosystem_header, prepare_rom_for_core,
};
use super::{is_ra_hardcore_active, EmuCommand, HostError, SessionConfig};

static AUTO_FRAMESKIP_MODE: AtomicU32 =
    AtomicU32::new(if cfg!(target_os = "android") { 1 } else { 0 });
static READBACK_SKIP_TOTAL: AtomicU64 = AtomicU64::new(0);
static LAST_FRAME_TIME_US: AtomicU64 = AtomicU64::new(0);

/// Define o modo de Auto-Frameskip / Readback Skip (`0=off`, `1=smart max 1`, `2=aggressive max 2`).
pub fn set_auto_frameskip_mode(mode: u32) {
    AUTO_FRAMESKIP_MODE.store(mode.min(2), Ordering::Relaxed);
}

#[inline]
pub fn auto_frameskip_mode() -> u32 {
    AUTO_FRAMESKIP_MODE.load(Ordering::Relaxed)
}

#[inline]
pub fn readback_skip_total() -> u64 {
    READBACK_SKIP_TOTAL.load(Ordering::Relaxed)
}

#[inline]
pub fn last_frame_time_us() -> u64 {
    LAST_FRAME_TIME_US.load(Ordering::Relaxed)
}

pub fn reset_perf_counters() {
    READBACK_SKIP_TOTAL.store(0, Ordering::Relaxed);
    LAST_FRAME_TIME_US.store(0, Ordering::Relaxed);
    crate::audio::reset_audio_telemetry();
}

/// Decide se a leitura de pixels (`glReadPixels` / cópia RGBA) do próximo quadro deve ser
/// pulada quando o frame atual estourou `1.15x` do orçamento de tempo, limitando a no máximo
/// `max_skips` consecutivos para preservar fluidez visual e áudio em 100% da velocidade real.
pub(crate) fn next_readback_skip_state_with_limit(
    elapsed: Duration,
    frame_duration: Duration,
    consecutive_skips: u8,
    max_skips: u8,
) -> (bool, u8) {
    if max_skips == 0 {
        return (false, 0);
    }
    if elapsed > frame_duration.mul_f64(1.15) && consecutive_skips < max_skips {
        (true, consecutive_skips + 1)
    } else {
        (false, 0)
    }
}

#[cfg(test)]
pub(crate) fn next_readback_skip_state(
    elapsed: Duration,
    frame_duration: Duration,
    consecutive_skips: u8,
) -> (bool, u8) {
    next_readback_skip_state_with_limit(elapsed, frame_duration, consecutive_skips, 2)
}

pub(super) fn try_capture_rewind_frame<FSz, FSer>(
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

fn sram_path_for(save_dir: &Path, rom_path: &Path) -> PathBuf {
    let stem = rom_path
        .file_stem()
        .and_then(|s| s.to_str())
        .unwrap_or("game");
    save_dir.join(format!("{stem}.srm"))
}

pub(super) fn execute_save_state<FSz, FSer>(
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

pub(super) fn execute_load_state<FUnset>(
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

pub(super) fn run_core_thread(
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
        let retro_get_system_av_info =
            sym!(b"retro_get_system_av_info\0", RetroGetSystemAvInfoFn);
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
        let ps2_bios = config
            .core_path
            .file_stem()
            .and_then(|name| name.to_str())
            .filter(|name| {
                matches!(
                    name.to_ascii_lowercase().as_str(),
                    "pcsx2_libretro"
                        | "lrps2_libretro"
                        | "pcsx2_libretro_android"
                        | "lrps2_libretro_android"
                )
            })
            .and_then(|_| {
                core_manager::bios::diagnose_core_firmware("pcsx2", &config.system_dir)
                    .found_files
                    .into_iter()
                    .next()
            })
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
        let effective_rom_path =
            prepare_rom_for_core(&core_id, &config.rom_path, &config.save_dir)?;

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

        let rom_path_c =
            CString::new(effective_rom_path.to_string_lossy().as_ref()).unwrap_or_default();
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

  // Carregar SRAM existente (.srm com fallback para .sav importado de outros emuladores)
        let sram_path = sram_path_for(&config.save_dir, &config.rom_path);
        let alt_sav_path = sram_path.with_extension("sav");
        let sram_size = retro_get_memory_size(RETRO_MEMORY_SAVE_RAM);
        let sram_ptr = retro_get_memory_data(RETRO_MEMORY_SAVE_RAM);
        if !sram_ptr.is_null() && sram_size > 0 {
            let load_candidate = if sram_path.exists() {
                Some(&sram_path)
            } else if alt_sav_path.exists() {
                Some(&alt_sav_path)
            } else {
                None
            };
            if let Some(candidate) = load_candidate {
                if let Ok(saved) = std::fs::read(candidate) {
                    let len = saved.len().min(sram_size);
                    std::ptr::copy_nonoverlapping(saved.as_ptr(), sram_ptr as *mut u8, len);
                }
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
        let mut consecutive_readback_skips: u8 = 0;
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
            LAST_FRAME_TIME_US.store(elapsed.as_micros() as u64, Ordering::Relaxed);
            if crate::PROBE.get().is_none() {
                let max_skips = match auto_frameskip_mode() {
                    0 => 0u8,
                    1 => 1u8,
                    _ => 2u8,
                };
                let (skip_next, next_skips) = next_readback_skip_state_with_limit(
                    elapsed,
                    frame_duration,
                    consecutive_readback_skips,
                    max_skips,
                );
                if skip_next {
                    READBACK_SKIP_TOTAL.fetch_add(1, Ordering::Relaxed);
                }
                consecutive_readback_skips = next_skips;
                set_skip_next_video_readback(skip_next);
            }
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

static RA_GET_MEM_DATA: AtomicUsize = AtomicUsize::new(0);
static RA_GET_MEM_SIZE: AtomicUsize = AtomicUsize::new(0);

fn clear_ra_memory_fns() {
    RA_GET_MEM_DATA.store(0, Ordering::SeqCst);
    RA_GET_MEM_SIZE.store(0, Ordering::SeqCst);
}

unsafe extern "C" fn ra_get_core_memory_info(
    id: u32,
    info: *mut retroachievements::rc_libretro_core_memory_info_t,
) {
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
