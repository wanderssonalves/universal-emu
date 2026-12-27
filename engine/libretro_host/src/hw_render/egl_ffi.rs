//! Tipos FFI, constantes e carregador dinâmico EGL/GLES para Android e Linux.

use std::ffi::{c_char, c_int, c_uint, c_void, CStr};
use std::ptr;
use std::sync::OnceLock;

pub(super) type EGLDisplay = *mut c_void;
pub(super) type EGLConfig = *mut c_void;
pub(super) type EGLContext = *mut c_void;
pub(super) type EGLSurface = *mut c_void;
pub(super) type EGLNativeDisplayType = *mut c_void;
pub(super) type EGLint = i32;
pub(super) type EGLBoolean = c_uint;
pub(super) type EGLenum = c_uint;

pub(super) const EGL_FALSE: EGLBoolean = 0;
pub(super) const EGL_DEFAULT_DISPLAY: EGLNativeDisplayType = ptr::null_mut();
pub(super) const EGL_NO_DISPLAY: EGLDisplay = ptr::null_mut();
pub(super) const EGL_NO_CONTEXT: EGLContext = ptr::null_mut();
pub(super) const EGL_NO_SURFACE: EGLSurface = ptr::null_mut();

pub(super) const EGL_ALPHA_SIZE: EGLint = 0x3021;
pub(super) const EGL_BLUE_SIZE: EGLint = 0x3022;
pub(super) const EGL_GREEN_SIZE: EGLint = 0x3023;
pub(super) const EGL_RED_SIZE: EGLint = 0x3024;
pub(super) const EGL_SURFACE_TYPE: EGLint = 0x3033;
pub(super) const EGL_NONE: EGLint = 0x3038;
pub(super) const EGL_RENDERABLE_TYPE: EGLint = 0x3040;
pub(super) const EGL_HEIGHT: EGLint = 0x3056;
pub(super) const EGL_WIDTH: EGLint = 0x3057;
pub(super) const EGL_CONTEXT_CLIENT_VERSION: EGLint = 0x3098;
pub(super) const EGL_CONTEXT_MINOR_VERSION: EGLint = 0x30FB;

pub(super) const EGL_PBUFFER_BIT: EGLint = 0x0001;
pub(super) const EGL_OPENGL_ES2_BIT: EGLint = 0x0004;
pub(super) const EGL_OPENGL_ES3_BIT: EGLint = 0x0040;
pub(super) const EGL_OPENGL_ES_API: EGLenum = 0x30A0;

pub(super) const GL_VENDOR: c_uint = 0x1F00;
pub(super) const GL_RENDERER: c_uint = 0x1F01;
pub(super) const GL_VERSION: c_uint = 0x1F02;
pub(super) const GL_RGBA: c_uint = 0x1908;
pub(super) const GL_UNSIGNED_BYTE: c_uint = 0x1401;
pub(super) const GL_TEXTURE_2D: c_uint = 0x0DE1;
pub(super) const GL_FRAMEBUFFER: c_uint = 0x8D40;
pub(super) const GL_RENDERBUFFER: c_uint = 0x8D41;
pub(super) const GL_COLOR_ATTACHMENT0: c_uint = 0x8CE0;
pub(super) const GL_DEPTH_ATTACHMENT: c_uint = 0x8D00;
pub(super) const GL_STENCIL_ATTACHMENT: c_uint = 0x8D20;
pub(super) const GL_DEPTH_STENCIL_ATTACHMENT: c_uint = 0x821A;
pub(super) const GL_DEPTH24_STENCIL8: c_uint = 0x88F0;
pub(super) const GL_DEPTH_COMPONENT16: c_uint = 0x81A5;
pub(super) const GL_FRAMEBUFFER_COMPLETE: c_uint = 0x8CD5;
pub(super) const GL_TEXTURE_MIN_FILTER: c_uint = 0x2801;
pub(super) const GL_TEXTURE_MAG_FILTER: c_uint = 0x2800;
pub(super) const GL_NEAREST: c_int = 0x2600;

pub(super) type EglGetProcAddressFn = unsafe extern "C" fn(*const c_char) -> *const c_void;
pub(super) type EglGetErrorFn = unsafe extern "C" fn() -> EGLint;
pub(super) type EglGetDisplayFn = unsafe extern "C" fn(EGLNativeDisplayType) -> EGLDisplay;
pub(super) type EglInitializeFn =
    unsafe extern "C" fn(EGLDisplay, *mut EGLint, *mut EGLint) -> EGLBoolean;
pub(super) type EglTerminateFn = unsafe extern "C" fn(EGLDisplay) -> EGLBoolean;
pub(super) type EglBindApiFn = unsafe extern "C" fn(EGLenum) -> EGLBoolean;
pub(super) type EglChooseConfigFn = unsafe extern "C" fn(
    EGLDisplay,
    *const EGLint,
    *mut EGLConfig,
    EGLint,
    *mut EGLint,
) -> EGLBoolean;
pub(super) type EglCreatePbufferSurfaceFn =
    unsafe extern "C" fn(EGLDisplay, EGLConfig, *const EGLint) -> EGLSurface;
