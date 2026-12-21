//! Contexto OpenGL offscreen nativo no Windows (Win32 WGL + FBO) para suportar
//! cores 3D libretro (`RETRO_ENVIRONMENT_SET_HW_RENDER`: N64, PSP, Dreamcast, PS2, 3DS, GC/Wii).

#![allow(non_snake_case, dead_code)]

use std::ffi::{c_char, c_int, c_uint, c_void, CString};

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
                let row_bytes = (width as usize) * 4;
                let h = height as usize;
                let mut temp = vec![0u8; row_bytes];
                for y in 0..(h / 2) {
                    let top = y * row_bytes;
                    let bot = (h - 1 - y) * row_bytes;
                    temp.copy_from_slice(&dst[top..top + row_bytes]);
                    dst.copy_within(bot..bot + row_bytes, top);
                    dst[bot..bot + row_bytes].copy_from_slice(&temp);
                }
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

#[cfg(target_os = "windows")]
pub use win_gl::{get_proc_address, GlOffscreen};

/// Stub não-Windows para resolução de símbolos OpenGL.
///
/// # Safety
/// `_sym` deve ser nulo ou uma string C terminada em NUL válida.
#[cfg(not(target_os = "windows"))]
pub unsafe extern "C" fn get_proc_address(_sym: *const c_char) -> *const c_void {
    std::ptr::null()
}

#[cfg(not(target_os = "windows"))]
pub struct GlOffscreen {
    pub fbo: c_uint,
}

#[cfg(not(target_os = "windows"))]
impl GlOffscreen {
    pub fn new(_w: u32, _h: u32, _core: Option<(u32, u32)>) -> Option<Self> {
        None
    }
    pub fn ensure_size(&mut self, _w: u32, _h: u32) -> bool { false }
    pub fn fits(&self, _w: u32, _h: u32) -> bool { false }
    pub fn read_rgba(&mut self, _w: u32, _h: u32, _flip_y: bool, _dst: &mut Vec<u8>) {}
}
