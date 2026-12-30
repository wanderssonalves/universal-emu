//! Pipeline de áudio: resampler linear estéreo (`core_rate -> device_rate`),
//! crossfeed estéreo suave, soft-limiter, rebuffering anti-pop com fade-in/out
//! e lock-free ring buffer com saída real via `cpal` (zero alocações no callback).

use std::sync::atomic::{AtomicU32, AtomicU64, Ordering};

use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use ringbuf::traits::{Consumer, Observer, Producer, Split};
use ringbuf::HeapRb;

/// Ganho levemente suavizado durante fast-forward para evitar saturação em decimação rápida.
const FAST_FORWARD_ACTIVE_GAIN: f32 = 0.88;

/// Passo de transição suave de ganho por sample (~2.6ms a 48 kHz).
const FF_GAIN_RAMP_STEP: f32 = 1.0 / 128.0;

/// Passo de fade-in ao sair de um underrun (~2ms a 48 kHz) para eliminar estalos (clicks/pops).
const UNDERRUN_FADE_IN_STEP: f32 = 1.0 / 96.0;

/// Crossfeed estéreo sutil (~10%) para suavizar separação estéreo agressiva de portáteis/3DS/GBA.
const STEREO_CROSSFEED: f32 = 0.10;

static FAST_FORWARD_MULT_BITS: AtomicU32 = AtomicU32::new(1.0f32.to_bits());
static AUDIO_UNDERRUNS: AtomicU64 = AtomicU64::new(0);
static AUDIO_BUFFER_TARGET_MS: AtomicU32 =
    AtomicU32::new(if cfg!(target_os = "android") { 110 } else { 64 });

/// Define o alvo dinâmico do buffer de áudio em milissegundos (`32..=180`).
/// Em dispositivos móveis, buffers maiores reduzem estalos sem silenciar o som.
pub fn set_audio_buffer_ms(ms: u32) {
    AUDIO_BUFFER_TARGET_MS.store(ms.clamp(32, 180), Ordering::Relaxed);
}

#[inline]
pub fn audio_buffer_ms() -> u32 {
    AUDIO_BUFFER_TARGET_MS.load(Ordering::Relaxed)
}

#[inline]
pub fn audio_underruns() -> u64 {
    AUDIO_UNDERRUNS.load(Ordering::Relaxed)
}

pub fn reset_audio_telemetry() {
    AUDIO_UNDERRUNS.store(0, Ordering::Relaxed);
}

/// Atualiza o multiplicador atual de fast-forward observado pelo pipeline de áudio.
pub fn set_fast_forward_multiplier(mult: f32) {
    let clamped = if mult.is_finite() {
        mult.clamp(0.5, 8.0)
    } else {
        1.0
    };
    FAST_FORWARD_MULT_BITS.store(clamped.to_bits(), Ordering::Relaxed);
}

#[inline]
pub fn fast_forward_multiplier() -> f32 {
    f32::from_bits(FAST_FORWARD_MULT_BITS.load(Ordering::Relaxed))
}

/// Soft-limiter suave acima de 0.85 para eliminar distorção digital / clipping em picos.
#[inline]
fn soft_limit(x: f32) -> f32 {
    let ax = x.abs();
    if ax <= 0.85 {
        x
    } else {
        let excess = ax - 0.85;
        let compressed = 0.85 + (0.15 * excess) / (0.15 + excess);
        compressed.copysign(x)
    }
}

pub struct AudioRing {
    producer: ringbuf::HeapProd<i16>,
    _stream: Option<cpal::Stream>,
    pub input_sample_rate: f64,
    pub output_sample_rate: f64,
    volume: f32,
    ff_gain: f32,
    smoothed_fill: f64,
    // Estado do resampler linear estéreo + filtro anti-aliasing 1-polo em fast-forward
    frac_pos: f64,
    prev_l: f32,
    prev_r: f32,
    lp_l: f32,
    lp_r: f32,
}

