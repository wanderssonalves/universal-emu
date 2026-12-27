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
pub fn convert_to_rgba8888(
    src: &[u8],
    width: usize,
    height: usize,
    pitch: usize,
    format: PixelFormat,
    dst: &mut Vec<u8>,
) {
    let required_len = width * height * 4;
    if dst.len() != required_len {
        dst.resize(required_len, 0);
    }

    match format {
        PixelFormat::Rgb565 => {
            for y in 0..height {
                let row_start = y * pitch;
                let dst_row = y * width * 4;
                for x in 0..width {
                    let off = row_start + x * 2;
                    if off + 1 >= src.len() {
                        break;
                    }
                    let p = u16::from_le_bytes([src[off], src[off + 1]]);
                    let r = (((p >> 11) & 0x1F) as u32 * 255 / 31) as u8;
                    let g = (((p >> 5) & 0x3F) as u32 * 255 / 63) as u8;
                    let b = ((p & 0x1F) as u32 * 255 / 31) as u8;
                    let d = dst_row + x * 4;
                    dst[d] = r;
                    dst[d + 1] = g;
                    dst[d + 2] = b;
                    dst[d + 3] = 255;
                }
            }
        }
        PixelFormat::Xrgb8888 => {
            for y in 0..height {
                let row_start = y * pitch;
                let dst_row = y * width * 4;
                for x in 0..width {
                    let off = row_start + x * 4;
                    if off + 3 >= src.len() {
                        break;
                    }
                    let p = u32::from_le_bytes([src[off], src[off + 1], src[off + 2], src[off + 3]]);
                    let r = ((p >> 16) & 0xFF) as u8;
                    let g = ((p >> 8) & 0xFF) as u8;
                    let b = (p & 0xFF) as u8;
                    let d = dst_row + x * 4;
                    dst[d] = r;
                    dst[d + 1] = g;
                    dst[d + 2] = b;
                    dst[d + 3] = 255;
                }
            }
        }
        PixelFormat::ZeroRgb1555 => {
            for y in 0..height {
                let row_start = y * pitch;
                let dst_row = y * width * 4;
                for x in 0..width {
                    let off = row_start + x * 2;
                    if off + 1 >= src.len() {
                        break;
                    }
                    let p = u16::from_le_bytes([src[off], src[off + 1]]);
                    let r = (((p >> 10) & 0x1F) as u32 * 255 / 31) as u8;
                    let g = (((p >> 5) & 0x1F) as u32 * 255 / 31) as u8;
                    let b = ((p & 0x1F) as u32 * 255 / 31) as u8;
                    let d = dst_row + x * 4;
                    dst[d] = r;
                    dst[d + 1] = g;
                    dst[d + 2] = b;
                    dst[d + 3] = 255;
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
    fn converts_xrgb8888() {
        let px = 0x00123456u32.to_le_bytes();
        let mut dst = Vec::new();
        convert_to_rgba8888(&px, 1, 1, 4, PixelFormat::Xrgb8888, &mut dst);
        assert_eq!(dst, vec![0x12, 0x34, 0x56, 255]);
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
