//! Contexto OpenGL/OpenGL ES offscreen nativo (Win32 WGL no Windows, EGL + GLES no Android/Linux)
//! para suportar cores 3D libretro (`RETRO_ENVIRONMENT_SET_HW_RENDER`: N64, PSP, Dreamcast, PS2, 3DS, GC/Wii).

#![allow(non_snake_case, dead_code)]

use std::ffi::{c_char, c_int, c_uint, c_void};
#[cfg(target_os = "windows")]
use std::ffi::CString;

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

#[cfg(target_os = "windows")]
mod win_gl {
    use super::*;
    use std::ptr;

    pub const GL_RGBA: c_uint = 0x1908;
    pub const GL_UNSIGNED_BYTE: c_uint = 0x1401;
    pub const GL_TEXTURE_2D: c_uint = 0x0DE1;
    pub const GL_FRAMEBUFFER: c_uint = 0x8D40;
    pub const GL_RENDERBUFFER: c_uint = 0x8D41;
    pub const GL_COLOR_ATTACHMENT0: c_uint = 0x8CE0;
    pub const GL_DEPTH_STENCIL_ATTACHMENT: c_uint = 0x821A;
    pub const GL_DEPTH24_STENCIL8: c_uint = 0x88F0;
    pub const GL_TEXTURE_MIN_FILTER: c_uint = 0x2801;
    pub const GL_TEXTURE_MAG_FILTER: c_uint = 0x2800;
    pub const GL_NEAREST: c_int = 0x2600;

    #[repr(C)]
    #[allow(clippy::upper_case_acronyms)]
    struct PIXELFORMATDESCRIPTOR {
        nSize: u16,
        nVersion: u16,
        dwFlags: u32,
        iPixelType: u8,
        cColorBits: u8,
        cRedBits: u8,
        cRedShift: u8,
        cGreenBits: u8,
        cGreenShift: u8,
        cBlueBits: u8,
        cBlueShift: u8,
        cAlphaBits: u8,
        cAlphaShift: u8,
        cAccumBits: u8,
        cAccumRedBits: u8,
        cAccumGreenBits: u8,
        cAccumBlueBits: u8,
        cAccumAlphaBits: u8,
        cDepthBits: u8,
        cStencilBits: u8,
        cAuxBuffers: u8,
        iLayerType: u8,
        bReserved: u8,
        dwLayerMask: u32,
        dwVisibleMask: u32,
        dwDamageMask: u32,
    }

    #[link(name = "user32")]
    extern "system" {
        fn CreateWindowExA(
            dwExStyle: u32,
            lpClassName: *const c_char,
            lpWindowName: *const c_char,
            dwStyle: u32,
            x: c_int,
            y: c_int,
            nWidth: c_int,
            nHeight: c_int,
            hWndParent: *mut c_void,
            hMenu: *mut c_void,
            hInstance: *mut c_void,
            lpParam: *mut c_void,
        ) -> *mut c_void;
        fn DestroyWindow(hWnd: *mut c_void) -> c_int;
        fn GetDC(hWnd: *mut c_void) -> *mut c_void;
        fn ReleaseDC(hWnd: *mut c_void, hDC: *mut c_void) -> c_int;
    }

    #[link(name = "gdi32")]
    extern "system" {
        fn ChoosePixelFormat(hdc: *mut c_void, ppfd: *const PIXELFORMATDESCRIPTOR) -> c_int;
        fn SetPixelFormat(
            hdc: *mut c_void,
            format: c_int,
            ppfd: *const PIXELFORMATDESCRIPTOR,
        ) -> c_int;
    }

    #[link(name = "opengl32")]
    extern "system" {
        fn wglCreateContext(hdc: *mut c_void) -> *mut c_void;
        fn wglDeleteContext(hglrc: *mut c_void) -> c_int;
        fn wglMakeCurrent(hdc: *mut c_void, hglrc: *mut c_void) -> c_int;
        pub fn wglGetProcAddress(lpszProc: *const c_char) -> *const c_void;
        fn glGenTextures(n: c_int, textures: *mut c_uint);
        fn glDeleteTextures(n: c_int, textures: *const c_uint);
        fn glBindTexture(target: c_uint, texture: c_uint);
        fn glTexParameteri(target: c_uint, pname: c_uint, param: c_int);
        fn glTexImage2D(
            target: c_uint,
            level: c_int,
            internalformat: c_int,
            width: c_int,
            height: c_int,
            border: c_int,
            format: c_uint,
            ty: c_uint,
            pixels: *const c_void,
        );
        fn glReadPixels(
            x: c_int,
            y: c_int,
            width: c_int,
            height: c_int,
            format: c_uint,
            ty: c_uint,
            pixels: *mut c_void,
        );
    }

    #[link(name = "kernel32")]
    extern "system" {
        fn GetModuleHandleA(lpModuleName: *const c_char) -> *mut c_void;
        fn GetProcAddress(hModule: *mut c_void, lpProcName: *const c_char) -> *const c_void;
    }

    type GlGenFramebuffersFn = unsafe extern "system" fn(c_int, *mut c_uint);
    type GlDeleteFramebuffersFn = unsafe extern "system" fn(c_int, *const c_uint);
    type GlBindFramebufferFn = unsafe extern "system" fn(c_uint, c_uint);
    type GlFramebufferTexture2DFn = unsafe extern "system" fn(c_uint, c_uint, c_uint, c_uint, c_int);
    type GlGenRenderbuffersFn = unsafe extern "system" fn(c_int, *mut c_uint);
    type GlDeleteRenderbuffersFn = unsafe extern "system" fn(c_int, *const c_uint);
    type GlBindRenderbufferFn = unsafe extern "system" fn(c_uint, c_uint);
    type GlRenderbufferStorageFn = unsafe extern "system" fn(c_uint, c_uint, c_int, c_int);
    type GlFramebufferRenderbufferFn = unsafe extern "system" fn(c_uint, c_uint, c_uint, c_uint);

    /// Resolve um símbolo OpenGL via WGL ou `opengl32.dll`.
    ///
    /// # Safety
    /// `sym` deve ser nulo ou uma string C terminada em NUL válida.
    pub unsafe extern "C" fn get_proc_address(sym: *const c_char) -> *const c_void {
        if sym.is_null() {
            return ptr::null();
        }
        let p = wglGetProcAddress(sym);
        // Alguns drivers WGL também sinalizam falha com 1, 2, 3 ou -1.
        if !matches!(p as isize, -1..=3) {
            return p;
        }
        let gl_mod = GetModuleHandleA(c"opengl32.dll".as_ptr());
        if !gl_mod.is_null() {
            let res = GetProcAddress(gl_mod, sym);
            #[cfg(test)]
            if res.is_null() {
                eprintln!("[GL_PROC_NULL] {:?}", std::ffi::CStr::from_ptr(sym));
            }
            return res;
        }
        ptr::null()
    }

