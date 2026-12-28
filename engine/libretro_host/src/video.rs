//! Pipeline de vídeo: conversão de pixel formats libretro para RGBA8888 respeitando pitch.

use crate::ffi_types::{
    RETRO_PIXEL_FORMAT_0RGB1555, RETRO_PIXEL_FORMAT_RGB565, RETRO_PIXEL_FORMAT_XRGB8888,
};

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PixelFormat {
    ZeroRgb1555,
    Xrgb8888,
    Rgb565,
}

impl PixelFormat {
    pub fn from_retro(value: u32) -> Option<Self> {
        match value {
            RETRO_PIXEL_FORMAT_0RGB1555 => Some(Self::ZeroRgb1555),
            RETRO_PIXEL_FORMAT_XRGB8888 => Some(Self::Xrgb8888),
            RETRO_PIXEL_FORMAT_RGB565 => Some(Self::Rgb565),
            _ => None,
        }
    }
}

/// Framebuffer RGBA8888 compartilhado entre o motor e a UI.
#[derive(Debug, Default, Clone)]
pub struct FrameBuffer {
    pub width: u32,
    pub height: u32,
    pub frame_id: u64,
    pub pixels_rgba: Vec<u8>,
    pub bottom_left_origin: bool,
}

/// Converte um frame cru do libretro (respeitando `pitch` em bytes) para RGBA8888.
///
/// Implementação sem divisões inteiras (usa replicação exata de bits) e com fatiamento
/// por linha (`as_chunks` / `as_chunks_mut`) para permitir autovetorização SIMD/NEON
/// limpa pelo LLVM sem bounds-checks por pixel.
pub fn convert_to_rgba8888(
    src: &[u8],
    width: usize,
    height: usize,
    pitch: usize,
    format: PixelFormat,
    dst: &mut Vec<u8>,
) {
    let required_len = width.saturating_mul(height).saturating_mul(4);
    if dst.len() != required_len {
        dst.resize(required_len, 0);
    }
    if width == 0 || height == 0 {
        return;
    }

    let dst_row_bytes = width * 4;

    match format {
        PixelFormat::Rgb565 => {
            let src_row_bytes = width * 2;
            for y in 0..height {
                let Some(rem) = src.get(y.saturating_mul(pitch)..) else {
                    break;
                };
                let src_slice = &rem[..rem.len().min(src_row_bytes)];
                let dst_row = y * dst_row_bytes;
                let dst_slice = &mut dst[dst_row..dst_row + dst_row_bytes];
                let (src_chunks, _) = src_slice.as_chunks::<2>();
                let (dst_chunks, _) = dst_slice.as_chunks_mut::<4>();
                for (&px, out) in src_chunks.iter().zip(dst_chunks.iter_mut()) {
                    let p = u16::from_le_bytes(px);
                    let r5 = ((p >> 11) & 0x1F) as u8;
                    let g6 = ((p >> 5) & 0x3F) as u8;
                    let b5 = (p & 0x1F) as u8;
                    let r = (r5 << 3) | (r5 >> 2);
                    let g = (g6 << 2) | (g6 >> 4);
                    let b = (b5 << 3) | (b5 >> 2);
                    *out = [r, g, b, 255];
                }
            }
        }
        PixelFormat::Xrgb8888 => {
            let src_row_bytes = width * 4;
            for y in 0..height {
                let Some(rem) = src.get(y.saturating_mul(pitch)..) else {
                    break;
                };
                let src_slice = &rem[..rem.len().min(src_row_bytes)];
                let dst_row = y * dst_row_bytes;
                let dst_slice = &mut dst[dst_row..dst_row + dst_row_bytes];
                let (src_chunks, _) = src_slice.as_chunks::<4>();
                let (dst_chunks, _) = dst_slice.as_chunks_mut::<4>();
                for (&px, out) in src_chunks.iter().zip(dst_chunks.iter_mut()) {
                    *out = [px[2], px[1], px[0], 255];
                }
            }
        }
        PixelFormat::ZeroRgb1555 => {
            let src_row_bytes = width * 2;
            for y in 0..height {
                let Some(rem) = src.get(y.saturating_mul(pitch)..) else {
                    break;
                };
                let src_slice = &rem[..rem.len().min(src_row_bytes)];
                let dst_row = y * dst_row_bytes;
                let dst_slice = &mut dst[dst_row..dst_row + dst_row_bytes];
                let (src_chunks, _) = src_slice.as_chunks::<2>();
                let (dst_chunks, _) = dst_slice.as_chunks_mut::<4>();
                for (&px, out) in src_chunks.iter().zip(dst_chunks.iter_mut()) {
                    let p = u16::from_le_bytes(px);
                    let r5 = ((p >> 10) & 0x1F) as u8;
                    let g5 = ((p >> 5) & 0x1F) as u8;
                    let b5 = (p & 0x1F) as u8;
                    let r = (r5 << 3) | (r5 >> 2);
                    let g = (g5 << 3) | (g5 >> 2);
                    let b = (b5 << 3) | (b5 >> 2);
                    *out = [r, g, b, 255];
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn converts_rgb565_with_pitch_padding() {
        // 2x1 pixels in RGB565: pure red (0xF800) and pure green (0x07E0) + 2 bytes padding
        let red = 0xF800u16.to_le_bytes();
        let green = 0x07E0u16.to_le_bytes();
        let src = [red[0], red[1], green[0], green[1], 0x00, 0x00];
        let mut dst = Vec::new();
        convert_to_rgba8888(&src, 2, 1, 6, PixelFormat::Rgb565, &mut dst);
        assert_eq!(dst, vec![255, 0, 0, 255, 0, 255, 0, 255]);
    }

    #[test]
    fn converts_rgb565_endpoints_and_multi_row_with_pitch() {
        // 2x2: (black, white) on row 0 + 4 bytes pitch padding, (blue, mid-green) on row 1
        let black = 0x0000u16.to_le_bytes();
        let white = 0xFFFFu16.to_le_bytes();
        let blue = 0x001Fu16.to_le_bytes();
        let green_max = (63u16 << 5).to_le_bytes();
        let src = [
            black[0],
            black[1],
            white[0],
            white[1],
            0xAA,
            0xBB,
            0xCC,
            0xDD,
            blue[0],
            blue[1],
            green_max[0],
            green_max[1],
            0xEE,
            0xFF,
            0x11,
            0x22,
        ];
        let mut dst = Vec::new();
        convert_to_rgba8888(&src, 2, 2, 8, PixelFormat::Rgb565, &mut dst);
        assert_eq!(
            dst,
            vec![
                0, 0, 0, 255, // black (0 -> 0)
                255, 255, 255, 255, // white (31 -> 255, 63 -> 255)
                0, 0, 255, 255, // pure blue (31 -> 255)
                0, 255, 0, 255, // pure green (63 -> 255)
            ]
        );
    }

    #[test]
    fn converts_zero_rgb1555_multi_pixel_rows_and_ignores_top_bit() {
        // 3x2 in 0RGB1555 with 2-byte pitch padding per row (pitch = 8 bytes)
        let red_with_msb = (0x8000u16 | (31u16 << 10)).to_le_bytes();
        let green = (31u16 << 5).to_le_bytes();
        let blue = 31u16.to_le_bytes();
        let black = 0x0000u16.to_le_bytes();
        let white = 0x7FFFu16.to_le_bytes();
        let mid = ((16u16 << 10) | (8u16 << 5) | 4u16).to_le_bytes();

        let src = [
            red_with_msb[0],
            red_with_msb[1],
            green[0],
            green[1],
            blue[0],
            blue[1],
            0xFF,
            0xFF,
            black[0],
            black[1],
            white[0],
            white[1],
            mid[0],
            mid[1],
            0xAA,
            0x55,
        ];
        let mut dst = Vec::new();
        convert_to_rgba8888(&src, 3, 2, 8, PixelFormat::ZeroRgb1555, &mut dst);
        assert_eq!(
            dst,
            vec![
                255, 0, 0, 255, // red (top bit ignored)
                0, 255, 0, 255, // green
                0, 0, 255, 255, // blue
                0, 0, 0, 255, // black
                255, 255, 255, 255, // white
                (16 << 3) | (16 >> 2),
                (8 << 3) | (8 >> 2),
                (4 << 3) | (4 >> 2),
                255,
            ]
        );
    }

    #[test]
    fn converts_xrgb8888_multi_pixel_with_pitch_padding() {
        let px0 = 0x00123456u32.to_le_bytes();
        let px1 = 0xFFABCDEFu32.to_le_bytes();
        let src = [
            px0[0], px0[1], px0[2], px0[3], px1[0], px1[1], px1[2], px1[3], 0x99, 0x88, 0x77, 0x66,
        ];
        let mut dst = Vec::new();
        convert_to_rgba8888(&src, 2, 1, 12, PixelFormat::Xrgb8888, &mut dst);
        assert_eq!(dst, vec![0x12, 0x34, 0x56, 255, 0xAB, 0xCD, 0xEF, 255]);
    }

    #[test]
    fn handles_short_and_truncated_buffers_without_panicking() {
        // Row 0 has 1 complete RGB565 pixel + 1 trailing byte; Row 1 is completely missing.
        let red = 0xF800u16.to_le_bytes();
        let short_rgb565 = [red[0], red[1], 0xFF];
        let mut dst = Vec::new();
        convert_to_rgba8888(&short_rgb565, 2, 2, 4, PixelFormat::Rgb565, &mut dst);
        assert_eq!(dst.len(), 16);
        assert_eq!(&dst[0..4], &[255, 0, 0, 255]);
        assert_eq!(&dst[4..16], &[0; 12]);

        // Truncated XRGB8888 buffer (only 3 bytes, less than 1 pixel)
        let mut dst_xrgb = Vec::new();
        convert_to_rgba8888(&[0x12, 0x34, 0x56], 2, 1, 8, PixelFormat::Xrgb8888, &mut dst_xrgb);
        assert_eq!(dst_xrgb, vec![0; 8]);

        // Empty / zero-dimension guard
        let mut dst_zero = vec![1, 2, 3, 4];
        convert_to_rgba8888(&[], 0, 0, 0, PixelFormat::ZeroRgb1555, &mut dst_zero);
        assert!(dst_zero.is_empty());
    }

    #[test]
    fn framebuffer_default_has_top_left_origin() {
        let fb = FrameBuffer::default();
        assert!(!fb.bottom_left_origin);
        assert_eq!(fb.width, 0);
        assert_eq!(fb.height, 0);
        assert_eq!(fb.frame_id, 0);
        assert!(fb.pixels_rgba.is_empty());
    }
}
