//! Callbacks de vídeo e áudio libretro (`video_refresh`, `audio_sample`, `audio_sample_batch`).

use std::ffi::{c_uint, c_void};
use std::sync::atomic::Ordering;

use crate::ffi_types::RETRO_HW_FRAME_BUFFER_VALID;
use crate::video::convert_to_rgba8888;

use super::{take_skip_video_readback, ACTIVE_CTX, PROBE_RATE};

/// Callback de atualização de vídeo libretro.
///
/// # Safety
/// Quando `data` não for nulo nem `RETRO_HW_FRAME_BUFFER_VALID`, deve apontar para ao menos
/// `pitch * height` bytes legíveis no formato de pixel negociado com o core.
pub unsafe extern "C" fn video_refresh_callback(
    data: *const c_void,
    width: c_uint,
    height: c_uint,
    pitch: usize,
) {
    // Frame dupe: reutilizar último framebuffer válido.
    if data.is_null() || width == 0 || height == 0 {
        return;
    }

    // HW Render (OpenGL FBO): lê os pixels renderizados na GPU direto para RGBA8888.
    if data == RETRO_HW_FRAME_BUFFER_VALID {
        ACTIVE_CTX.with(|cell| {
            let mut borrow = cell.borrow_mut();
            let Some(ctx) = borrow.as_mut() else {
                return;
            };
            let flip_y = ctx
                .hw_render
                .map(|hw| hw.bottom_left_origin)
                .unwrap_or(true);
            if let Some(ref mut gl) = ctx.gl_ctx {
                // Realocar aqui descarta a imagem já desenhada. Prepare o próximo quadro.
                if !gl.fits(width, height) {
                    gl.ensure_size(width, height);
                    return;
                }
                if crate::PROBE.get().is_none() && take_skip_video_readback() {
                    return;
                }
                if let Ok(mut fb) = ctx.framebuffer.write() {
                    fb.width = width;
                    fb.height = height;
                    fb.bottom_left_origin = flip_y;
                    fb.frame_id = fb.frame_id.wrapping_add(1);
                    gl.read_rgba(width, height, flip_y, &mut fb.pixels_rgba);
                    if let Some(probe) = crate::PROBE.get() {
                        let t = &ctx.av_info.timing;
                        probe.video(&fb, t.fps, t.sample_rate);
                    }
                };
            }
        });
        return;
    }

    if pitch == 0 {
        return;
    }

    if crate::PROBE.get().is_none() && take_skip_video_readback() {
        return;
    }

    ACTIVE_CTX.with(|cell| {
        let borrow = cell.borrow();
        let Some(ctx) = borrow.as_ref() else {
            return;
        };

        let total_bytes = pitch.saturating_mul(height as usize);
        let src = std::slice::from_raw_parts(data as *const u8, total_bytes);

        if let Ok(mut fb) = ctx.framebuffer.write() {
            fb.width = width;
            fb.height = height;
            fb.bottom_left_origin = false;
            fb.frame_id = fb.frame_id.wrapping_add(1);
            convert_to_rgba8888(
                src,
                width as usize,
                height as usize,
                pitch,
                ctx.pixel_format,
                &mut fb.pixels_rgba,
            );
            if let Some(probe) = crate::PROBE.get() {
                let t = &ctx.av_info.timing;
                probe.video(&fb, t.fps, t.sample_rate);
            }
        };
    });
}

/// Callback de amostra de áudio estéreo libretro.
///
/// # Safety
/// Deve ser chamado apenas na thread de execução do core libretro.
pub unsafe extern "C" fn audio_sample_callback(left: i16, right: i16) {
    if let Some(probe) = crate::PROBE.get() {
        probe.pcm(
            &[left, right],
            f64::from_bits(PROBE_RATE.load(Ordering::Relaxed)),
        );
        return;
    }
    ACTIVE_CTX.with(|cell| {
        if let Some(ctx) = cell.borrow_mut().as_mut() {
            ctx.audio.push_sample(left, right);
        }
    });
}

/// Callback de lote de áudio estéreo libretro.
///
/// # Safety
/// Quando `data` não for nulo e `frames > 0`, `data` deve apontar para ao menos `frames * 2` valores `i16` legíveis.
pub unsafe extern "C" fn audio_sample_batch_callback(data: *const i16, frames: usize) -> usize {
    if data.is_null() || frames == 0 {
        return 0;
    }
    if let Some(probe) = crate::PROBE.get() {
        let samples = std::slice::from_raw_parts(data, frames * 2);
        probe.pcm(samples, f64::from_bits(PROBE_RATE.load(Ordering::Relaxed)));
        return frames;
    }
    ACTIVE_CTX.with(|cell| {
        if let Some(ctx) = cell.borrow_mut().as_mut() {
            let samples = std::slice::from_raw_parts(data, frames * 2);
            ctx.audio.push_batch(samples) / 2
        } else {
            0
        }
    })
}
