use crate::{platform, stage};
use libretro_host::{CoreSession, EmuCommand, FrameBuffer, Probe, SessionConfig, StateOpStatus};
use serde::{Deserialize, Serialize};
use std::{
    collections::HashSet,
    path::PathBuf,
    sync::{
        atomic::{AtomicBool, Ordering},
        Mutex,
    },
    thread::sleep,
    time::{Duration, Instant},
};

#[derive(Default, Serialize, Deserialize, Debug)]
pub struct Metrics {
    pub boot_ms: u64,
    pub first_frame_ms: Option<u64>,
    pub seconds: f64,
    pub frames: usize,
    pub visible: usize,
    pub distinct: usize,
    pub width: u32,
    pub height: u32,
    pub fps: f64,
    pub target_fps: f64,
    pub low_1pct: f64,
    pub frame_ms: f64,
    pub last_gap_ms: f64,
    pub sample_rate: f64,
    pub pcm_pairs: u64,
    pub non_silent_pairs: u64,
    pub starvation_ms: f64,
    pub buttons_read: u16,
    pub frames_after_input: usize,
    pub changed_after_input: bool,
    pub state_ok: Option<bool>,
    pub save_status: Option<i32>,
    pub load_status: Option<i32>,
    pub teardown_ms: u64,
    pub deinitialized: bool,
    pub extra_threads: Option<usize>,
}

#[derive(Default)]
struct Window {
    m: Metrics,
    last: Option<Instant>,
    intervals: Vec<f64>,
    hashes: HashSet<u64>,
    previous: Option<u64>,
    baseline: Option<u64>,
    audio_last: Option<Instant>,
    buffer: f64,
}
struct Sink(Mutex<Option<Window>>);
static SINK: Sink = Sink(Mutex::new(None));
static DONE: AtomicBool = AtomicBool::new(false);

fn fingerprint(bytes: &[u8]) -> Option<u64> {
    let mut hash = 0xcbf29ce484222325u64;
    let mut visible = false;
    for p in bytes
        .as_chunks::<4>()
        .0
        .iter()
        .step_by((bytes.len() / 4 / 8192).max(1))
    {
        let rgb = u32::from_le_bytes([p[0], p[1], p[2], 0]);
        visible |= p[0].max(p[1]).max(p[2]) > 8;
        hash = (hash ^ rgb as u64).wrapping_mul(1099511628211);
    }
    visible.then_some(hash)
}

impl Window {
    // Virtual sink with 100 ms of elasticity, independent of the Windows mixer.
    fn drain(&mut self, now: Instant) {
        if let Some(last) = self.audio_last.replace(now) {
            let dt = now.duration_since(last).as_secs_f64();
            self.m.starvation_ms += (dt - self.buffer).max(0.) * 1000.;
            self.buffer = (self.buffer - dt).max(0.);
        }
    }
}
impl Probe for Sink {
    fn video(&self, fb: &FrameBuffer, fps: f64, sample_rate: f64) {
        let mut lock = self.0.lock().unwrap();
        let Some(w) = lock.as_mut() else { return };
        let now = Instant::now();
        if let Some(prev) = w.last.replace(now) {
            w.intervals.push((now - prev).as_secs_f64() * 1000.)
        }
        let m = &mut w.m;
        if sample_rate.is_finite() && sample_rate > 0. {
            m.sample_rate = sample_rate;
        }
        m.frames += 1;
        m.width = fb.width;
        m.height = fb.height;
        if fps.is_finite() && fps > 1. {
            m.target_fps = fps;
        }
        let hash = fingerprint(&fb.pixels_rgba);
        if let Some(h) = hash {
            m.visible += 1;
            w.hashes.insert(h);
        }
        if m.buttons_read != 0 {
            m.frames_after_input += 1;
            m.changed_after_input |= hash.is_some() && hash != w.baseline;
        }
        w.previous = hash;
    }
    fn pcm(&self, samples: &[i16], rate: f64) {
        let mut lock = self.0.lock().unwrap();
        let Some(w) = lock.as_mut() else { return };
        w.drain(Instant::now());
        let pairs = (samples.len() / 2) as u64;
        if rate.is_finite() && rate > 0. {
            w.m.sample_rate = rate;
            w.buffer = (w.buffer + pairs as f64 / rate).min(0.1);
        }
        w.m.pcm_pairs += pairs;
        w.m.non_silent_pairs += samples
            .as_chunks::<2>()
            .0
            .iter()
            .filter(|p| p[0].unsigned_abs() > 8 || p[1].unsigned_abs() > 8)
            .count() as u64;
    }
    fn input(&self, mask: u16) {
        if mask == 0 {
            return;
        }
        if let Some(w) = self.0.lock().unwrap().as_mut() {
            if w.m.buttons_read == 0 {
                w.baseline = w.previous;
            }
            w.m.buttons_read |= mask;
        }
    }
    fn deinitialized(&self) {
        DONE.store(true, Ordering::Release);
    }
}