fn format_audio_panic(payload: &(dyn std::any::Any + Send)) -> String {
    if let Some(s) = payload.downcast_ref::<&str>() {
        (*s).to_string()
    } else if let Some(s) = payload.downcast_ref::<String>() {
        s.clone()
    } else {
        "panic desconhecido no driver de áudio".to_string()
    }
}

impl AudioRing {
    /// Cria um ring buffer silencioso sem abrir dispositivo de áudio (usado em testes headless/CI
    /// e como fallback seguro caso o driver de áudio falhe ou entre em panic).
    pub fn new_silent(initial_input_rate: f64) -> Self {
        let output_rate = 48_000.0;
        let capacity = (output_rate as usize) * 2;
        let rb = HeapRb::<i16>::new(capacity);
        let (producer, _consumer) = rb.split();
        Self {
            producer,
            _stream: None,
            input_sample_rate: initial_input_rate.max(8_000.0),
            output_sample_rate: output_rate,
            volume: 1.0,
            ff_gain: 1.0,
            smoothed_fill: 0.20,
            frac_pos: 0.0,
            prev_l: 0.0,
            prev_r: 0.0,
            lp_l: 0.0,
            lp_r: 0.0,
        }
    }

    /// Abre o dispositivo de áudio padrão e prepara o ring buffer com ~500ms de folga.
    /// Protegido contra `panic!` do backend nativo (`cpal` / `oboe` / `ndk-context` / `WASAPI`),
    /// caindo automaticamente para `Self::new_silent` caso o driver falhe.
    pub fn new(initial_input_rate: f64) -> Self {
        Self::new_with_initializer(initial_input_rate, Self::init_hardware)
    }

