//! Contexto OpenGL/OpenGL ES offscreen nativo (Win32 WGL no Windows, EGL + GLES no Android/Linux)
//! para suportar cores 3D libretro (`RETRO_ENVIRONMENT_SET_HW_RENDER`: N64, PSP, Dreamcast, PS2, 3DS, GC/Wii).

#![allow(non_snake_case, dead_code)]

use std::ffi::c_uint;
#[cfg(not(any(target_os = "windows", target_os = "android", target_os = "linux")))]
use std::ffi::{c_char, c_void};

#[cfg(target_os = "windows")]
mod win_wgl;

#[cfg(any(target_os = "android", target_os = "linux", test))]
#[allow(non_camel_case_types, clippy::upper_case_acronyms)]
mod egl_ffi;

#[cfg(any(target_os = "android", target_os = "linux", test))]
#[allow(non_camel_case_types, clippy::upper_case_acronyms)]
mod egl_offscreen;

pub(super) const GL_PACK_ALIGNMENT: c_uint = 0x0D05;
pub(super) const GL_DRAW_FRAMEBUFFER: c_uint = 0x8CA9;
pub(super) const GL_READ_FRAMEBUFFER: c_uint = 0x8CA8;
pub(super) const GL_DRAW_FRAMEBUFFER_BINDING: c_uint = 0x8CA6;
pub(super) const GL_READ_FRAMEBUFFER_BINDING: c_uint = 0x8CAA;
pub(super) const GL_FRAMEBUFFER_BINDING: c_uint = 0x8CA6;
pub(super) const GL_PIXEL_PACK_BUFFER: c_uint = 0x88EB;
pub(super) const GL_PIXEL_PACK_BUFFER_BINDING: c_uint = 0x88ED;
pub(super) const GL_STREAM_READ: c_uint = 0x88E1;
pub(super) const GL_MAP_READ_BIT: c_uint = 0x0001;

/// Inverte verticalmente um buffer RGBA8888 in-place.
#[cfg(any(target_os = "windows", target_os = "android", target_os = "linux", test))]
fn flip_rgba_rows(dst: &mut [u8], width: u32, height: u32) {
    if height <= 1 || width == 0 {
        return;
    }
    let row_bytes = (width as usize).saturating_mul(4);
    let h = height as usize;
    if row_bytes == 0 || dst.len() < row_bytes.saturating_mul(h) {
        return;
    }
    let mut temp = vec![0u8; row_bytes];
    for y in 0..(h / 2) {
        let top = y * row_bytes;
        let bot = (h - 1 - y) * row_bytes;
        temp.copy_from_slice(&dst[top..top + row_bytes]);
        dst.copy_within(bot..bot + row_bytes, top);
        dst[bot..bot + row_bytes].copy_from_slice(&temp);
    }
}

/// Nome legível para códigos retornados por `eglGetError()`.
#[cfg(any(target_os = "android", target_os = "linux", test))]
pub(super) fn egl_error_name(err: i32) -> &'static str {
    match err {
        0x3000 => "EGL_SUCCESS",
        0x3001 => "EGL_NOT_INITIALIZED",
        0x3002 => "EGL_BAD_ACCESS",
        0x3003 => "EGL_BAD_ALLOC",
        0x3004 => "EGL_BAD_ATTRIBUTE",
        0x3005 => "EGL_BAD_CONFIG",
        0x3006 => "EGL_BAD_CONTEXT",
        0x3007 => "EGL_BAD_CURRENT_SURFACE",
        0x3008 => "EGL_BAD_DISPLAY",
        0x3009 => "EGL_BAD_MATCH",
        0x300A => "EGL_BAD_NATIVE_PIXMAP",
        0x300B => "EGL_BAD_NATIVE_WINDOW",
        0x300C => "EGL_BAD_PARAMETER",
        0x300D => "EGL_BAD_SURFACE",
        0x300E => "EGL_CONTEXT_LOST",
        _ => "EGL_UNKNOWN",
    }
}

/// Nome legível para códigos retornados por `glCheckFramebufferStatus()`.
#[cfg(any(target_os = "android", target_os = "linux", test))]
pub(super) fn fbo_status_name(status: c_uint) -> &'static str {
    match status {
        0x8CD5 => "GL_FRAMEBUFFER_COMPLETE",
        0x8CD6 => "GL_FRAMEBUFFER_INCOMPLETE_ATTACHMENT",
        0x8CD7 => "GL_FRAMEBUFFER_INCOMPLETE_MISSING_ATTACHMENT",
        0x8CD9 => "GL_FRAMEBUFFER_INCOMPLETE_DIMENSIONS",
        0x8CDD => "GL_FRAMEBUFFER_UNSUPPORTED",
        _ => "GL_FRAMEBUFFER_UNKNOWN",
    }
}

