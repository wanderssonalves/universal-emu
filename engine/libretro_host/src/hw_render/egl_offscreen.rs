//! Contexto Android / Linux EGL + Double-PBO + restauração de estado PBO/FBO + diagnósticos.

use std::ffi::{c_int, c_uint, c_void};
use std::ptr;

use super::egl_ffi::*;
use super::{
    egl_error_name, fbo_status_name, GL_DRAW_FRAMEBUFFER, GL_DRAW_FRAMEBUFFER_BINDING,
    GL_FRAMEBUFFER_BINDING, GL_MAP_READ_BIT, GL_PACK_ALIGNMENT, GL_PIXEL_PACK_BUFFER,
    GL_PIXEL_PACK_BUFFER_BINDING, GL_READ_FRAMEBUFFER, GL_READ_FRAMEBUFFER_BINDING, GL_STREAM_READ,
};

#[cfg(test)]
#[path = "egl_tests.rs"]
mod tests;

pub struct GlOffscreen {
    display: EGLDisplay,
    surface: EGLSurface,
    context: EGLContext,
    pub fbo: c_uint,
    color_tex: c_uint,
    depth_rbo: c_uint,
    width: u32,
    height: u32,
    is_gles3: bool,
    pbos: [c_uint; 2],
    pbo_index: usize,
    pbo_warmed: bool,
    pbo_byte_size: usize,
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
            let mut context_major: u32 = 2;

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
                            context_major = maj;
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
                        context_major = 3;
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

