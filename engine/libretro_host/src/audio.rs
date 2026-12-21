//! Pipeline de áudio: resampler linear estéreo (`core_rate -> device_rate`) +
//! lock-free ring buffer com saída real via `cpal`.

use std::sync::atomic::{AtomicU32, Ordering};

use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use ringbuf::traits::{Consumer, Observer, Producer, Split};
use ringbuf::HeapRb;

/// Limiar de fast-forward acima do qual o áudio é suavemente silenciado para evitar estalos.
pub const FAST_FORWARD_MUTE_THRESHOLD: f32 = 1.25;

/// Passo de atenuação suave por sample (~5.3ms a 48 kHz) ao entrar em fast-forward.
const FF_RAMP_DOWN_STEP: f32 = 1.0 / 256.0;

/// Passo de restauração suave por sample (~2.6ms a 48 kHz) ao retornar para 1.0x.
const FF_RAMP_UP_STEP: f32 = 1.0 / 128.0;

static FAST_FORWARD_MULT_BITS: AtomicU32 = AtomicU32::new(1.0f32.to_bits());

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

pub struct AudioRing {
    producer: ringbuf::HeapProd<i16>,
    _stream: Option<cpal::Stream>,
    pub input_sample_rate: f64,
    pub output_sample_rate: f64,
    volume: f32,
    ff_gain: f32,
    // Estado do resampler linear estéreo
    frac_pos: f64,
    prev_l: f32,
    prev_r: f32,
}

impl AudioRing {
    /// Cria um ring buffer silencioso sem abrir dispositivo de áudio (ideal para testes headless/CI).
    #[cfg(test)]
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
            frac_pos: 0.0,
            prev_l: 0.0,
            prev_r: 0.0,
        }
    }

    /// Abre o dispositivo de áudio padrão e prepara o ring buffer com ~250ms de folga.
    pub fn new(initial_input_rate: f64) -> Self {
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

        let stream = match (device_opt, config_opt) {
            (Some(device), Some(config)) => {
                let ch = channels.max(1);
                let mut last_l = 0.0f32;
                let mut last_r = 0.0f32;
                Self::spawn_output_stream(device, config, move |out: &mut [f32]| {
                    let frames = out.len() / ch;
                    for f in 0..frames {
                        let (l, r) = if consumer.occupied_len() >= 2 {
                            let lv = consumer.try_pop().unwrap_or(0) as f32 / i16::MAX as f32;
                            let rv = consumer.try_pop().unwrap_or(0) as f32 / i16::MAX as f32;
                            last_l = lv;
                            last_r = rv;
                            (lv, rv)
                        } else {
                            // Decaimento suave em underrun para evitar estalos (pops)
                            last_l *= 0.992;
                            last_r *= 0.992;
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
            frac_pos: 0.0,
            prev_l: 0.0,
            prev_r: 0.0,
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
            cpal::SampleFormat::I16 => device.build_output_stream(
                &stream_config,
                move |data: &mut [i16], _| {
                    let mut tmp = vec![0.0f32; data.len()];
                    fill_fn(&mut tmp);
                    for (d, s) in data.iter_mut().zip(tmp.iter()) {
                        *d = (s.clamp(-1.0, 1.0) * i16::MAX as f32) as i16;
                    }
                },
                err_fn,
                None,
            ),
            cpal::SampleFormat::U16 => device.build_output_stream(
                &stream_config,
                move |data: &mut [u16], _| {
                    let mut tmp = vec![0.0f32; data.len()];
                    fill_fn(&mut tmp);
                    for (d, s) in data.iter_mut().zip(tmp.iter()) {
                        *d = ((s.clamp(-1.0, 1.0) * 0.5 + 0.5) * u16::MAX as f32) as u16;
                    }
                },
                err_fn,
                None,
            ),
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
        (sample * self.volume * self.ff_gain).clamp(i16::MIN as f32, i16::MAX as f32) as i16
    }

    #[inline]
    fn step_fast_forward_gain(&mut self) -> f32 {
        let target = if fast_forward_multiplier() > FAST_FORWARD_MUTE_THRESHOLD {
            0.0
        } else {
            1.0
        };
        if target < self.ff_gain {
            self.ff_gain = (self.ff_gain - FF_RAMP_DOWN_STEP).max(0.0);
        } else if target > self.ff_gain {
            self.ff_gain = (self.ff_gain + FF_RAMP_UP_STEP).min(1.0);
        }
        target
    }

    /// Recebe 1 frame estéreo na taxa do core e reamostra com controle dinâmico de taxa (DRC)
    /// para evitar estalos, drift e áudio robótico.
    #[inline]
    pub fn push_sample(&mut self, left: i16, right: i16) {
        let target_ff_gain = self.step_fast_forward_gain();
        if target_ff_gain == 0.0 && self.ff_gain == 0.0 {
            self.prev_l = 0.0;
            self.prev_r = 0.0;
            self.frac_pos = 0.0;
            return;
        }

        let cur_l = left as f32;
        let cur_r = right as f32;

        // Controle dinâmico suave de taxa (~±0.5%) mantendo o buffer perto de 25% (~120ms)
        let cap = self.producer.capacity().get().max(1) as f64;
        let occ = self.producer.occupied_len() as f64;
        let fill = occ / cap;
        let drc = 1.0 + ((fill - 0.22).clamp(-0.25, 0.25)) * 0.02;
        let ratio = (self.input_sample_rate / self.output_sample_rate) * drc;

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
    fn fast_forward_smoothly_mutes_and_restores_gain() {
        let rb = HeapRb::<i16>::new(4096);
        let (producer, _consumer) = rb.split();
        let mut ring = AudioRing {
            producer,
            _stream: None,
            input_sample_rate: 48_000.0,
            output_sample_rate: 48_000.0,
            volume: 1.0,
            ff_gain: 1.0,
            frac_pos: 0.0,
            prev_l: 0.0,
            prev_r: 0.0,
        };

        // Em 1.0x mantém ganho cheio.
        set_fast_forward_multiplier(1.0);
        ring.push_sample(10_000, 10_000);
        assert_eq!(ring.ff_gain, 1.0);

        // Acima de 1.25x (2.0x) atenua suavemente até silenciar (0.0).
        set_fast_forward_multiplier(2.0);
        for _ in 0..300 {
            ring.push_sample(10_000, 10_000);
        }
        assert_eq!(ring.ff_gain, 0.0);

        // Ao voltar para 1.0x, restaura o ganho rapidamente para 1.0.
        set_fast_forward_multiplier(1.0);
        for _ in 0..150 {
            ring.push_sample(10_000, 10_000);
        }
        assert_eq!(ring.ff_gain, 1.0);
    }
}
