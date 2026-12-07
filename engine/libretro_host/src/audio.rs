//! Pipeline de áudio: lock-free ring buffer para samples estéreo intercalados `i16 [L, R]`
//! com saída real via `cpal` (fallback silencioso se não houver dispositivo de áudio).

use cpal::traits::{DeviceTrait, HostTrait, StreamTrait};
use ringbuf::traits::{Consumer, Producer, Split};
use ringbuf::HeapRb;

pub struct AudioRing {
    producer: ringbuf::HeapProd<i16>,
    _stream: Option<cpal::Stream>,
    pub sample_rate: f64,
    volume: f32,
}

impl AudioRing {
    /// Cria um ring buffer para ~200ms de áudio estéreo e tenta abrir o dispositivo de áudio padrão.
    pub fn new(sample_rate: f64) -> Self {
        let rate = sample_rate.max(44_100.0);
        let capacity = ((rate as usize) * 2) / 5;
        let rb = HeapRb::<i16>::new(capacity);
        let (producer, mut consumer) = rb.split();

        let stream = Self::spawn_output_stream(move |out: &mut [f32]| {
            for sample in out.iter_mut() {
                *sample = consumer
                    .try_pop()
                    .map(|s| s as f32 / i16::MAX as f32)
                    .unwrap_or(0.0);
            }
        });

        Self {
            producer,
            _stream: stream,
            sample_rate: rate,
            volume: 1.0,
        }
    }

    fn spawn_output_stream<F>(mut fill_fn: F) -> Option<cpal::Stream>
    where
        F: FnMut(&mut [f32]) + Send + 'static,
    {
        let host = cpal::default_host();
        let device = host.default_output_device()?;
        let config = device.default_output_config().ok()?;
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

    #[inline]
    pub fn set_volume(&mut self, volume: f32) {
        self.volume = volume.clamp(0.0, 2.0);
    }

    #[inline]
    pub fn volume(&self) -> f32 {
        self.volume
    }

    #[inline]
    fn scale_sample(&self, sample: i16) -> i16 {
        if (self.volume - 1.0).abs() < f32::EPSILON {
            sample
        } else {
            ((sample as f32) * self.volume).clamp(i16::MIN as f32, i16::MAX as f32) as i16
        }
    }

    #[inline]
    pub fn push_sample(&mut self, left: i16, right: i16) {
        let _ = self.producer.try_push(self.scale_sample(left));
        let _ = self.producer.try_push(self.scale_sample(right));
    }

    #[inline]
    pub fn push_batch(&mut self, samples: &[i16]) -> usize {
        if (self.volume - 1.0).abs() < f32::EPSILON {
            self.producer.push_slice(samples)
        } else {
            let mut pushed = 0;
            for &s in samples {
                if self.producer.try_push(self.scale_sample(s)).is_ok() {
                    pushed += 1;
                } else {
                    break;
                }
            }
            pushed
        }
    }
}