    pub struct GlOffscreen {
        hwnd: *mut c_void,
        hdc: *mut c_void,
        hglrc: *mut c_void,
        pub fbo: c_uint,
        color_tex: c_uint,
        depth_rbo: c_uint,
        width: u32,
        height: u32,
        gl_bind_framebuffer: Option<GlBindFramebufferFn>,
        gl_delete_framebuffers: Option<GlDeleteFramebuffersFn>,
        gl_delete_renderbuffers: Option<GlDeleteRenderbuffersFn>,
        gl_framebuffer_texture2d: Option<GlFramebufferTexture2DFn>,
        gl_bind_renderbuffer: Option<GlBindRenderbufferFn>,
        gl_renderbuffer_storage: Option<GlRenderbufferStorageFn>,
        gl_framebuffer_renderbuffer: Option<GlFramebufferRenderbufferFn>,
    }

    impl GlOffscreen {
        pub fn new(width: u32, height: u32, core: Option<(u32, u32)>) -> Option<Self> {
            unsafe {
                let class_name = CString::new("STATIC").ok()?;
                let win_name = CString::new("UniversalEmuGL").ok()?;
                let hwnd = CreateWindowExA(
                    0,
                    class_name.as_ptr(),
                    win_name.as_ptr(),
                    0,
                    0,
                    0,
                    width.max(64) as c_int,
                    height.max(64) as c_int,
                    ptr::null_mut(),
                    ptr::null_mut(),
                    ptr::null_mut(),
                    ptr::null_mut(),
                );
                if hwnd.is_null() {
                    return None;
                }
                let hdc = GetDC(hwnd);
                if hdc.is_null() {
                    DestroyWindow(hwnd);
                    return None;
                }

                let pfd = PIXELFORMATDESCRIPTOR {
                    nSize: std::mem::size_of::<PIXELFORMATDESCRIPTOR>() as u16,
                    nVersion: 1,
                    dwFlags: 0x00000004 | 0x00000020 | 0x00000001, // DRAW_TO_WINDOW | SUPPORT_OPENGL | DOUBLEBUFFER
                    iPixelType: 0,
                    cColorBits: 32,
                    cRedBits: 0,
                    cRedShift: 0,
                    cGreenBits: 0,
                    cGreenShift: 0,
                    cBlueBits: 0,
                    cBlueShift: 0,
                    cAlphaBits: 8,
                    cAlphaShift: 0,
                    cAccumBits: 0,
                    cAccumRedBits: 0,
                    cAccumGreenBits: 0,
                    cAccumBlueBits: 0,
                    cAccumAlphaBits: 0,
                    cDepthBits: 24,
                    cStencilBits: 8,
                    cAuxBuffers: 0,
                    iLayerType: 0,
                    bReserved: 0,
                    dwLayerMask: 0,
                    dwVisibleMask: 0,
                    dwDamageMask: 0,
                };

                let fmt = ChoosePixelFormat(hdc, &pfd);
                if fmt == 0 || SetPixelFormat(hdc, fmt, &pfd) == 0 {
                    ReleaseDC(hwnd, hdc);
                    DestroyWindow(hwnd);
                    return None;
                }

                let legacy_ctx = wglCreateContext(hdc);
                if legacy_ctx.is_null() || wglMakeCurrent(hdc, legacy_ctx) == 0 {
                    if !legacy_ctx.is_null() {
                        wglDeleteContext(legacy_ctx);
                    }
                    ReleaseDC(hwnd, hdc);
                    DestroyWindow(hwnd);
                    return None;
                }

                // Tenta promover o contexto para OpenGL 4.5 / 3.3 moderno via wglCreateContextAttribsARB
                type WglCreateContextAttribsArbFn =
                    unsafe extern "system" fn(*mut c_void, *mut c_void, *const c_int) -> *mut c_void;
                let mut hglrc = legacy_ctx;
                let arb_ptr = wglGetProcAddress(c"wglCreateContextAttribsARB".as_ptr());
                if !arb_ptr.is_null() {
                    let create_attribs: WglCreateContextAttribsArbFn = std::mem::transmute(arb_ptr);
                    for (maj, min) in [(4, 5), (4, 3), (3, 3)] {
                        // WGL_CONTEXT_MAJOR_VERSION_ARB=0x2091, MINOR=0x2092, PROFILE_MASK=0x9126 (COMPAT=2)
                        let attribs: [c_int; 7] = [0x2091, maj, 0x2092, min, 0x9126, 2, 0];
                        let modern = create_attribs(hdc, ptr::null_mut(), attribs.as_ptr());
                        if !modern.is_null() && wglMakeCurrent(hdc, modern) != 0 {
                            wglDeleteContext(legacy_ctx);
                            hglrc = modern;
                            break;
                        } else if !modern.is_null() {
                            wglDeleteContext(modern);
                        }
                    }
                }

                macro_rules! load_gl {
                    ($name:literal, $ty:ty) => {{
                        let p = get_proc_address($name.as_ptr() as *const c_char);
                        if p.is_null() { None } else { Some(std::mem::transmute::<*const c_void, $ty>(p)) }
                    }};
                }

                if let Some((major, minor)) = core {
                    type CreateContext = unsafe extern "system" fn(
                        *mut c_void, *mut c_void, *const c_int,
                    ) -> *mut c_void;
                    let create = load_gl!(b"wglCreateContextAttribsARB\0", CreateContext);
                    let mut requested = ptr::null_mut();
                    for (maj, min) in [(4, 5), (4, 3), (major as c_int, minor as c_int)] {
                        if maj < major as c_int || (maj == major as c_int && min < minor as c_int) {
                            continue;
                        }
                        let attrs = [
                            0x2091, maj, // WGL_CONTEXT_MAJOR_VERSION_ARB
                            0x2092, min, // WGL_CONTEXT_MINOR_VERSION_ARB
                            0x9126, 1,   // WGL_CONTEXT_PROFILE_MASK_ARB, CORE_PROFILE_BIT
                            0,
                        ];
                        let cand = create.map_or(ptr::null_mut(), |f| {
                            f(hdc, ptr::null_mut(), attrs.as_ptr())
                        });
                        if !cand.is_null() {
                            requested = cand;
                            break;
                        }
                    }
                    wglMakeCurrent(ptr::null_mut(), ptr::null_mut());
                    wglDeleteContext(hglrc);
                    if requested.is_null() || wglMakeCurrent(hdc, requested) == 0 {
                        if !requested.is_null() {
                            wglDeleteContext(requested);
                        }
                        ReleaseDC(hwnd, hdc);
                        DestroyWindow(hwnd);
                        return None;
                    }
                    hglrc = requested;
                }

                let gl_gen_fb = load_gl!(b"glGenFramebuffers\0", GlGenFramebuffersFn);
                let gl_del_fb = load_gl!(b"glDeleteFramebuffers\0", GlDeleteFramebuffersFn);
                let gl_bind_fb = load_gl!(b"glBindFramebuffer\0", GlBindFramebufferFn);
                let gl_fb_tex = load_gl!(b"glFramebufferTexture2D\0", GlFramebufferTexture2DFn);
                let gl_gen_rb = load_gl!(b"glGenRenderbuffers\0", GlGenRenderbuffersFn);
                let gl_del_rb = load_gl!(b"glDeleteRenderbuffers\0", GlDeleteRenderbuffersFn);
                let gl_bind_rb = load_gl!(b"glBindRenderbuffer\0", GlBindRenderbufferFn);
                let gl_rb_store = load_gl!(b"glRenderbufferStorage\0", GlRenderbufferStorageFn);
                let gl_fb_rb = load_gl!(b"glFramebufferRenderbuffer\0", GlFramebufferRenderbufferFn);

                let mut fbo = 0u32;
                let mut color_tex = 0u32;
                let mut depth_rbo = 0u32;

                if let (Some(gen_fb), Some(gen_rb)) = (gl_gen_fb, gl_gen_rb) {
                    gen_fb(1, &mut fbo);
                    glGenTextures(1, &mut color_tex);
                    gen_rb(1, &mut depth_rbo);
                }

                let mut ctx = Self {
                    hwnd,
                    hdc,
                    hglrc,
                    fbo,
                    color_tex,
                    depth_rbo,
                    width: 0,
                    height: 0,
                    gl_bind_framebuffer: gl_bind_fb,
                    gl_delete_framebuffers: gl_del_fb,
                    gl_delete_renderbuffers: gl_del_rb,
                    gl_framebuffer_texture2d: gl_fb_tex,
                    gl_bind_renderbuffer: gl_bind_rb,
                    gl_renderbuffer_storage: gl_rb_store,
                    gl_framebuffer_renderbuffer: gl_fb_rb,
                };
                if !ctx.ensure_size(width.max(640), height.max(480)) {
                    return None;
                }
                Some(ctx)
            }
        }

