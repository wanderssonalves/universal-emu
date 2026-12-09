//! Sessão de emulação em thread dedicada (60 FPS) com comandos lock-free e Save States.

use std::ffi::CString;
use std::io::{Read, Write};
use std::path::{Path, PathBuf};
use std::sync::{Arc, RwLock};
use std::thread::{self, JoinHandle};
use std::time::{Duration, Instant};

use crossbeam_channel::{unbounded, Sender};
use flate2::read::GzDecoder;
use flate2::write::GzEncoder;
use flate2::Compression;
use libloading::Library;
use thiserror::Error;

use crate::audio::AudioRing;
use crate::callbacks::{
    audio_sample_batch_callback, audio_sample_callback, clear_context, current_fps,
    environment_callback, get_memory_map_descriptors, input_poll_callback, input_state_callback,
    install_context, notify_hw_context_destroy, notify_hw_context_reset, set_audio_volume,
    set_system_av_info, swap_disc, update_input_bitmask, video_refresh_callback, CallbackContext,
};
use crate::ffi_types::*;
use crate::video::{FrameBuffer, PixelFormat};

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
    #[error("O core recusou carregar a ROM (verifique se a BIOS está presente)")]
    GameLoadFailed,
    #[error("Erro de I/O: {0}")]
    Io(#[from] std::io::Error),
}

#[derive(Debug, Clone)]
pub enum EmuCommand {
    Pause,
    Resume,
    Reset,
    UpdateInput { port: usize, bitmask: u16 },
    SetFastForward(f32),
    SetVolume(f32),
    SwapDisc(u32),
    SaveState(PathBuf),
    LoadState(PathBuf),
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
    cmd_tx: Sender<EmuCommand>,
    framebuffer: Arc<RwLock<FrameBuffer>>,
    worker: Option<JoinHandle<()>>,
}

impl CoreSession {
    pub fn start(config: SessionConfig) -> Result<Self, HostError> {
        if !config.core_path.exists() {
            return Err(HostError::CoreNotFound(config.core_path));
        }
        if !config.rom_path.exists() {
            return Err(HostError::RomNotFound(config.rom_path));
        }

        let (cmd_tx, cmd_rx) = unbounded::<EmuCommand>();
        let (init_tx, init_rx) = crossbeam_channel::bounded::<Result<(), HostError>>(1);
        let framebuffer = Arc::new(RwLock::new(FrameBuffer::default()));
        let fb_clone = Arc::clone(&framebuffer);

        let worker = thread::Builder::new()
            .name("universal-emu-core".to_string())
            .spawn(move || {
                let res = run_core_thread(config, fb_clone, cmd_rx, init_tx.clone());
                if let Err(err) = res {
                    let _ = init_tx.send(Err(err));
                }
                clear_context();
            })
            .map_err(HostError::Io)?;

        match init_rx.recv() {
            Ok(Ok(())) => Ok(Self {
                cmd_tx,
                framebuffer,
                worker: Some(worker),
            }),
            Ok(Err(e)) => {
                let _ = worker.join();
                Err(e)
            }
            Err(_) => {
                let _ = worker.join();
                Err(HostError::GameLoadFailed)
            }
        }
    }

    pub fn send(&self, cmd: EmuCommand) {
        let _ = self.cmd_tx.send(cmd);
    }

    pub fn framebuffer(&self) -> Arc<RwLock<FrameBuffer>> {
        Arc::clone(&self.framebuffer)
    }

    pub fn stop(mut self) {
        let _ = self.cmd_tx.send(EmuCommand::Stop);
        if let Some(handle) = self.worker.take() {
            let _ = handle.join();
        }
    }
}