    fn new_with_initializer<F>(initial_input_rate: f64, init_fn: F) -> Self
    where
        F: FnOnce(f64) -> Self,
    {
        match std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| init_fn(initial_input_rate)))
        {
            Ok(ring) => ring,
            Err(payload) => {
                let msg = format_audio_panic(payload.as_ref());
                log::error!(
                    "[audio] falha/panic ao inicializar saída de áudio, usando modo silencioso: {msg}"
                );
                Self::new_silent(initial_input_rate)
            }
        }
    }

    fn init_hardware(initial_input_rate: f64) -> Self {
        let host = cpal::default_host();
        let (output_rate, channels, device_opt, config_opt) =
            if let Some(device) = crate::PROBE
                .get()
                .is_none()
                .then(|| host.default_output_device())
                .flatten()
            {
                if let Ok(config) = device.default_output_config() {
                    (
                        config.sample_rate().0 as f64,
                        config.channels() as usize,
                        Some(device),
                        Some(config),
                    )
                } else {
                    (48_000.0, 2, None, None)
                }
            } else {
                (48_000.0, 2, None, None)
            };

        // Ring buffer guarda pares estéreo (2 canais) com ~500ms de folga na taxa do dispositivo.
        let capacity = (output_rate as usize).max(44_100) * 2;
        let rb = HeapRb::<i16>::new(capacity);
        let (producer, mut consumer) = rb.split();

        // Cushion de rebuffer (~24ms estéreo) após underrun para evitar pipocos repetidos.
        let rebuffer_samples = (((output_rate * 0.024) as usize) * 2).max(512);

        let stream = match (device_opt, config_opt) {
            (Some(device), Some(config)) => {
                let ch = channels.max(1);
                let mut last_l = 0.0f32;
                let mut last_r = 0.0f32;
                let mut in_underrun = true;
                let mut fade_gain = 0.0f32;
                Self::spawn_output_stream(device, config, move |out: &mut [f32]| {
                    let frames = out.len() / ch;
                    for f in 0..frames {
                        let avail = consumer.occupied_len();
                        if in_underrun {
                            if avail >= rebuffer_samples {
                                in_underrun = false;
                                fade_gain = 0.0;
                            }
                        } else if avail < 2 {
                            in_underrun = true;
                            AUDIO_UNDERRUNS.fetch_add(1, Ordering::Relaxed);
                        }

                        let (l, r) = if !in_underrun && avail >= 2 {
                            let raw_l = consumer.try_pop().unwrap_or(0) as f32 / i16::MAX as f32;
                            let raw_r = consumer.try_pop().unwrap_or(0) as f32 / i16::MAX as f32;
                            if fade_gain < 1.0 {
                                fade_gain = (fade_gain + UNDERRUN_FADE_IN_STEP).min(1.0);
                            }
                            let lv = soft_limit(raw_l * fade_gain);
                            let rv = soft_limit(raw_r * fade_gain);
                            last_l = lv;
                            last_r = rv;
                            (lv, rv)
                        } else {
                            // Decaimento suave em underrun para evitar estalos (pops)
                            last_l *= 0.985;
                            last_r *= 0.985;
                            if last_l.abs() < 1e-5 {
                                last_l = 0.0;
                            }
                            if last_r.abs() < 1e-5 {
                                last_r = 0.0;
                            }
                            (last_l, last_r)
                        };

                        let base = f * ch;
                        if ch == 1 {
                            out[base] = (l + r) * 0.5;
                        } else {
                            out[base] = l;
                            out[base + 1] = r;
                            for extra in 2..ch {
                                out[base + extra] = 0.0;
                            }
                        }
                    }
                })
            }
            _ => None,
        };

        Self {
            producer,
            _stream: stream,
            input_sample_rate: initial_input_rate.max(8_000.0),
            output_sample_rate: output_rate,
            volume: 1.0,
            ff_gain: 1.0,
            smoothed_fill: 0.20,
            frac_pos: 0.0,
            prev_l: 0.0,
            prev_r: 0.0,
            lp_l: 0.0,
            lp_r: 0.0,
        }
    }

    fn spawn_output_stream<F>(
        device: cpal::Device,
        config: cpal::SupportedStreamConfig,
        mut fill_fn: F,
    ) -> Option<cpal::Stream>
    where
        F: FnMut(&mut [f32]) + Send + 'static,
    {
        let stream_config: cpal::StreamConfig = config.clone().into();
        let err_fn = |err| log::warn!("[audio] erro na stream cpal: {err}");

        let stream = match config.sample_format() {
            cpal::SampleFormat::F32 => device.build_output_stream(
                &stream_config,
                move |data: &mut [f32], _| fill_fn(data),
                err_fn,
                None,
            ),
            cpal::SampleFormat::I16 => {
                // Buffer reutilizável: ZERO alocações de heap no callback de áudio em tempo real.
                let mut scratch = Vec::<f32>::with_capacity(2048);
                device.build_output_stream(
                    &stream_config,
                    move |data: &mut [i16], _| {
                        if scratch.len() < data.len() {
                            scratch.resize(data.len(), 0.0);
                        }
                        let slice = &mut scratch[..data.len()];
                        fill_fn(slice);
                        for (d, s) in data.iter_mut().zip(slice.iter()) {
                            *d = (s.clamp(-1.0, 1.0) * i16::MAX as f32) as i16;
                        }
                    },
                    err_fn,
                    None,
                )
            }
            cpal::SampleFormat::U16 => {
                let mut scratch = Vec::<f32>::with_capacity(2048);
                device.build_output_stream(
                    &stream_config,
                    move |data: &mut [u16], _| {
                        if scratch.len() < data.len() {
                            scratch.resize(data.len(), 0.0);
                        }
                        let slice = &mut scratch[..data.len()];
                        fill_fn(slice);
                        for (d, s) in data.iter_mut().zip(slice.iter()) {
                            *d = ((s.clamp(-1.0, 1.0) * 0.5 + 0.5) * u16::MAX as f32) as u16;
                        }
                    },
                    err_fn,
                    None,
                )
            }
            _ => return None,
        }
        .ok()?;

        stream.play().ok()?;
        Some(stream)
    }

    pub fn set_input_sample_rate(&mut self, rate: f64) {
        if rate > 8_000.0 && rate < 384_000.0 {
            self.input_sample_rate = rate;
        }
    }

    #[inline]
    pub fn set_volume(&mut self, volume: f32) {
        self.volume = volume.clamp(0.0, 2.0);
    }

    #[inline]
    pub fn volume(&self) -> f32 {
        self.volume
    }

    #[inline]
    fn to_i16(&self, sample: f32) -> i16 {
        let norm = (sample / i16::MAX as f32) * self.volume * self.ff_gain;
        let limited = soft_limit(norm);
        (limited * i16::MAX as f32).clamp(i16::MIN as f32, i16::MAX as f32) as i16
    }

    #[inline]
    fn step_fast_forward_gain(&mut self, ff: f32) {
        let target = if ff > 1.05 {
            FAST_FORWARD_ACTIVE_GAIN
        } else {
            1.0
        };
        if target < self.ff_gain {
            self.ff_gain = (self.ff_gain - FF_GAIN_RAMP_STEP).max(target);
        } else if target > self.ff_gain {
            self.ff_gain = (self.ff_gain + FF_GAIN_RAMP_STEP).min(target);
        }
    }

    /// Recebe 1 frame estéreo na taxa do core e reamostra com controle dinâmico de taxa (DRC)
    /// amortecido, crossfeed estéreo suave e suporte contínuo a fast-forward (2x..8x).
    #[inline]
    pub fn push_sample(&mut self, left: i16, right: i16) {
        let ff = fast_forward_multiplier();
        self.step_fast_forward_gain(ff);

        // Crossfeed estéreo suave (~10%) reduz fadiga de estéreo extremo em portáteis/3DS/GBA
        let in_l = left as f32;
        let in_r = right as f32;
        let raw_l = in_l * (1.0 - STEREO_CROSSFEED) + in_r * STEREO_CROSSFEED;
        let raw_r = in_r * (1.0 - STEREO_CROSSFEED) + in_l * STEREO_CROSSFEED;

        // Filtro passa-baixa anti-aliasing leve quando decimando em fast-forward (> 1.05x)
        let (cur_l, cur_r) = if ff > 1.05 {
            let alpha = (1.0 / ff).clamp(0.15, 1.0);
            self.lp_l += (raw_l - self.lp_l) * alpha;
            self.lp_r += (raw_r - self.lp_r) * alpha;
            (self.lp_l, self.lp_r)
        } else {
            self.lp_l = raw_l;
            self.lp_r = raw_r;
            (raw_l, raw_r)
        };

        let cap = self.producer.capacity().get().max(1) as f64;
        let occ = self.producer.occupied_len() as f64;
        let fill = occ / cap;
        // Suaviza leitura de preenchimento para evitar oscilação de pitch
        self.smoothed_fill = self.smoothed_fill * 0.998 + fill * 0.002;

        let target_fill = ((audio_buffer_ms() as f64) / 500.0).clamp(0.10, 0.45);
        // Em 1.0x: DRC amortecido até ±4% absorve jitter de frames 3D sem pipocar.
        // Em fast-forward (>1.05x): reamostra na razão `ff` com DRC adaptativo mais forte.
        let (ff_scale, drc) = if ff > 1.05 {
            let adaptive = 1.0 + ((self.smoothed_fill - target_fill).clamp(-0.25, 0.50)) * 0.45;
            ((ff as f64) * adaptive, 1.0)
        } else {
            (
                (ff as f64).max(0.5),
                1.0 + ((self.smoothed_fill - target_fill).clamp(-0.25, 0.25)) * 0.16,
            )
        };

        let ratio = ((self.input_sample_rate * ff_scale) / self.output_sample_rate * drc).max(0.05);

        while self.frac_pos < 1.0 {
            let t = self.frac_pos as f32;
            let out_l = self.prev_l + (cur_l - self.prev_l) * t;
            let out_r = self.prev_r + (cur_r - self.prev_r) * t;
            if self.producer.vacant_len() >= 2 {
                let _ = self.producer.try_push(self.to_i16(out_l));
                let _ = self.producer.try_push(self.to_i16(out_r));
            }
            self.frac_pos += ratio;
        }

        self.frac_pos -= 1.0;
        self.prev_l = cur_l;
        self.prev_r = cur_r;
    }

    #[inline]
    pub fn push_batch(&mut self, samples: &[i16]) -> usize {
        let frames = samples.len() / 2;
        for f in 0..frames {
            self.push_sample(samples[f * 2], samples[f * 2 + 1]);
        }
        frames * 2
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn fast_forward_resamples_audio_without_muting() {
        let rb = HeapRb::<i16>::new(16_384);
        let (producer, mut consumer) = rb.split();
        let mut ring = AudioRing {
            producer,
            _stream: None,
            input_sample_rate: 48_000.0,
            output_sample_rate: 48_000.0,
            volume: 1.0,
            ff_gain: 1.0,
            smoothed_fill: 0.20,
            frac_pos: 0.0,
            prev_l: 0.0,
            prev_r: 0.0,
            lp_l: 0.0,
            lp_r: 0.0,
        };

        // Em 1.0x produz ~1000 frames estéreo (2000 samples) para 1000 frames de entrada.
        set_fast_forward_multiplier(1.0);
        for _ in 0..1_000 {
            ring.push_sample(12_000, -12_000);
        }
        let normal_samples = consumer.occupied_len();
        assert!(
            (1_900..=2_100).contains(&normal_samples),
            "1.0x expected ~2000 samples, got {normal_samples}"
        );
        while consumer.try_pop().is_some() {}

        // Em 2.0x NÃO silencia o áudio: continua emitindo samples audíveis decimados (~2x mais rápido).
        set_fast_forward_multiplier(2.0);
        for _ in 0..1_000 {
            ring.push_sample(12_000, -12_000);
        }
        let ff_samples = consumer.occupied_len();
        assert!(
            ff_samples >= 800 && ff_samples < normal_samples,
            "2.0x should produce accelerated non-zero audio, got {ff_samples} samples"
        );
        assert!(ring.ff_gain >= FAST_FORWARD_ACTIVE_GAIN - 0.01);
        let mut has_audible_sample = false;
        while let Some(s) = consumer.try_pop() {
            if s.abs() > 1_000 {
                has_audible_sample = true;
            }
        }
        assert!(has_audible_sample, "2.0x samples must remain audible");

        // Ao voltar para 1.0x, restaura ganho unitário suavemente.
        set_fast_forward_multiplier(1.0);
        for _ in 0..200 {
            ring.push_sample(12_000, -12_000);
        }
        assert!((ring.ff_gain - 1.0).abs() < 1e-4);
    }

    #[test]
    fn audio_ring_catches_driver_panic_and_falls_back_to_silent() {
        let mut ring = AudioRing::new_with_initializer(48_000.0, |_rate| {
            panic!("ndk-context not initialized");
        });
        assert!(ring._stream.is_none());
        assert_eq!(ring.input_sample_rate, 48_000.0);
        set_fast_forward_multiplier(1.0);
        assert_eq!(ring.push_batch(&[4_000, -4_000, 8_000, -8_000]), 4);
    }

    #[test]
    fn soft_limiter_prevents_hard_clipping_and_preserves_unity_below_knee() {
        assert!((soft_limit(0.5) - 0.5).abs() < 1e-6);
        assert!((soft_limit(-0.8) - (-0.8)).abs() < 1e-6);
        assert!(soft_limit(2.0) < 1.0 && soft_limit(2.0) > 0.85);
        assert!(soft_limit(-2.0) > -1.0 && soft_limit(-2.0) < -0.85);
    }
}