        pub fn ensure_size(&mut self, w: u32, h: u32) -> bool {
            if w == 0 || h == 0 || w > 16384 || h > 16384 || self.fbo == 0 {
                return false;
            }
            if self.width >= w && self.height >= h {
                return true;
            }
            let (w, h) = (w.max(self.width), h.max(self.height));
            unsafe {
                if let (
                    Some(bind_fb),
                    Some(fb_tex),
                    Some(bind_rb),
                    Some(rb_store),
                    Some(fb_rb),
                ) = (
                    self.gl_bind_framebuffer,
                    self.gl_framebuffer_texture2d,
                    self.gl_bind_renderbuffer,
                    self.gl_renderbuffer_storage,
                    self.gl_framebuffer_renderbuffer,
                ) {
                    bind_fb(GL_FRAMEBUFFER, self.fbo);
                    glBindTexture(GL_TEXTURE_2D, self.color_tex);
                    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
                    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
                    glTexImage2D(
                        GL_TEXTURE_2D,
                        0,
                        GL_RGBA as c_int,
                        w as c_int,
                        h as c_int,
                        0,
                        GL_RGBA,
                        GL_UNSIGNED_BYTE,
                        ptr::null(),
                    );
                    fb_tex(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, self.color_tex, 0);

                    bind_rb(GL_RENDERBUFFER, self.depth_rbo);
                    rb_store(GL_RENDERBUFFER, GL_DEPTH24_STENCIL8, w as c_int, h as c_int);
                    fb_rb(GL_FRAMEBUFFER, GL_DEPTH_STENCIL_ATTACHMENT, GL_RENDERBUFFER, self.depth_rbo);
                    type CheckStatus = unsafe extern "system" fn(c_uint) -> c_uint;
                    let check = get_proc_address(c"glCheckFramebufferStatus".as_ptr());
                    if check.is_null() || std::mem::transmute::<*const c_void, CheckStatus>(check)(GL_FRAMEBUFFER) != 0x8CD5 {
                        return false;
                    }
                    self.width = w;
                    self.height = h;
                    return true;
                }
            }
            false
        }

        pub fn fits(&self, w: u32, h: u32) -> bool {
            w <= self.width && h <= self.height
        }

        pub fn read_rgba(&mut self, width: u32, height: u32, flip_y: bool, dst: &mut Vec<u8>) {
            let byte_len = (width as usize) * (height as usize) * 4;
            if dst.len() != byte_len {
                dst.resize(byte_len, 0);
            }
            unsafe {
                if let Some(bind_fb) = self.gl_bind_framebuffer {
                    bind_fb(GL_FRAMEBUFFER, self.fbo);
                }
                glReadPixels(
                    0,
                    0,
                    width as c_int,
                    height as c_int,
                    GL_RGBA,
                    GL_UNSIGNED_BYTE,
                    dst.as_mut_ptr() as *mut c_void,
                );
            }
            if flip_y && height > 1 {
                flip_rgba_rows(dst, width, height);
            }
        }
    }

    impl Drop for GlOffscreen {
        fn drop(&mut self) {
            unsafe {
                if self.fbo != 0 {
                    if let Some(del_fb) = self.gl_delete_framebuffers {
                        del_fb(1, &self.fbo);
                    }
                }
                if self.color_tex != 0 {
                    glDeleteTextures(1, &self.color_tex);
                }
                if self.depth_rbo != 0 {
                    if let Some(del_rb) = self.gl_delete_renderbuffers {
                        del_rb(1, &self.depth_rbo);
                    }
                }
                wglMakeCurrent(ptr::null_mut(), ptr::null_mut());
                wglDeleteContext(self.hglrc);
                ReleaseDC(self.hwnd, self.hdc);
                DestroyWindow(self.hwnd);
            }
        }
    }

    #[cfg(test)]
    mod tests {
        use super::*;

        #[test]
        #[ignore = "Requer driver WGL com suporte a OpenGL 4.5"]
        fn core_profile_preserves_rendered_frame() {
            #[link(name = "opengl32")]
            extern "system" {
                fn glClearColor(r: f32, g: f32, b: f32, a: f32);
                fn glClear(mask: u32);
                fn glGetIntegerv(name: u32, value: *mut i32);
            }
            let mut gl = GlOffscreen::new(640, 480, Some((4, 5))).expect("OpenGL 4.5 Core");
            let mut profile = 0;
            unsafe { glGetIntegerv(0x9126, &mut profile) };
            assert_ne!(profile & 1, 0);
            assert!(gl.ensure_size(1920, 1080));
            unsafe {
                glClearColor(1.0, 0.0, 0.0, 1.0);
                glClear(0x4000);
            }
            assert!(gl.ensure_size(1280, 720));
            let mut pixels = Vec::new();
            gl.read_rgba(1280, 720, true, &mut pixels);
            assert_eq!(pixels.len(), 1280 * 720 * 4);
            assert!(pixels.as_chunks::<4>().0.iter().all(|p| *p == [255, 0, 0, 255]));
        }
    }
}

#[cfg(any(target_os = "android", target_os = "linux"))]
#[allow(non_camel_case_types, clippy::upper_case_acronyms)]
mod egl_offscreen {
    use super::*;
    use std::ffi::CStr;
    use std::ptr;
    use std::sync::OnceLock;

    type EGLDisplay = *mut c_void;
    type EGLConfig = *mut c_void;
    type EGLContext = *mut c_void;
    type EGLSurface = *mut c_void;
    type EGLNativeDisplayType = *mut c_void;
    type EGLint = i32;
    type EGLBoolean = c_uint;
    type EGLenum = c_uint;