#[cfg(target_os = "windows")]
pub use win_wgl::{get_proc_address, GlOffscreen};

#[cfg(any(target_os = "android", target_os = "linux"))]
pub use egl_ffi::get_proc_address;
#[cfg(any(target_os = "android", target_os = "linux"))]
pub use egl_offscreen::GlOffscreen;

/// Stub para plataformas sem backend OpenGL/EGL offscreen implementado.
///
/// # Safety
/// `_sym` deve ser nulo ou uma string C terminada em NUL válida.
#[cfg(not(any(target_os = "windows", target_os = "android", target_os = "linux")))]
pub unsafe extern "C" fn get_proc_address(_sym: *const c_char) -> *const c_void {
    std::ptr::null()
}

#[cfg(not(any(target_os = "windows", target_os = "android", target_os = "linux")))]
pub struct GlOffscreen {
    pub fbo: c_uint,
}

#[cfg(not(any(target_os = "windows", target_os = "android", target_os = "linux")))]
impl GlOffscreen {
    pub fn new(_w: u32, _h: u32, _core: Option<(u32, u32)>) -> Option<Self> {
        None
    }
    pub fn ensure_size(&mut self, _w: u32, _h: u32) -> bool {
        false
    }
    pub fn fits(&self, _w: u32, _h: u32) -> bool {
        false
    }
    pub fn read_rgba(&mut self, _w: u32, _h: u32, _flip_y: bool, _dst: &mut Vec<u8>) {}
}

#[cfg(test)]
mod common_tests {
    use super::{egl_error_name, fbo_status_name, flip_rgba_rows};

    #[test]
    fn flip_rgba_rows_reverses_vertical_order() {
        let mut buf = vec![
            1, 2, 3, 4, // row 0
            5, 6, 7, 8, // row 1
            9, 10, 11, 12, // row 2
        ];
        flip_rgba_rows(&mut buf, 1, 3);
        assert_eq!(buf, vec![9, 10, 11, 12, 5, 6, 7, 8, 1, 2, 3, 4]);
    }

    #[test]
    fn flip_rgba_rows_handles_single_row_and_empty() {
        let mut single = vec![10, 20, 30, 40];
        flip_rgba_rows(&mut single, 1, 1);
        assert_eq!(single, vec![10, 20, 30, 40]);

        let mut empty: Vec<u8> = Vec::new();
        flip_rgba_rows(&mut empty, 0, 0);
        assert!(empty.is_empty());
    }

    #[test]
    fn egl_and_fbo_diagnostic_names_match_spec() {
        assert_eq!(egl_error_name(0x3000), "EGL_SUCCESS");
        assert_eq!(egl_error_name(0x3005), "EGL_BAD_CONFIG");
        assert_eq!(egl_error_name(0x3006), "EGL_BAD_CONTEXT");
        assert_eq!(egl_error_name(0x300E), "EGL_CONTEXT_LOST");
        assert_eq!(egl_error_name(0x9999), "EGL_UNKNOWN");

        assert_eq!(fbo_status_name(0x8CD5), "GL_FRAMEBUFFER_COMPLETE");
        assert_eq!(
            fbo_status_name(0x8CD6),
            "GL_FRAMEBUFFER_INCOMPLETE_ATTACHMENT"
        );
        assert_eq!(fbo_status_name(0x8CDD), "GL_FRAMEBUFFER_UNSUPPORTED");
        assert_eq!(fbo_status_name(0x0000), "GL_FRAMEBUFFER_UNKNOWN");
    }

    #[test]
    fn gl_state_and_pbo_constants_match_gles3_spec() {
        assert_eq!(super::GL_PACK_ALIGNMENT, 0x0D05);
        assert_eq!(super::GL_DRAW_FRAMEBUFFER, 0x8CA9);
        assert_eq!(super::GL_READ_FRAMEBUFFER, 0x8CA8);
        assert_eq!(super::GL_DRAW_FRAMEBUFFER_BINDING, 0x8CA6);
        assert_eq!(super::GL_READ_FRAMEBUFFER_BINDING, 0x8CAA);
        assert_eq!(super::GL_FRAMEBUFFER_BINDING, 0x8CA6);
        assert_eq!(super::GL_PIXEL_PACK_BUFFER, 0x88EB);
        assert_eq!(super::GL_PIXEL_PACK_BUFFER_BINDING, 0x88ED);
        assert_eq!(super::GL_STREAM_READ, 0x88E1);
        assert_eq!(super::GL_MAP_READ_BIT, 0x0001);
    }
}