fn pacing(dt: &mut [f64]) -> (f64, f64) {
    if dt.is_empty() {
        return (0., 0.);
    }
    dt.sort_unstable_by(|a, b| b.total_cmp(a));
    let n = dt.len().div_ceil(100);
    let slow = dt[..n].iter().sum::<f64>() / n as f64;
    (
        dt.iter().sum::<f64>() / dt.len() as f64,
        if slow > 0. { 1000. / slow } else { 0. },
    )
}
pub const BUTTONS: u16 = 8 | 256 | 128;
pub fn run(
    core_path: PathBuf,
    rom_path: PathBuf,
    dir: PathBuf,
    duration: Duration,
) -> Result<Metrics, &'static str> {
    let before = platform::threads();
    libretro_host::PROBE
        .set(&SINK)
        .map_err(|_| "sonda já instalada")?;
    let start = Instant::now();
    let session = CoreSession::start(SessionConfig {
        core_path,
        rom_path,
        system_dir: dir.join("bios"),
        save_dir: dir.join("saves"),
        console_id: 0,
    })
    .map_err(|e| match e {
        libretro_host::HostError::GameLoadFailed { .. } => "retro_load_game recusou a ROM",
        libretro_host::HostError::HwContextResetFailed { .. } => "contexto gráfico OpenGL/EGL recusado",
        libretro_host::HostError::Io(_) => "erro de leitura ou inicialização",
        _ => "erro ao iniciar a sessão",
    })?;
    let boot_ms = start.elapsed().as_millis() as u64;
    // Async renderers can return from load_game well before their first
    // framebuffer. Do not spend the input sequence on shader compilation.
    stage("primeiro frame");
    *SINK.0.lock().unwrap() = Some(Window::default());
    let wait = Instant::now();
    let first_frame_ms = loop {
        if SINK.0.lock().unwrap().as_ref().unwrap().m.frames > 0 {
            break Some(start.elapsed().as_millis() as u64);
        }
        if wait.elapsed() >= Duration::from_secs(45) {
            break None;
        }
        sleep(Duration::from_millis(5));
    };
    stage("execução");
    let start = Instant::now();
    *SINK.0.lock().unwrap() = Some(Window {
        audio_last: Some(start),
        ..Default::default()
    });
    for (pct, bitmask) in [
        (20, 8),
        (30, 0),
        (40, 256),
        (50, 0),
        (60, 128),
        (70, 0),
        (100, 0),
    ] {
        sleep((duration * pct / 100).saturating_sub(start.elapsed()));
        session.send(EmuCommand::UpdateInput { port: 0, bitmask });
    }
    let mut window = SINK.0.lock().unwrap().take().unwrap();
    let end = Instant::now();
    window.drain(end);
    let mut m = window.m;
    m.boot_ms = boot_ms;
    m.first_frame_ms = first_frame_ms;
    m.seconds = (end - start).as_secs_f64();
    m.last_gap_ms = (end - window.last.unwrap_or(start)).as_secs_f64() * 1000.;
    m.fps = m.frames as f64 / m.seconds;
    (m.frame_ms, m.low_1pct) = pacing(&mut window.intervals);
    m.distinct = window.hashes.len();
    // Keep evidence even if the native core faults during state I/O or teardown.
    crate::isolation::checkpoint(&m);
    if session.can_save_state() {
        stage("save state");
        let slot = dir.join("saves/qa.state");
        let timeout = Duration::from_secs(10);
        let save = session.save_state_sync(slot.clone(), timeout).status;
        m.save_status = Some(save.as_i32());
        if save == StateOpStatus::Ok && slot.metadata().is_ok_and(|s| s.len() > 0) {
            m.load_status = Some(session.load_state_sync(slot, timeout).status.as_i32());
        }
        m.state_ok = Some(m.load_status == Some(StateOpStatus::Ok.as_i32()));
        crate::isolation::checkpoint(&m);
    }
    stage("unload/deinit");
    let stop = Instant::now();
    session.stop();
    m.teardown_ms = stop.elapsed().as_millis() as u64;
    m.deinitialized = DONE.load(Ordering::Acquire);
    sleep(Duration::from_millis(250));
    m.extra_threads = before
        .zip(platform::threads())
        .map(|(a, b)| b.saturating_sub(a));
    Ok(m)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn native_worker_callbacks_reach_probe_without_thread_local_context() {
        use libretro_host::callbacks::{
            audio_sample_batch_callback, input_state_callback, update_input_bitmask,
        };
        use libretro_host::ffi_types::RETRO_DEVICE_JOYPAD;
        static WORKER: Sink = Sink(Mutex::new(None));
        *WORKER.0.lock().unwrap() = Some(Window::default());
        assert!(libretro_host::PROBE.set(&WORKER).is_ok());
        update_input_bitmask(0, BUTTONS);
        std::thread::spawn(|| unsafe {
            let pcm = [5i16, 9, 0, 0];
            assert_eq!(audio_sample_batch_callback(pcm.as_ptr(), 2), 2);
            assert_eq!(
                input_state_callback(0, RETRO_DEVICE_JOYPAD, 0, 256),
                BUTTONS as i16
            );
            assert_eq!(input_state_callback(0, RETRO_DEVICE_JOYPAD, 0, 3), 1);
            assert_eq!(input_state_callback(0, RETRO_DEVICE_JOYPAD, 0, 1), 0);
        })
        .join()
        .unwrap();
        let m = WORKER.0.lock().unwrap().take().unwrap().m;
        assert_eq!(m.buttons_read, BUTTONS);
        assert_eq!(m.non_silent_pairs, 1);
    }
    #[test]
    fn black_and_alpha() {
        assert_eq!(fingerprint(&[0, 0, 0, 255]), None);
        assert_ne!(fingerprint(&[255, 0, 0, 0]), fingerprint(&[0, 255, 0, 0]));
    }
    #[test]
    fn slowest_percent() {
        let mut frames = [10.; 200];
        frames[0] = 40.;
        frames[1] = 60.;
        assert_eq!(pacing(&mut frames), (10.4, 20.));
        assert_eq!(pacing(&mut []), (0., 0.));
    }
    #[test]
    fn headless_sink_counts_pcm_and_observed_buttons() {
        let sink = Sink(Mutex::new(Some(Window::default())));
        sink.pcm(&[0, 0, 0, 30, -400, 10], 48000.);
        sink.input(8);
        sink.video(
            &FrameBuffer {
                width: 1,
                height: 1,
                frame_id: 1,
                pixels_rgba: vec![200, 0, 0, 255],
                bottom_left_origin: false,
            },
            60.,
            48000.,
        );
        let w = sink.0.into_inner().unwrap().unwrap();
        assert_eq!(w.m.pcm_pairs, 3);
        assert_eq!(w.m.non_silent_pairs, 2);
        assert_eq!(w.m.buttons_read, 8);
        assert_eq!(w.m.frames_after_input, 1);
    }
}