    const EGL_FALSE: EGLBoolean = 0;
    const EGL_DEFAULT_DISPLAY: EGLNativeDisplayType = ptr::null_mut();
    const EGL_NO_DISPLAY: EGLDisplay = ptr::null_mut();
    const EGL_NO_CONTEXT: EGLContext = ptr::null_mut();
    const EGL_NO_SURFACE: EGLSurface = ptr::null_mut();

    const EGL_ALPHA_SIZE: EGLint = 0x3021;
    const EGL_BLUE_SIZE: EGLint = 0x3022;
    const EGL_GREEN_SIZE: EGLint = 0x3023;
    const EGL_RED_SIZE: EGLint = 0x3024;
    const EGL_SURFACE_TYPE: EGLint = 0x3033;
    const EGL_NONE: EGLint = 0x3038;
    const EGL_RENDERABLE_TYPE: EGLint = 0x3040;
    const EGL_HEIGHT: EGLint = 0x3056;
    const EGL_WIDTH: EGLint = 0x3057;
    const EGL_CONTEXT_CLIENT_VERSION: EGLint = 0x3098;
    const EGL_CONTEXT_MINOR_VERSION: EGLint = 0x30FB;

    const EGL_PBUFFER_BIT: EGLint = 0x0001;
    const EGL_OPENGL_ES2_BIT: EGLint = 0x0004;
    const EGL_OPENGL_ES3_BIT: EGLint = 0x0040;
    const EGL_OPENGL_ES_API: EGLenum = 0x30A0;

    const GL_VENDOR: c_uint = 0x1F00;
    const GL_RENDERER: c_uint = 0x1F01;
    const GL_VERSION: c_uint = 0x1F02;
    const GL_RGBA: c_uint = 0x1908;
    const GL_UNSIGNED_BYTE: c_uint = 0x1401;
    const GL_TEXTURE_2D: c_uint = 0x0DE1;
    const GL_FRAMEBUFFER: c_uint = 0x8D40;
    const GL_RENDERBUFFER: c_uint = 0x8D41;
    const GL_COLOR_ATTACHMENT0: c_uint = 0x8CE0;
    const GL_DEPTH_ATTACHMENT: c_uint = 0x8D00;
    const GL_STENCIL_ATTACHMENT: c_uint = 0x8D20;
    const GL_DEPTH_STENCIL_ATTACHMENT: c_uint = 0x821A;
    const GL_DEPTH24_STENCIL8: c_uint = 0x88F0;
    const GL_DEPTH_COMPONENT16: c_uint = 0x81A5;
    const GL_FRAMEBUFFER_COMPLETE: c_uint = 0x8CD5;
    const GL_TEXTURE_MIN_FILTER: c_uint = 0x2801;
    const GL_TEXTURE_MAG_FILTER: c_uint = 0x2800;
    const GL_NEAREST: c_int = 0x2600;

    type EglGetProcAddressFn = unsafe extern "C" fn(*const c_char) -> *const c_void;
    type EglGetErrorFn = unsafe extern "C" fn() -> EGLint;
    type EglGetDisplayFn = unsafe extern "C" fn(EGLNativeDisplayType) -> EGLDisplay;
    type EglInitializeFn = unsafe extern "C" fn(EGLDisplay, *mut EGLint, *mut EGLint) -> EGLBoolean;
    type EglTerminateFn = unsafe extern "C" fn(EGLDisplay) -> EGLBoolean;
    type EglBindApiFn = unsafe extern "C" fn(EGLenum) -> EGLBoolean;
    type EglChooseConfigFn = unsafe extern "C" fn(
        EGLDisplay,
        *const EGLint,
        *mut EGLConfig,
        EGLint,
        *mut EGLint,
    ) -> EGLBoolean;
    type EglCreatePbufferSurfaceFn =
        unsafe extern "C" fn(EGLDisplay, EGLConfig, *const EGLint) -> EGLSurface;
    type EglDestroySurfaceFn = unsafe extern "C" fn(EGLDisplay, EGLSurface) -> EGLBoolean;
    type EglCreateContextFn =
        unsafe extern "C" fn(EGLDisplay, EGLConfig, EGLContext, *const EGLint) -> EGLContext;
    type EglDestroyContextFn = unsafe extern "C" fn(EGLDisplay, EGLContext) -> EGLBoolean;
    type EglMakeCurrentFn =
        unsafe extern "C" fn(EGLDisplay, EGLSurface, EGLSurface, EGLContext) -> EGLBoolean;

    type GlGetStringFn = unsafe extern "C" fn(c_uint) -> *const c_char;
    type GlGenTexturesFn = unsafe extern "C" fn(c_int, *mut c_uint);
    type GlDeleteTexturesFn = unsafe extern "C" fn(c_int, *const c_uint);
    type GlBindTextureFn = unsafe extern "C" fn(c_uint, c_uint);
    type GlTexParameteriFn = unsafe extern "C" fn(c_uint, c_uint, c_int);
    type GlTexImage2DFn = unsafe extern "C" fn(
        c_uint,
        c_int,
        c_int,
        c_int,
        c_int,
        c_int,
        c_uint,
        c_uint,
        *const c_void,
    );
    type GlReadPixelsFn =
        unsafe extern "C" fn(c_int, c_int, c_int, c_int, c_uint, c_uint, *mut c_void);
    type GlGenFramebuffersFn = unsafe extern "C" fn(c_int, *mut c_uint);
    type GlDeleteFramebuffersFn = unsafe extern "C" fn(c_int, *const c_uint);
    type GlBindFramebufferFn = unsafe extern "C" fn(c_uint, c_uint);
    type GlFramebufferTexture2DFn = unsafe extern "C" fn(c_uint, c_uint, c_uint, c_uint, c_int);
    type GlGenRenderbuffersFn = unsafe extern "C" fn(c_int, *mut c_uint);
    type GlDeleteRenderbuffersFn = unsafe extern "C" fn(c_int, *const c_uint);
    type GlBindRenderbufferFn = unsafe extern "C" fn(c_uint, c_uint);
    type GlRenderbufferStorageFn = unsafe extern "C" fn(c_uint, c_uint, c_int, c_int);
    type GlFramebufferRenderbufferFn = unsafe extern "C" fn(c_uint, c_uint, c_uint, c_uint);
    type GlCheckFramebufferStatusFn = unsafe extern "C" fn(c_uint) -> c_uint;

    struct EglLibs {
        _egl: libloading::Library,
        gl_libs: Vec<libloading::Library>,
        egl_get_proc_address: EglGetProcAddressFn,
        egl_get_error: Option<EglGetErrorFn>,
        egl_get_display: EglGetDisplayFn,
        egl_initialize: EglInitializeFn,
        egl_terminate: EglTerminateFn,
        egl_bind_api: Option<EglBindApiFn>,
        egl_choose_config: EglChooseConfigFn,
        egl_create_pbuffer_surface: EglCreatePbufferSurfaceFn,
        egl_destroy_surface: EglDestroySurfaceFn,
        egl_create_context: EglCreateContextFn,
        egl_destroy_context: EglDestroyContextFn,
        egl_make_current: EglMakeCurrentFn,
    }

    static EGL_LIBS: OnceLock<Option<EglLibs>> = OnceLock::new();