impl Drop for CoreSession {
    fn drop(&mut self) {
        let _ = self.cmd_tx.send(EmuCommand::Stop);
        if let Some(handle) = self.worker.take() {
            let _ = handle.join();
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

fn run_core_thread(
    config: SessionConfig,
    framebuffer: Arc<RwLock<FrameBuffer>>,
    cmd_rx: crossbeam_channel::Receiver<EmuCommand>,
    init_tx: Sender<Result<(), HostError>>,
) -> Result<(), HostError> {
    unsafe {
        let lib = Library::new(&config.core_path)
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

        let api_ver = retro_api_version();
        if api_ver != RETRO_API_VERSION {
            return Err(HostError::IncompatibleApi {
                expected: RETRO_API_VERSION,
                actual: api_ver,
            });
        }

        let sys_dir_c = CString::new(config.system_dir.to_string_lossy().as_ref())
            .unwrap_or_else(|_| CString::new(".").unwrap());
        let save_dir_c = CString::new(config.save_dir.to_string_lossy().as_ref())
            .unwrap_or_else(|_| CString::new(".").unwrap());

        install_context(CallbackContext {
            pixel_format: PixelFormat::ZeroRgb1555,
            system_dir: sys_dir_c,
            save_dir: save_dir_c,
            framebuffer,
            audio: AudioRing::new(48_000.0),
            av_info: retro_system_av_info::default(),
            input_bitmasks: [0; 4],
            disk_control: None,
            hw_render: None,
            gl_ctx: None,
            memory_map: Vec::new(),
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

        let rom_path_c = CString::new(config.rom_path.to_string_lossy().as_ref())
            .unwrap_or_else(|_| CString::new("").unwrap());
        let rom_bytes = if sys_info.need_fullpath {
            None
        } else {
            Some(std::fs::read(&config.rom_path)?)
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
            return Err(HostError::GameLoadFailed);
        }

        let mut av_info = retro_system_av_info::default();
        retro_get_system_av_info(&mut av_info);
        set_system_av_info(av_info);
        if !notify_hw_context_reset() {
            retro_unload_game();
            retro_deinit();
            return Err(HostError::GameLoadFailed);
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

        let _ = init_tx.send(Ok(()));

        // 3. Loop principal de 60 FPS (com suporte automático a controles físicos USB/Bluetooth via gilrs)
        let mut gilrs = gilrs::Gilrs::new().ok();
        let mut keyboard_bitmasks = [0u16; 4];
        let mut paused = false;
        let mut fast_forward = 1.0f32;
        let mut running = true;

        #[cfg(target_os = "windows")]
        let _timer_guard = WinTimerGuard::new(1);

        while running {
            let frame_start = Instant::now();

            while let Ok(cmd) = cmd_rx.try_recv() {
                match cmd {
                    EmuCommand::Pause => paused = true,
                    EmuCommand::Resume => paused = false,
                    EmuCommand::Reset => {
                        retro_reset();
                        retroachievements::reset();
                    }
                    EmuCommand::UpdateInput { port, bitmask } => {
                        if port < 4 {
                            keyboard_bitmasks[port] = bitmask;
                        }
                        update_input_bitmask(port, bitmask);
                    }
                    EmuCommand::SetFastForward(mult) => fast_forward = mult.clamp(0.5, 8.0),
                    EmuCommand::SetVolume(vol) => set_audio_volume(vol),
                    EmuCommand::SwapDisc(index) => {
                        let _ = swap_disc(index);
                    }
                    EmuCommand::SaveState(path) => {
                        let size = retro_serialize_size();
                        if size > 0 {
                            let mut buf = vec![0u8; size];
                            if retro_serialize(buf.as_mut_ptr() as *mut _, size) {
                                let mut encoder = GzEncoder::new(Vec::new(), Compression::fast());
                                if encoder.write_all(&buf).is_ok() {
                                    if let Ok(compressed) = encoder.finish() {
                                        let _ = std::fs::write(path, compressed);
                                    }
                                }
                            }
                        }
                    }
                    EmuCommand::LoadState(path) => {
                        if let Ok(raw) = std::fs::read(path) {
                            let state_bytes = if raw.len() >= 2 && raw[0] == 0x1f && raw[1] == 0x8b
                            {
                                let mut decoder = GzDecoder::new(raw.as_slice());
                                let mut decompressed = Vec::new();
                                if decoder.read_to_end(&mut decompressed).is_ok() {
                                    decompressed
                                } else {
                                    continue;
                                }
                            } else {
                                raw
                            };
                            let _ =
                                retro_unserialize(state_bytes.as_ptr() as *const _, state_bytes.len());
                        }
                    }
                    EmuCommand::Stop => running = false,
                }
            }

            if !running {
                break;
            }

            if paused {
                retroachievements::idle();
                thread::sleep(Duration::from_millis(16));
                continue;
            }

            // Combina input do teclado/touch com gamepads físicos (Xbox/PS/8BitDo)
            if let Some(ref mut g) = gilrs {
                while g.next_event().is_some() {}
                let mut pad_masks = [0u16; 4];
                for (idx, (_id, gp)) in g.gamepads().filter(|(_, gp)| gp.is_connected()).enumerate().take(4) {
                    let mut m = 0u16;
                    use gilrs::{Axis, Button};
                    if gp.is_pressed(Button::South) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_B; }
                    if gp.is_pressed(Button::East) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_A; }
                    if gp.is_pressed(Button::West) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_Y; }
                    if gp.is_pressed(Button::North) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_X; }
                    if gp.is_pressed(Button::LeftThumb) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_L3; }
                    if gp.is_pressed(Button::RightThumb) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_R3; }
                    if gp.is_pressed(Button::Select) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_SELECT; }
                    if gp.is_pressed(Button::Start) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_START; }
                    if gp.is_pressed(Button::DPadUp) || gp.value(Axis::LeftStickY) > 0.4 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_UP; }
                    if gp.is_pressed(Button::DPadDown) || gp.value(Axis::LeftStickY) < -0.4 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_DOWN; }
                    if gp.is_pressed(Button::DPadLeft) || gp.value(Axis::LeftStickX) < -0.4 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_LEFT; }
                    if gp.is_pressed(Button::DPadRight) || gp.value(Axis::LeftStickX) > 0.4 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_RIGHT; }
                    if gp.is_pressed(Button::LeftTrigger) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_L; }
                    if gp.is_pressed(Button::RightTrigger) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_R; }
                    if gp.is_pressed(Button::LeftTrigger2) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_L2; }
                    if gp.is_pressed(Button::RightTrigger2) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_R2; }
                    pad_masks[idx] = m;
                }
                for port in 0..4 {
                    let wm = crate::winmm_pad::poll_winmm_pad(port as u32);
                    update_input_bitmask(port, keyboard_bitmasks[port] | pad_masks[port] | wm.bitmask);
                }
            } else {
                for port in 0..4 {
                    let wm = crate::winmm_pad::poll_winmm_pad(port as u32);
                    update_input_bitmask(port, keyboard_bitmasks[port] | wm.bitmask);
                }
            }

            retro_run();
            retroachievements::do_frame();

            let target_fps = (current_fps() * fast_forward as f64).max(1.0);
            let frame_duration = Duration::from_secs_f64(1.0 / target_fps);
            let elapsed = frame_start.elapsed();
            if let Some(remaining) = frame_duration.checked_sub(elapsed) {
                if remaining > Duration::from_millis(2) {
                    thread::sleep(remaining - Duration::from_millis(2));
                }
                while frame_start.elapsed() < frame_duration {
                    std::hint::spin_loop();
                }
            }
        }

        // Persistir SRAM ao encerrar
        let sram_size = retro_get_memory_size(RETRO_MEMORY_SAVE_RAM);
        let sram_ptr = retro_get_memory_data(RETRO_MEMORY_SAVE_RAM);
        if !sram_ptr.is_null() && sram_size > 0 {
            let _ = std::fs::create_dir_all(&config.save_dir);
            let slice = std::slice::from_raw_parts(sram_ptr as *const u8, sram_size);
            let _ = std::fs::write(&sram_path, slice);
        }

        retroachievements::unload_game();
        clear_ra_memory_fns();
        notify_hw_context_destroy();
        retro_unload_game();
        retro_deinit();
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