pub(super) type EglDestroySurfaceFn = unsafe extern "C" fn(EGLDisplay, EGLSurface) -> EGLBoolean;
pub(super) type EglCreateContextFn =
    unsafe extern "C" fn(EGLDisplay, EGLConfig, EGLContext, *const EGLint) -> EGLContext;
pub(super) type EglDestroyContextFn = unsafe extern "C" fn(EGLDisplay, EGLContext) -> EGLBoolean;
pub(super) type EglMakeCurrentFn =
    unsafe extern "C" fn(EGLDisplay, EGLSurface, EGLSurface, EGLContext) -> EGLBoolean;

pub(super) type GlGetStringFn = unsafe extern "C" fn(c_uint) -> *const c_char;
pub(super) type GlGenTexturesFn = unsafe extern "C" fn(c_int, *mut c_uint);
pub(super) type GlDeleteTexturesFn = unsafe extern "C" fn(c_int, *const c_uint);
pub(super) type GlBindTextureFn = unsafe extern "C" fn(c_uint, c_uint);
pub(super) type GlTexParameteriFn = unsafe extern "C" fn(c_uint, c_uint, c_int);
pub(super) type GlTexImage2DFn = unsafe extern "C" fn(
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
pub(super) type GlReadPixelsFn =
    unsafe extern "C" fn(c_int, c_int, c_int, c_int, c_uint, c_uint, *mut c_void);
pub(super) type GlGenFramebuffersFn = unsafe extern "C" fn(c_int, *mut c_uint);
pub(super) type GlDeleteFramebuffersFn = unsafe extern "C" fn(c_int, *const c_uint);
pub(super) type GlBindFramebufferFn = unsafe extern "C" fn(c_uint, c_uint);
pub(super) type GlFramebufferTexture2DFn =
    unsafe extern "C" fn(c_uint, c_uint, c_uint, c_uint, c_int);
pub(super) type GlGenRenderbuffersFn = unsafe extern "C" fn(c_int, *mut c_uint);
pub(super) type GlDeleteRenderbuffersFn = unsafe extern "C" fn(c_int, *const c_uint);
pub(super) type GlBindRenderbufferFn = unsafe extern "C" fn(c_uint, c_uint);
pub(super) type GlRenderbufferStorageFn = unsafe extern "C" fn(c_uint, c_uint, c_int, c_int);
pub(super) type GlFramebufferRenderbufferFn =
    unsafe extern "C" fn(c_uint, c_uint, c_uint, c_uint);
pub(super) type GlCheckFramebufferStatusFn = unsafe extern "C" fn(c_uint) -> c_uint;
pub(super) type GlPixelStoreiFn = unsafe extern "C" fn(c_uint, c_int);
pub(super) type GlGetIntegervFn = unsafe extern "C" fn(c_uint, *mut c_int);
pub(super) type GlGetErrorFn = unsafe extern "C" fn() -> c_uint;
pub(super) type GlGenBuffersFn = unsafe extern "C" fn(c_int, *mut c_uint);
pub(super) type GlDeleteBuffersFn = unsafe extern "C" fn(c_int, *const c_uint);
pub(super) type GlBindBufferFn = unsafe extern "C" fn(c_uint, c_uint);
pub(super) type GlBufferDataFn = unsafe extern "C" fn(c_uint, isize, *const c_void, c_uint);
pub(super) type GlMapBufferRangeFn =
    unsafe extern "C" fn(c_uint, isize, isize, c_uint) -> *mut c_void;
pub(super) type GlUnmapBufferFn = unsafe extern "C" fn(c_uint) -> u8;

#[derive(Clone, Copy)]
pub(super) struct GlesPboFns {
    pub(super) gen_buffers: GlGenBuffersFn,
    pub(super) delete_buffers: GlDeleteBuffersFn,
    pub(super) bind_buffer: GlBindBufferFn,
    pub(super) buffer_data: GlBufferDataFn,
    pub(super) map_buffer_range: GlMapBufferRangeFn,
    pub(super) unmap_buffer: GlUnmapBufferFn,
}

pub(super) struct EglLibs {
    _egl: libloading::Library,
    gl_libs: Vec<libloading::Library>,
    egl_get_proc_address: EglGetProcAddressFn,
    egl_get_error: Option<EglGetErrorFn>,
    pub(super) egl_get_display: EglGetDisplayFn,
    pub(super) egl_initialize: EglInitializeFn,
    pub(super) egl_terminate: EglTerminateFn,
    pub(super) egl_bind_api: Option<EglBindApiFn>,
    pub(super) egl_choose_config: EglChooseConfigFn,
    pub(super) egl_create_pbuffer_surface: EglCreatePbufferSurfaceFn,
    pub(super) egl_destroy_surface: EglDestroySurfaceFn,
    pub(super) egl_create_context: EglCreateContextFn,
    pub(super) egl_destroy_context: EglDestroyContextFn,
    pub(super) egl_make_current: EglMakeCurrentFn,
}

static EGL_LIBS: OnceLock<Option<EglLibs>> = OnceLock::new();

#[cfg(target_os = "android")]
const EGL_LIB_CANDIDATES: &[&str] = &["libEGL.so"];
#[cfg(target_os = "linux")]
const EGL_LIB_CANDIDATES: &[&str] = &["libEGL.so.1", "libEGL.so"];
#[cfg(not(any(target_os = "android", target_os = "linux")))]
const EGL_LIB_CANDIDATES: &[&str] = &[];

unsafe fn load_first_library(candidates: &[&str]) -> Option<libloading::Library> {
    for name in candidates {
        if let Ok(lib) = libloading::Library::new(name) {
            return Some(lib);
        }
    }
    None
}

unsafe fn load_gl_libraries() -> Vec<libloading::Library> {
    #[allow(unused_mut)]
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

pub(super) fn egl_libs() -> Option<&'static EglLibs> {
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

            let egl_get_proc_address = *egl
                .get::<EglGetProcAddressFn>(b"eglGetProcAddress\0")
                .ok()?;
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

pub(super) unsafe fn egl_err(libs: &EglLibs) -> EGLint {
    libs.egl_get_error.map_or(0, |f| f())
}

pub(super) unsafe fn query_gl_string(get_string: Option<GlGetStringFn>, name: c_uint) -> String {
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

pub(super) struct GlesFns {
    pub(super) get_string: Option<GlGetStringFn>,
    pub(super) gen_textures: GlGenTexturesFn,
    pub(super) delete_textures: GlDeleteTexturesFn,
    pub(super) bind_texture: GlBindTextureFn,
    pub(super) tex_parameteri: GlTexParameteriFn,
    pub(super) tex_image2d: GlTexImage2DFn,
    pub(super) read_pixels: GlReadPixelsFn,
    pub(super) gen_framebuffers: GlGenFramebuffersFn,
    pub(super) delete_framebuffers: GlDeleteFramebuffersFn,
    pub(super) bind_framebuffer: GlBindFramebufferFn,
    pub(super) framebuffer_texture2d: GlFramebufferTexture2DFn,
    pub(super) gen_renderbuffers: GlGenRenderbuffersFn,
    pub(super) delete_renderbuffers: GlDeleteRenderbuffersFn,
    pub(super) bind_renderbuffer: GlBindRenderbufferFn,
    pub(super) renderbuffer_storage: GlRenderbufferStorageFn,
    pub(super) framebuffer_renderbuffer: GlFramebufferRenderbufferFn,
    pub(super) check_framebuffer_status: GlCheckFramebufferStatusFn,
    pub(super) pixel_storei: Option<GlPixelStoreiFn>,
    pub(super) get_integerv: Option<GlGetIntegervFn>,
    pub(super) get_error: Option<GlGetErrorFn>,
    pub(super) bind_buffer: Option<GlBindBufferFn>,
    pub(super) pbo: Option<GlesPboFns>,
}

impl GlesFns {
    pub(super) unsafe fn load(is_gles3: bool) -> Option<Self> {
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

        macro_rules! load_gles_opt {
            ($name:literal, $ty:ty) => {{
                let p = get_proc_address($name.as_ptr() as *const c_char);
                if p.is_null() {
                    None
                } else {
                    Some(std::mem::transmute::<*const c_void, $ty>(p))
                }
            }};
        }

        let get_string = load_gles_opt!(b"glGetString\0", GlGetStringFn);
        let pixel_storei = load_gles_opt!(b"glPixelStorei\0", GlPixelStoreiFn);
        let get_integerv = load_gles_opt!(b"glGetIntegerv\0", GlGetIntegervFn);
        let get_error = load_gles_opt!(b"glGetError\0", GlGetErrorFn);
        let bind_buffer = if is_gles3 {
            load_gles_opt!(b"glBindBuffer\0", GlBindBufferFn)
        } else {
            None
        };
        let pbo = if is_gles3 {
            match (
                load_gles_opt!(b"glGenBuffers\0", GlGenBuffersFn),
                load_gles_opt!(b"glDeleteBuffers\0", GlDeleteBuffersFn),
                bind_buffer,
                load_gles_opt!(b"glBufferData\0", GlBufferDataFn),
                load_gles_opt!(b"glMapBufferRange\0", GlMapBufferRangeFn),
                load_gles_opt!(b"glUnmapBuffer\0", GlUnmapBufferFn),
            ) {
                (
                    Some(gen_buffers),
                    Some(delete_buffers),
                    Some(bind_buf),
                    Some(buffer_data),
                    Some(map_buffer_range),
                    Some(unmap_buffer),
                ) => Some(GlesPboFns {
                    gen_buffers,
                    delete_buffers,
                    bind_buffer: bind_buf,
                    buffer_data,
                    map_buffer_range,
                    unmap_buffer,
                }),
                _ => {
                    log::warn!(
                        "egl_offscreen: GLES 3.0 PBO symbols unavailable, falling back to sync glReadPixels"
                    );
                    None
                }
            }
        } else {
            None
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
            pixel_storei,
            get_integerv,
            get_error,
            bind_buffer,
            pbo,
        })
    }
}