    #[cfg(target_os = "android")]
    const EGL_LIB_CANDIDATES: &[&str] = &["libEGL.so"];
    #[cfg(target_os = "linux")]
    const EGL_LIB_CANDIDATES: &[&str] = &["libEGL.so.1", "libEGL.so"];

    unsafe fn load_first_library(candidates: &[&str]) -> Option<libloading::Library> {
        for name in candidates {
            if let Ok(lib) = libloading::Library::new(name) {
                return Some(lib);
            }
        }
        None
    }

    unsafe fn load_gl_libraries() -> Vec<libloading::Library> {
        let mut libs = Vec::new();
        #[cfg(target_os = "android")]
        {
            if let Some(v3) = load_first_library(&["libGLESv3.so"]) {
                libs.push(v3);
            } else {
                log::warn!("egl_offscreen: libGLESv3.so unavailable, falling back to libGLESv2.so");
            }
            if let Some(v2) = load_first_library(&["libGLESv2.so"]) {
                libs.push(v2);
            }
        }
        #[cfg(target_os = "linux")]
        {
            if let Some(gles) =
                load_first_library(&["libGLESv2.so.2", "libGLESv2.so", "libGLESv3.so"])
            {
                libs.push(gles);
            } else {
                log::warn!(
                    "egl_offscreen: libGLESv2.so.2/libGLESv2.so unavailable, trying libGL.so.1 fallback"
                );
            }
            if let Some(gl) = load_first_library(&["libGL.so.1", "libGL.so"]) {
                libs.push(gl);
            }
        }
        libs
    }