            let is_gles3 = context_major >= 3;
            let Some(gl) = GlesFns::load(is_gles3) else {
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
                is_gles3,
                pbos: [0, 0],
                pbo_index: 0,
                pbo_warmed: false,
                pbo_byte_size: 0,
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

    unsafe fn try_read_rgba_pbo(
        &mut self,
        width: u32,
        height: u32,
        byte_len: usize,
        dst: &mut [u8],
    ) -> bool {
        if !self.is_gles3 || byte_len > (isize::MAX as usize) {
            return false;
        }
        let Some(pbo_fns) = self.gl.pbo else {
            return false;
        };

        if self.pbo_byte_size != byte_len || self.pbos[0] == 0 || self.pbos[1] == 0 {
            if self.pbos[0] != 0 || self.pbos[1] != 0 {
                (pbo_fns.delete_buffers)(2, self.pbos.as_ptr());
                self.pbos = [0, 0];
            }
            if let Some(get_err) = self.gl.get_error {
                for _ in 0..8 {
                    if get_err() == 0 {
                        break;
                    }
                }
            }
            (pbo_fns.gen_buffers)(2, self.pbos.as_mut_ptr());
            if self.pbos[0] == 0 || self.pbos[1] == 0 {
                if self.pbos[0] != 0 || self.pbos[1] != 0 {
                    (pbo_fns.delete_buffers)(2, self.pbos.as_ptr());
                }
                self.pbos = [0, 0];
                self.pbo_byte_size = 0;
                self.pbo_warmed = false;
                return false;
            }
            for &pbo in &self.pbos {
                (pbo_fns.bind_buffer)(GL_PIXEL_PACK_BUFFER, pbo);
                (pbo_fns.buffer_data)(
                    GL_PIXEL_PACK_BUFFER,
                    byte_len as isize,
                    ptr::null(),
                    GL_STREAM_READ,
                );
            }
            let alloc_err = self.gl.get_error.map_or(0, |get_err| get_err());
            if alloc_err != 0 {
                log::warn!(
                    "egl_offscreen: PBO glBufferData({} bytes) failed (glGetError=0x{:04x}), falling back to sync glReadPixels",
                    byte_len,
                    alloc_err
                );
                (pbo_fns.bind_buffer)(GL_PIXEL_PACK_BUFFER, 0);
                (pbo_fns.delete_buffers)(2, self.pbos.as_ptr());
                self.pbos = [0, 0];
                self.pbo_byte_size = 0;
                self.pbo_warmed = false;
                return false;
            }
            self.pbo_byte_size = byte_len;
            self.pbo_index = 0;
            self.pbo_warmed = false;
        }

        let curr = self.pbo_index & 1;
        let prev = curr ^ 1;

        // Enfileira DMA assíncrono do FBO para pbos[curr] (offset 0, não bloqueante em Adreno/Mali).
        (pbo_fns.bind_buffer)(GL_PIXEL_PACK_BUFFER, self.pbos[curr]);
        (self.gl.read_pixels)(
            0,
            0,
            width as c_int,
            height as c_int,
            GL_RGBA,
            GL_UNSIGNED_BYTE,
            ptr::null_mut(),
        );

        // Se já aquecido, mapeia pbos[prev] (transferência do quadro anterior já concluída na GPU);
        // no primeiro frame (!pbo_warmed), mapeia pbos[curr] uma única vez para evitar quadro inicial vazio.
        if self.pbo_warmed {
            (pbo_fns.bind_buffer)(GL_PIXEL_PACK_BUFFER, self.pbos[prev]);
        }
        let mapped = (pbo_fns.map_buffer_range)(
            GL_PIXEL_PACK_BUFFER,
            0,
            byte_len as isize,
            GL_MAP_READ_BIT,
        );
        if mapped.is_null() {
            self.pbo_warmed = false;
            return false;
        }
        ptr::copy_nonoverlapping(mapped as *const u8, dst.as_mut_ptr(), byte_len);
        let _ = (pbo_fns.unmap_buffer)(GL_PIXEL_PACK_BUFFER);
        self.pbo_warmed = true;
        self.pbo_index = prev;
        true
    }

    pub fn read_rgba(&mut self, width: u32, height: u32, _flip_y: bool, dst: &mut Vec<u8>) {
        let byte_len = (width as usize)
            .saturating_mul(height as usize)
            .saturating_mul(4);
        if dst.len() != byte_len {
            dst.resize(byte_len, 0);
        }
        if byte_len == 0 {
            return;
        }
        unsafe {
            let mut prev_draw_fbo: c_int = 0;
            let mut prev_read_fbo: c_int = 0;
            let mut prev_pack_align: c_int = 4;
            let mut prev_pack_pbo: c_int = 0;

            if let Some(get_int) = self.gl.get_integerv {
                if self.is_gles3 {
                    get_int(GL_DRAW_FRAMEBUFFER_BINDING, &mut prev_draw_fbo);
                    get_int(GL_READ_FRAMEBUFFER_BINDING, &mut prev_read_fbo);
                } else {
                    get_int(GL_FRAMEBUFFER_BINDING, &mut prev_draw_fbo);
                }
                get_int(GL_PACK_ALIGNMENT, &mut prev_pack_align);
                if self.is_gles3 && self.gl.bind_buffer.is_some() {
                    get_int(GL_PIXEL_PACK_BUFFER_BINDING, &mut prev_pack_pbo);
                }
            }

            if let Some(pixel_storei) = self.gl.pixel_storei {
                pixel_storei(GL_PACK_ALIGNMENT, 1);
            }
            if self.is_gles3 {
                (self.gl.bind_framebuffer)(GL_READ_FRAMEBUFFER, self.fbo);
            } else {
                (self.gl.bind_framebuffer)(GL_FRAMEBUFFER, self.fbo);
            }

            if !self.try_read_rgba_pbo(width, height, byte_len, dst) {
                if let Some(bind_buf) = self.gl.bind_buffer {
                    bind_buf(GL_PIXEL_PACK_BUFFER, 0);
                }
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

            if let Some(pixel_storei) = self.gl.pixel_storei {
                let align = if matches!(prev_pack_align, 1 | 2 | 4 | 8) {
                    prev_pack_align
                } else {
                    4
                };
                pixel_storei(GL_PACK_ALIGNMENT, align);
            }
            if self.is_gles3 {
                if let Some(bind_buf) = self.gl.bind_buffer {
                    bind_buf(GL_PIXEL_PACK_BUFFER, prev_pack_pbo as c_uint);
                }
                (self.gl.bind_framebuffer)(GL_DRAW_FRAMEBUFFER, prev_draw_fbo as c_uint);
                (self.gl.bind_framebuffer)(GL_READ_FRAMEBUFFER, prev_read_fbo as c_uint);
            } else {
                (self.gl.bind_framebuffer)(GL_FRAMEBUFFER, prev_draw_fbo as c_uint);
            }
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
            if self.pbos[0] != 0 || self.pbos[1] != 0 {
                if let Some(pbo_fns) = self.gl.pbo {
                    (pbo_fns.delete_buffers)(2, self.pbos.as_ptr());
                }
                self.pbos = [0, 0];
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