    fn egl_libs() -> Option<&'static EglLibs> {
        EGL_LIBS
            .get_or_init(|| unsafe {
                let Some(egl) = load_first_library(EGL_LIB_CANDIDATES) else {
                    log::warn!(
                        "egl_offscreen: failed to load EGL library (tried {:?})",
                        EGL_LIB_CANDIDATES
                    );
                    return None;
                };
                let gl_libs = load_gl_libraries();
                if gl_libs.is_empty() {
                    log::warn!("egl_offscreen: failed to load any GLES/GL library");
                    return None;
                }

                let egl_get_proc_address = *egl.get::<EglGetProcAddressFn>(b"eglGetProcAddress\0").ok()?;
                let egl_get_error = egl.get::<EglGetErrorFn>(b"eglGetError\0").ok().map(|s| *s);
                let egl_get_display = *egl.get::<EglGetDisplayFn>(b"eglGetDisplay\0").ok()?;
                let egl_initialize = *egl.get::<EglInitializeFn>(b"eglInitialize\0").ok()?;
                let egl_terminate = *egl.get::<EglTerminateFn>(b"eglTerminate\0").ok()?;
                let egl_bind_api = egl.get::<EglBindApiFn>(b"eglBindAPI\0").ok().map(|s| *s);
                let egl_choose_config = *egl.get::<EglChooseConfigFn>(b"eglChooseConfig\0").ok()?;
                let egl_create_pbuffer_surface = *egl
                    .get::<EglCreatePbufferSurfaceFn>(b"eglCreatePbufferSurface\0")
                    .ok()?;
                let egl_destroy_surface = *egl
                    .get::<EglDestroySurfaceFn>(b"eglDestroySurface\0")
                    .ok()?;
                let egl_create_context = *egl
                    .get::<EglCreateContextFn>(b"eglCreateContext\0")
                    .ok()?;
                let egl_destroy_context = *egl
                    .get::<EglDestroyContextFn>(b"eglDestroyContext\0")
                    .ok()?;
                let egl_make_current = *egl.get::<EglMakeCurrentFn>(b"eglMakeCurrent\0").ok()?;

                Some(EglLibs {
                    _egl: egl,
                    gl_libs,
                    egl_get_proc_address,
                    egl_get_error,
                    egl_get_display,
                    egl_initialize,
                    egl_terminate,
                    egl_bind_api,
                    egl_choose_config,
                    egl_create_pbuffer_surface,
                    egl_destroy_surface,
                    egl_create_context,
                    egl_destroy_context,
                    egl_make_current,
                })
            })
            .as_ref()
    }

    unsafe fn egl_err(libs: &EglLibs) -> EGLint {
        libs.egl_get_error.map_or(0, |f| f())
    }

    unsafe fn query_gl_string(get_string: Option<GlGetStringFn>, name: c_uint) -> String {
        let Some(f) = get_string else {
            return String::from("<unavailable>");
        };
        let ptr = f(name);
        if ptr.is_null() {
            return String::from("<null>");
        }
        CStr::from_ptr(ptr).to_string_lossy().into_owned()
    }

    /// Resolve um símbolo OpenGL/OpenGL ES via `eglGetProcAddress` com fallback para `dlsym`
    /// nas bibliotecas GLES/GL carregadas (`libGLESv3.so`/`libGLESv2.so` no Android,
    /// `libGLESv2.so.2`/`libGLESv2.so`/`libGL.so.1` no Linux).
    ///
    /// # Safety
    /// `sym` deve ser nulo ou uma string C terminada em NUL válida.
    pub unsafe extern "C" fn get_proc_address(sym: *const c_char) -> *const c_void {
        if sym.is_null() {
            return ptr::null();
        }
        let Some(libs) = egl_libs() else {
            return ptr::null();
        };
        let p = (libs.egl_get_proc_address)(sym);
        if !p.is_null() {
            return p;
        }
        let name_bytes = CStr::from_ptr(sym).to_bytes_with_nul();
        for lib in &libs.gl_libs {
            if let Ok(func) = lib.get::<unsafe extern "C" fn()>(name_bytes) {
                let ptr = (*func) as *const c_void;
                if !ptr.is_null() {
                    return ptr;
                }
            }
        }
        ptr::null()
    }

    struct GlesFns {
        get_string: Option<GlGetStringFn>,
        gen_textures: GlGenTexturesFn,
        delete_textures: GlDeleteTexturesFn,
        bind_texture: GlBindTextureFn,
        tex_parameteri: GlTexParameteriFn,
        tex_image2d: GlTexImage2DFn,
        read_pixels: GlReadPixelsFn,
        gen_framebuffers: GlGenFramebuffersFn,
        delete_framebuffers: GlDeleteFramebuffersFn,
        bind_framebuffer: GlBindFramebufferFn,
        framebuffer_texture2d: GlFramebufferTexture2DFn,
        gen_renderbuffers: GlGenRenderbuffersFn,
        delete_renderbuffers: GlDeleteRenderbuffersFn,
        bind_renderbuffer: GlBindRenderbufferFn,
        renderbuffer_storage: GlRenderbufferStorageFn,
        framebuffer_renderbuffer: GlFramebufferRenderbufferFn,
        check_framebuffer_status: GlCheckFramebufferStatusFn,
    }

    impl GlesFns {
        unsafe fn load() -> Option<Self> {
            macro_rules! load_gles {
                ($name:literal, $ty:ty) => {{
                    let p = get_proc_address($name.as_ptr() as *const c_char);
                    if p.is_null() {
                        log::warn!(
                            "egl_offscreen: missing required GLES symbol {:?}",
                            CStr::from_bytes_with_nul($name)
                        );
                        return None;
                    }
                    std::mem::transmute::<*const c_void, $ty>(p)
                }};
            }

            let get_string_ptr = get_proc_address(b"glGetString\0".as_ptr() as *const c_char);
            let get_string = if get_string_ptr.is_null() {
                None
            } else {
                Some(std::mem::transmute::<*const c_void, GlGetStringFn>(get_string_ptr))
            };

            Some(Self {
                get_string,
                gen_textures: load_gles!(b"glGenTextures\0", GlGenTexturesFn),
                delete_textures: load_gles!(b"glDeleteTextures\0", GlDeleteTexturesFn),
                bind_texture: load_gles!(b"glBindTexture\0", GlBindTextureFn),
                tex_parameteri: load_gles!(b"glTexParameteri\0", GlTexParameteriFn),
                tex_image2d: load_gles!(b"glTexImage2D\0", GlTexImage2DFn),
                read_pixels: load_gles!(b"glReadPixels\0", GlReadPixelsFn),
                gen_framebuffers: load_gles!(b"glGenFramebuffers\0", GlGenFramebuffersFn),
                delete_framebuffers: load_gles!(b"glDeleteFramebuffers\0", GlDeleteFramebuffersFn),
                bind_framebuffer: load_gles!(b"glBindFramebuffer\0", GlBindFramebufferFn),
                framebuffer_texture2d: load_gles!(
                    b"glFramebufferTexture2D\0",
                    GlFramebufferTexture2DFn
                ),
                gen_renderbuffers: load_gles!(b"glGenRenderbuffers\0", GlGenRenderbuffersFn),
                delete_renderbuffers: load_gles!(
                    b"glDeleteRenderbuffers\0",
                    GlDeleteRenderbuffersFn
                ),
                bind_renderbuffer: load_gles!(b"glBindRenderbuffer\0", GlBindRenderbufferFn),
                renderbuffer_storage: load_gles!(
                    b"glRenderbufferStorage\0",
                    GlRenderbufferStorageFn
                ),
                framebuffer_renderbuffer: load_gles!(
                    b"glFramebufferRenderbuffer\0",
                    GlFramebufferRenderbufferFn
                ),
                check_framebuffer_status: load_gles!(
                    b"glCheckFramebufferStatus\0",
                    GlCheckFramebufferStatusFn
                ),
            })
        }
    }

    pub struct GlOffscreen {
        display: EGLDisplay,
        surface: EGLSurface,
        context: EGLContext,
        pub fbo: c_uint,
        color_tex: c_uint,
        depth_rbo: c_uint,
        width: u32,
        height: u32,
        gl: GlesFns,
    }

    impl GlOffscreen {
        pub fn new(width: u32, height: u32, core: Option<(u32, u32)>) -> Option<Self> {
            let libs = egl_libs()?;
            unsafe {
                let display = (libs.egl_get_display)(EGL_DEFAULT_DISPLAY);
                if display == EGL_NO_DISPLAY {
                    let err = egl_err(libs);
                    log::warn!(
                        "egl_offscreen: eglGetDisplay failed (eglGetError=0x{:04x} {})",
                        err,
                        egl_error_name(err)
                    );
                    return None;
                }
                let mut egl_major: EGLint = 0;
                let mut egl_minor: EGLint = 0;
                if (libs.egl_initialize)(display, &mut egl_major, &mut egl_minor) == EGL_FALSE {
                    let err = egl_err(libs);
                    log::warn!(
                        "egl_offscreen: eglInitialize failed (eglGetError=0x{:04x} {})",
                        err,
                        egl_error_name(err)
                    );
                    return None;
                }
                if let Some(bind_api) = libs.egl_bind_api {
                    if bind_api(EGL_OPENGL_ES_API) == EGL_FALSE {
                        let err = egl_err(libs);
                        log::warn!(
                            "egl_offscreen: eglBindAPI(EGL_OPENGL_ES_API) failed (eglGetError=0x{:04x} {})",
                            err,
                            egl_error_name(err)
                        );
                    }
                }

                let choose_cfg = |renderable_bit: EGLint| -> Option<EGLConfig> {
                    let attribs = [
                        EGL_SURFACE_TYPE,
                        EGL_PBUFFER_BIT,
                        EGL_RENDERABLE_TYPE,
                        renderable_bit,
                        EGL_RED_SIZE,
                        8,
                        EGL_GREEN_SIZE,
                        8,
                        EGL_BLUE_SIZE,
                        8,
                        EGL_ALPHA_SIZE,
                        8,
                        EGL_NONE,
                    ];
                    let mut cfg: EGLConfig = ptr::null_mut();
                    let mut num_cfg: EGLint = 0;
                    let ok = (libs.egl_choose_config)(
                        display,
                        attribs.as_ptr(),
                        &mut cfg,
                        1,
                        &mut num_cfg,
                    );
                    if ok != EGL_FALSE && num_cfg > 0 && !cfg.is_null() {
                        Some(cfg)
                    } else {
                        None
                    }
                };

                let prefer_es3 = !matches!(core, Some((2, _)));
                let (config, is_es3_cfg) = if prefer_es3 {
                    if let Some(cfg) = choose_cfg(EGL_OPENGL_ES3_BIT) {
                        (cfg, true)
                    } else if let Some(cfg) = choose_cfg(EGL_OPENGL_ES2_BIT) {
                        let err = egl_err(libs);
                        log::warn!(
                            "egl_offscreen: ES3 EGLConfig unavailable (eglGetError=0x{:04x} {}), falling back to ES2 config",
                            err,
                            egl_error_name(err)
                        );
                        (cfg, false)
                    } else {
                        let err = egl_err(libs);
                        log::warn!(
                            "egl_offscreen: eglChooseConfig failed for ES3 and ES2 (eglGetError=0x{:04x} {})",
                            err,
                            egl_error_name(err)
                        );
                        (libs.egl_terminate)(display);
                        return None;
                    }
                } else if let Some(cfg) = choose_cfg(EGL_OPENGL_ES2_BIT) {
                    (cfg, false)
                } else if let Some(cfg) = choose_cfg(EGL_OPENGL_ES3_BIT) {
                    (cfg, true)
                } else {
                    let err = egl_err(libs);
                    log::warn!(
                        "egl_offscreen: eglChooseConfig failed for ES2 and ES3 (eglGetError=0x{:04x} {})",
                        err,
                        egl_error_name(err)
                    );
                    (libs.egl_terminate)(display);
                    return None;
                };

                let pbuffer_attribs = [EGL_WIDTH, 1, EGL_HEIGHT, 1, EGL_NONE];
                let mut surface =
                    (libs.egl_create_pbuffer_surface)(display, config, pbuffer_attribs.as_ptr());
                if surface == EGL_NO_SURFACE {
                    let err = egl_err(libs);
                    log::warn!(
                        "egl_offscreen: eglCreatePbufferSurface failed (eglGetError=0x{:04x} {})",
                        err,
                        egl_error_name(err)
                    );
                    (libs.egl_terminate)(display);
                    return None;
                }

                let mut context = EGL_NO_CONTEXT;
                let mut gles_profile = String::from("GLES 2.0");
                let mut used_es2_fallback = false;

                if is_es3_cfg {
                    if let Some((maj, min)) = core {
                        if maj >= 3 && min > 0 {
                            let attrs = [
                                EGL_CONTEXT_CLIENT_VERSION,
                                maj as EGLint,
                                EGL_CONTEXT_MINOR_VERSION,
                                min as EGLint,
                                EGL_NONE,
                            ];
                            context = (libs.egl_create_context)(
                                display,
                                config,
                                EGL_NO_CONTEXT,
                                attrs.as_ptr(),
                            );
                            if context != EGL_NO_CONTEXT {
                                gles_profile = format!("GLES {}.{}", maj, min);
                            } else {
                                let err = egl_err(libs);
                                log::warn!(
                                    "egl_offscreen: GLES {}.{} context failed (eglGetError=0x{:04x} {}), retrying GLES 3.0",
                                    maj,
                                    min,
                                    err,
                                    egl_error_name(err)
                                );
                            }
                        }
                    }
                    if context == EGL_NO_CONTEXT {
                        let attrs = [EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE];
                        context = (libs.egl_create_context)(
                            display,
                            config,
                            EGL_NO_CONTEXT,
                            attrs.as_ptr(),
                        );
                        if context != EGL_NO_CONTEXT {
                            gles_profile = String::from("GLES 3.0");
                        } else {
                            let err = egl_err(libs);
                            log::warn!(
                                "egl_offscreen: GLES 3.0 context failed (eglGetError=0x{:04x} {}), falling back to GLES 2.0",
                                err,
                                egl_error_name(err)
                            );
                        }
                    }
                }
                if context == EGL_NO_CONTEXT {
                    let attrs = [EGL_CONTEXT_CLIENT_VERSION, 2, EGL_NONE];
                    context = (libs.egl_create_context)(
                        display,
                        config,
                        EGL_NO_CONTEXT,
                        attrs.as_ptr(),
                    );
                    if context == EGL_NO_CONTEXT && is_es3_cfg {
                        // Alguns drivers exigem EGLConfig explicitamente ES2 ao cair de ES3 -> ES2.
                        if let Some(es2_cfg) = choose_cfg(EGL_OPENGL_ES2_BIT) {
                            let es2_surface = (libs.egl_create_pbuffer_surface)(
                                display,
                                es2_cfg,
                                pbuffer_attribs.as_ptr(),
                            );
                            if es2_surface != EGL_NO_SURFACE {
                                let es2_ctx = (libs.egl_create_context)(
                                    display,
                                    es2_cfg,
                                    EGL_NO_CONTEXT,
                                    attrs.as_ptr(),
                                );
                                if es2_ctx != EGL_NO_CONTEXT {
                                    (libs.egl_destroy_surface)(display, surface);
                                    surface = es2_surface;
                                    context = es2_ctx;
                                } else {
                                    (libs.egl_destroy_surface)(display, es2_surface);
                                }
                            }
                        }
                    }
                    if context != EGL_NO_CONTEXT {
                        used_es2_fallback = prefer_es3;
                        gles_profile = if used_es2_fallback {
                            String::from("GLES 2.0 (fallback)")
                        } else {
                            String::from("GLES 2.0")
                        };
                    }
                }

                if context == EGL_NO_CONTEXT {
                    let err = egl_err(libs);
                    log::warn!(
                        "egl_offscreen: eglCreateContext failed for all GLES versions (eglGetError=0x{:04x} {})",
                        err,
                        egl_error_name(err)
                    );
                    (libs.egl_destroy_surface)(display, surface);
                    (libs.egl_terminate)(display);
                    return None;
                }

                if (libs.egl_make_current)(display, surface, surface, context) == EGL_FALSE {
                    let err = egl_err(libs);
                    log::warn!(
                        "egl_offscreen: eglMakeCurrent failed (eglGetError=0x{:04x} {})",
                        err,
                        egl_error_name(err)
                    );
                    (libs.egl_destroy_context)(display, context);
                    (libs.egl_destroy_surface)(display, surface);
                    (libs.egl_terminate)(display);
                    return None;
                }

                let Some(gl) = GlesFns::load() else {
                    log::warn!("egl_offscreen: GlesFns::load failed after eglMakeCurrent");
                    (libs.egl_make_current)(display, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
                    (libs.egl_destroy_context)(display, context);
                    (libs.egl_destroy_surface)(display, surface);
                    (libs.egl_terminate)(display);
                    return None;
                };

                let gl_vendor = query_gl_string(gl.get_string, GL_VENDOR);
                let gl_renderer = query_gl_string(gl.get_string, GL_RENDERER);
                let gl_version = query_gl_string(gl.get_string, GL_VERSION);
                if used_es2_fallback {
                    log::warn!(
                        "egl_offscreen: initialized {} (EGL {}.{}) | GL_VENDOR='{}' | GL_RENDERER='{}' | GL_VERSION='{}'",
                        gles_profile,
                        egl_major,
                        egl_minor,
                        gl_vendor,
                        gl_renderer,
                        gl_version
                    );
                } else {
                    log::info!(
                        "egl_offscreen: initialized {} (EGL {}.{}) | GL_VENDOR='{}' | GL_RENDERER='{}' | GL_VERSION='{}'",
                        gles_profile,
                        egl_major,
                        egl_minor,
                        gl_vendor,
                        gl_renderer,
                        gl_version
                    );
                }

                let mut fbo = 0u32;
                let mut color_tex = 0u32;
                let mut depth_rbo = 0u32;
                (gl.gen_framebuffers)(1, &mut fbo);
                (gl.gen_textures)(1, &mut color_tex);
                (gl.gen_renderbuffers)(1, &mut depth_rbo);

                let mut ctx = Self {
                    display,
                    surface,
                    context,
                    fbo,
                    color_tex,
                    depth_rbo,
                    width: 0,
                    height: 0,
                    gl,
                };
                if fbo == 0 || color_tex == 0 || depth_rbo == 0 {
                    log::warn!(
                        "egl_offscreen: failed to allocate FBO objects (fbo={}, color_tex={}, depth_rbo={})",
                        fbo,
                        color_tex,
                        depth_rbo
                    );
                    return None;
                }
                if !ctx.ensure_size(width.max(640), height.max(480)) {
                    return None;
                }
                Some(ctx)
            }
        }

        pub fn ensure_size(&mut self, w: u32, h: u32) -> bool {
            if w == 0 || h == 0 || w > 16384 || h > 16384 || self.fbo == 0 {
                return false;
            }
            if self.width >= w && self.height >= h {
                return true;
            }
            let (w, h) = (w.max(self.width), h.max(self.height));
            unsafe {
                (self.gl.bind_framebuffer)(GL_FRAMEBUFFER, self.fbo);
                (self.gl.bind_texture)(GL_TEXTURE_2D, self.color_tex);
                (self.gl.tex_parameteri)(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_NEAREST);
                (self.gl.tex_parameteri)(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_NEAREST);
                (self.gl.tex_image2d)(
                    GL_TEXTURE_2D,
                    0,
                    GL_RGBA as c_int,
                    w as c_int,
                    h as c_int,
                    0,
                    GL_RGBA,
                    GL_UNSIGNED_BYTE,
                    ptr::null(),
                );
                (self.gl.framebuffer_texture2d)(
                    GL_FRAMEBUFFER,
                    GL_COLOR_ATTACHMENT0,
                    GL_TEXTURE_2D,
                    self.color_tex,
                    0,
                );

                (self.gl.bind_renderbuffer)(GL_RENDERBUFFER, self.depth_rbo);
                (self.gl.renderbuffer_storage)(
                    GL_RENDERBUFFER,
                    GL_DEPTH24_STENCIL8,
                    w as c_int,
                    h as c_int,
                );
                (self.gl.framebuffer_renderbuffer)(
                    GL_FRAMEBUFFER,
                    GL_DEPTH_STENCIL_ATTACHMENT,
                    GL_RENDERBUFFER,
                    self.depth_rbo,
                );

                let mut status = (self.gl.check_framebuffer_status)(GL_FRAMEBUFFER);
                if status != GL_FRAMEBUFFER_COMPLETE {
                    log::warn!(
                        "egl_offscreen: FBO incomplete with GL_DEPTH24_STENCIL8 (glCheckFramebufferStatus=0x{:04x} {}, {}x{}), falling back to GL_DEPTH_COMPONENT16",
                        status,
                        fbo_status_name(status),
                        w,
                        h
                    );
                    // Fallback para GPUs/contextos ES2 sem packed depth24+stencil8.
                    (self.gl.framebuffer_renderbuffer)(
                        GL_FRAMEBUFFER,
                        GL_STENCIL_ATTACHMENT,
                        GL_RENDERBUFFER,
                        0,
                    );
                    (self.gl.framebuffer_renderbuffer)(
                        GL_FRAMEBUFFER,
                        GL_DEPTH_ATTACHMENT,
                        GL_RENDERBUFFER,
                        0,
                    );
                    (self.gl.renderbuffer_storage)(
                        GL_RENDERBUFFER,
                        GL_DEPTH_COMPONENT16,
                        w as c_int,
                        h as c_int,
                    );
                    (self.gl.framebuffer_renderbuffer)(
                        GL_FRAMEBUFFER,
                        GL_DEPTH_ATTACHMENT,
                        GL_RENDERBUFFER,
                        self.depth_rbo,
                    );
                    status = (self.gl.check_framebuffer_status)(GL_FRAMEBUFFER);
                    if status == GL_FRAMEBUFFER_COMPLETE {
                        log::info!(
                            "egl_offscreen: FBO complete using GL_DEPTH_COMPONENT16 fallback ({}x{})",
                            w,
                            h
                        );
                    }
                }

                if status != GL_FRAMEBUFFER_COMPLETE {
                    log::warn!(
                        "egl_offscreen: FBO incomplete after GL_DEPTH_COMPONENT16 fallback (glCheckFramebufferStatus=0x{:04x} {}, {}x{})",
                        status,
                        fbo_status_name(status),
                        w,
                        h
                    );
                    return false;
                }
                self.width = w;
                self.height = h;
                true
            }
        }

        pub fn fits(&self, w: u32, h: u32) -> bool {
            w <= self.width && h <= self.height
        }

        pub fn read_rgba(&mut self, width: u32, height: u32, flip_y: bool, dst: &mut Vec<u8>) {
            let byte_len = (width as usize).saturating_mul(height as usize).saturating_mul(4);
            if dst.len() != byte_len {
                dst.resize(byte_len, 0);
            }
            unsafe {
                (self.gl.bind_framebuffer)(GL_FRAMEBUFFER, self.fbo);
                (self.gl.read_pixels)(
                    0,
                    0,
                    width as c_int,
                    height as c_int,
                    GL_RGBA,
                    GL_UNSIGNED_BYTE,
                    dst.as_mut_ptr() as *mut c_void,
                );
            }
            if flip_y && height > 1 {
                flip_rgba_rows(dst, width, height);
            }
        }
    }

    impl Drop for GlOffscreen {
        fn drop(&mut self) {
            unsafe {
                let libs = egl_libs();
                if let Some(libs) = libs {
                    if self.display != EGL_NO_DISPLAY
                        && self.surface != EGL_NO_SURFACE
                        && self.context != EGL_NO_CONTEXT
                    {
                        let _ = (libs.egl_make_current)(
                            self.display,
                            self.surface,
                            self.surface,
                            self.context,
                        );
                    }
                }
                if self.fbo != 0 {
                    (self.gl.delete_framebuffers)(1, &self.fbo);
                }
                if self.color_tex != 0 {
                    (self.gl.delete_textures)(1, &self.color_tex);
                }
                if self.depth_rbo != 0 {
                    (self.gl.delete_renderbuffers)(1, &self.depth_rbo);
                }
                if let Some(libs) = libs {
                    if self.display != EGL_NO_DISPLAY {
                        (libs.egl_make_current)(
                            self.display,
                            EGL_NO_SURFACE,
                            EGL_NO_SURFACE,
                            EGL_NO_CONTEXT,
                        );
                        if self.context != EGL_NO_CONTEXT {
                            (libs.egl_destroy_context)(self.display, self.context);
                        }
                        if self.surface != EGL_NO_SURFACE {
                            (libs.egl_destroy_surface)(self.display, self.surface);
                        }
                        (libs.egl_terminate)(self.display);
                    }
                }
            }
        }
    }
}

#[cfg(target_os = "windows")]
pub use win_gl::{get_proc_address, GlOffscreen};

#[cfg(any(target_os = "android", target_os = "linux"))]
pub use egl_offscreen::{get_proc_address, GlOffscreen};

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
    pub fn ensure_size(&mut self, _w: u32, _h: u32) -> bool { false }
    pub fn fits(&self, _w: u32, _h: u32) -> bool { false }
    pub fn read_rgba(&mut self, _w: u32, _h: u32, _flip_y: bool, _dst: &mut Vec<u8>) {}
}

/// Nome legível para códigos retornados por `eglGetError()`.
#[cfg(any(target_os = "android", target_os = "linux", test))]
fn egl_error_name(err: i32) -> &'static str {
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
fn fbo_status_name(status: c_uint) -> &'static str {
    match status {
        0x8CD5 => "GL_FRAMEBUFFER_COMPLETE",
        0x8CD6 => "GL_FRAMEBUFFER_INCOMPLETE_ATTACHMENT",
        0x8CD7 => "GL_FRAMEBUFFER_INCOMPLETE_MISSING_ATTACHMENT",
        0x8CD9 => "GL_FRAMEBUFFER_INCOMPLETE_DIMENSIONS",
        0x8CDD => "GL_FRAMEBUFFER_UNSUPPORTED",
        _ => "GL_FRAMEBUFFER_UNKNOWN",
    }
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
        assert_eq!(fbo_status_name(0x8CD6), "GL_FRAMEBUFFER_INCOMPLETE_ATTACHMENT");
        assert_eq!(fbo_status_name(0x8CDD), "GL_FRAMEBUFFER_UNSUPPORTED");
        assert_eq!(fbo_status_name(0x0000), "GL_FRAMEBUFFER_UNKNOWN");
    }
}
