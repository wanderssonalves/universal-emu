use std::cell::RefCell;
use std::collections::HashMap;
use std::ffi::{c_int, c_uint, c_void};
use std::ptr;

use super::super::egl_ffi::*;
use super::super::{
    GL_DRAW_FRAMEBUFFER, GL_DRAW_FRAMEBUFFER_BINDING, GL_PACK_ALIGNMENT, GL_PIXEL_PACK_BUFFER,
    GL_PIXEL_PACK_BUFFER_BINDING, GL_READ_FRAMEBUFFER, GL_READ_FRAMEBUFFER_BINDING,
};
use super::GlOffscreen;

#[derive(Default)]
struct MockGlState {
    draw_fbo: c_uint,
    read_fbo: c_uint,
    pack_alignment: c_int,
    pack_pbo: c_uint,
    next_buf_id: c_uint,
    buffers: HashMap<c_uint, Vec<u8>>,
    deleted_buffers: Vec<c_uint>,
    fbo_pixels: Vec<u8>,
    fail_map_buffer: bool,
    saw_cpu_ptr_with_bound_pbo: bool,
    queried_enums: Vec<c_uint>,
}

thread_local! {
    static MOCK_GL: RefCell<MockGlState> = RefCell::new(MockGlState::default());
}

unsafe extern "C" fn noop_u32(_n: c_int, _ids: *mut c_uint) {}
unsafe extern "C" fn noop_del_u32(_n: c_int, _ids: *const c_uint) {}
unsafe extern "C" fn noop_bind(_target: c_uint, _id: c_uint) {}
unsafe extern "C" fn noop_tex_param(_t: c_uint, _p: c_uint, _v: c_int) {}
unsafe extern "C" fn noop_tex_img(
    _t: c_uint,
    _l: c_int,
    _ifmt: c_int,
    _w: c_int,
    _h: c_int,
    _b: c_int,
    _fmt: c_uint,
    _ty: c_uint,
    _px: *const c_void,
) {
}
unsafe extern "C" fn noop_fb_tex(
    _t: c_uint,
    _a: c_uint,
    _tt: c_uint,
    _tex: c_uint,
    _l: c_int,
) {
}
unsafe extern "C" fn noop_rb_store(_t: c_uint, _ifmt: c_uint, _w: c_int, _h: c_int) {}
unsafe extern "C" fn noop_fb_rb(_t: c_uint, _a: c_uint, _rt: c_uint, _rb: c_uint) {}
unsafe extern "C" fn stub_fb_complete(_t: c_uint) -> c_uint {
    GL_FRAMEBUFFER_COMPLETE
}

unsafe extern "C" fn mock_get_error() -> c_uint {
    0
}

unsafe extern "C" fn mock_get_integerv(pname: c_uint, out: *mut c_int) {
    MOCK_GL.with(|cell| {
        let mut st = cell.borrow_mut();
        st.queried_enums.push(pname);
        let val = match pname {
            GL_DRAW_FRAMEBUFFER_BINDING => st.draw_fbo as c_int,
            GL_READ_FRAMEBUFFER_BINDING => st.read_fbo as c_int,
            GL_PACK_ALIGNMENT => st.pack_alignment,
            GL_PIXEL_PACK_BUFFER_BINDING => st.pack_pbo as c_int,
            _ => 0,
        };
        *out = val;
    });
}

unsafe extern "C" fn mock_pixel_storei(pname: c_uint, param: c_int) {
    if pname == GL_PACK_ALIGNMENT {
        MOCK_GL.with(|cell| cell.borrow_mut().pack_alignment = param);
    }
}

unsafe extern "C" fn mock_bind_framebuffer(target: c_uint, fbo: c_uint) {
    MOCK_GL.with(|cell| {
        let mut st = cell.borrow_mut();
        match target {
            GL_FRAMEBUFFER => {
                st.draw_fbo = fbo;
                st.read_fbo = fbo;
            }
            GL_DRAW_FRAMEBUFFER => st.draw_fbo = fbo,
            GL_READ_FRAMEBUFFER => st.read_fbo = fbo,
            _ => {}
        }
    });
}

unsafe extern "C" fn mock_gen_buffers(n: c_int, out: *mut c_uint) {
    MOCK_GL.with(|cell| {
        let mut st = cell.borrow_mut();
        for i in 0..(n.max(0) as usize) {
            st.next_buf_id += 1;
            let id = st.next_buf_id;
            st.buffers.insert(id, Vec::new());
            *out.add(i) = id;
        }
    });
}

unsafe extern "C" fn mock_delete_buffers(n: c_int, ids: *const c_uint) {
    MOCK_GL.with(|cell| {
        let mut st = cell.borrow_mut();
        for i in 0..(n.max(0) as usize) {
            let id = *ids.add(i);
            if id != 0 {
                st.buffers.remove(&id);
                st.deleted_buffers.push(id);
            }
        }
    });
}

unsafe extern "C" fn mock_bind_buffer(target: c_uint, buf: c_uint) {
    if target == GL_PIXEL_PACK_BUFFER {
        MOCK_GL.with(|cell| cell.borrow_mut().pack_pbo = buf);
    }
}

unsafe extern "C" fn mock_buffer_data(
    target: c_uint,
    size: isize,
    _data: *const c_void,
    _usage: c_uint,
) {
    if target == GL_PIXEL_PACK_BUFFER && size >= 0 {
        MOCK_GL.with(|cell| {
            let mut st = cell.borrow_mut();
            let bound = st.pack_pbo;
            if let Some(vec) = st.buffers.get_mut(&bound) {
                vec.resize(size as usize, 0);
            }
        });
    }
}

unsafe extern "C" fn mock_map_buffer_range(
    target: c_uint,
    offset: isize,
    length: isize,
    _access: c_uint,
) -> *mut c_void {
    if target != GL_PIXEL_PACK_BUFFER || offset < 0 || length <= 0 {
        return ptr::null_mut();
    }
    MOCK_GL.with(|cell| {
        let mut st = cell.borrow_mut();
        if st.fail_map_buffer {
            return ptr::null_mut();
        }
        let bound = st.pack_pbo;
        let Some(vec) = st.buffers.get_mut(&bound) else {
            return ptr::null_mut();
        };
        if (offset as usize).saturating_add(length as usize) > vec.len() {
            return ptr::null_mut();
        }
        vec.as_mut_ptr().add(offset as usize) as *mut c_void
    })
}

unsafe extern "C" fn mock_unmap_buffer(_target: c_uint) -> u8 {
    1
}

unsafe extern "C" fn mock_read_pixels(
    _x: c_int,
    _y: c_int,
    width: c_int,
    height: c_int,
    _format: c_uint,
    _ty: c_uint,
    pixels: *mut c_void,
) {
    let byte_len = (width.max(0) as usize) * (height.max(0) as usize) * 4;
    MOCK_GL.with(|cell| {
        let mut st = cell.borrow_mut();
        assert_eq!(
            st.pack_alignment, 1,
            "GL_PACK_ALIGNMENT must be 1 during glReadPixels"
        );
        assert_eq!(st.read_fbo, 99, "self.fbo (99) must be bound as read FBO");
        let src = st.fbo_pixels.clone();
        let bound_pbo = st.pack_pbo;
        if bound_pbo != 0 {
            if !pixels.is_null() {
                st.saw_cpu_ptr_with_bound_pbo = true;
                return;
            }
            if let Some(buf) = st.buffers.get_mut(&bound_pbo) {
                buf[..byte_len].copy_from_slice(&src[..byte_len]);
            }
        } else if !pixels.is_null() {
            ptr::copy_nonoverlapping(src.as_ptr(), pixels as *mut u8, byte_len);
        }
    });
}

fn make_mock_offscreen(is_gles3: bool, with_pbo: bool) -> GlOffscreen {
    let pbo = if is_gles3 && with_pbo {
        Some(GlesPboFns {
            gen_buffers: mock_gen_buffers,
            delete_buffers: mock_delete_buffers,
            bind_buffer: mock_bind_buffer,
            buffer_data: mock_buffer_data,
            map_buffer_range: mock_map_buffer_range,
            unmap_buffer: mock_unmap_buffer,
        })
    } else {
        None
    };
    GlOffscreen {
        display: EGL_NO_DISPLAY,
        surface: EGL_NO_SURFACE,
        context: EGL_NO_CONTEXT,
        fbo: 99,
        color_tex: 0,
        depth_rbo: 0,
        width: 64,
        height: 64,
        is_gles3,
        pbos: [0, 0],
        pbo_index: 0,
        pbo_warmed: false,
        pbo_byte_size: 0,
        gl: GlesFns {
            get_string: None,
            gen_textures: noop_u32,
            delete_textures: noop_del_u32,
            bind_texture: noop_bind,
            tex_parameteri: noop_tex_param,
            tex_image2d: noop_tex_img,
            read_pixels: mock_read_pixels,
            gen_framebuffers: noop_u32,
            delete_framebuffers: noop_del_u32,
            bind_framebuffer: mock_bind_framebuffer,
            framebuffer_texture2d: noop_fb_tex,
            gen_renderbuffers: noop_u32,
            delete_renderbuffers: noop_del_u32,
            bind_renderbuffer: noop_bind,
            renderbuffer_storage: noop_rb_store,
            framebuffer_renderbuffer: noop_fb_rb,
            check_framebuffer_status: stub_fb_complete,
            pixel_storei: Some(mock_pixel_storei),
            get_integerv: Some(mock_get_integerv),
            get_error: Some(mock_get_error),
            bind_buffer: if is_gles3 {
                Some(mock_bind_buffer)
            } else {
                None
            },
            pbo,
        },
    }
}

#[test]
fn double_pbo_async_ping_pong_preserves_gl_state_and_avoids_cpu_flip() {
    MOCK_GL.with(|cell| {
        let mut st = cell.borrow_mut();
        *st = MockGlState {
            draw_fbo: 7,
            read_fbo: 11,
            pack_alignment: 8,
            pack_pbo: 42,
            next_buf_id: 100,
            // 1x2 frame: row 0 = [10,20,30,255], row 1 = [40,50,60,255]
            fbo_pixels: vec![10, 20, 30, 255, 40, 50, 60, 255],
            ..Default::default()
        };
    });

    let pbo_ids;
    {
        let mut gl = make_mock_offscreen(true, true);
        let mut dst = Vec::new();

        // Frame 1 (!pbo_warmed): non-blank frame 1, no CPU vertical flip even with flip_y=true.
        gl.read_rgba(1, 2, true, &mut dst);
        assert_eq!(dst, vec![10, 20, 30, 255, 40, 50, 60, 255]);
        assert!(gl.pbo_warmed);
        assert_eq!(gl.pbo_index, 1);
        pbo_ids = gl.pbos;
        assert_ne!(pbo_ids[0], 0);
        assert_ne!(pbo_ids[1], 0);

        // Core GL state 100% restored after Frame 1.
        MOCK_GL.with(|cell| {
            let mut st = cell.borrow_mut();
            assert_eq!(st.draw_fbo, 7);
            assert_eq!(st.read_fbo, 11);
            assert_eq!(st.pack_alignment, 8);
            assert_eq!(st.pack_pbo, 42);
            assert!(!st.saw_cpu_ptr_with_bound_pbo);
            // Render Frame 2 into FBO
            st.fbo_pixels = vec![99, 98, 97, 255, 1, 2, 3, 255];
        });

        // Frame 2 (pbo_warmed): queues Frame 2 into pbos[1] and maps pbos[0] (Frame 1).
        gl.read_rgba(1, 2, true, &mut dst);
        assert_eq!(dst, vec![10, 20, 30, 255, 40, 50, 60, 255]);
        assert_eq!(gl.pbo_index, 0);

        // Render Frame 3 into FBO; Frame 3 call maps pbos[1] (Frame 2!).
        MOCK_GL.with(|cell| {
            cell.borrow_mut().fbo_pixels = vec![7, 7, 7, 255, 8, 8, 8, 255];
        });
        gl.read_rgba(1, 2, true, &mut dst);
        assert_eq!(dst, vec![99, 98, 97, 255, 1, 2, 3, 255]);
        assert_eq!(gl.pbo_index, 1);

        // Fallback test: if glMapBufferRange fails, unbinds PBO to 0 before sync glReadPixels,
        // and still restores core's pack_pbo (42) afterward!
        MOCK_GL.with(|cell| cell.borrow_mut().fail_map_buffer = true);
        gl.read_rgba(1, 2, true, &mut dst);
        assert_eq!(dst, vec![7, 7, 7, 255, 8, 8, 8, 255]);
        MOCK_GL.with(|cell| {
            let st = cell.borrow();
            assert!(!st.saw_cpu_ptr_with_bound_pbo);
            assert_eq!(st.pack_pbo, 42);
            assert_eq!(st.draw_fbo, 7);
            assert_eq!(st.read_fbo, 11);
            assert_eq!(st.pack_alignment, 8);
        });
    }

    // Verify Drop deleted both PBOs.
    MOCK_GL.with(|cell| {
        let st = cell.borrow();
        assert_eq!(st.deleted_buffers, vec![pbo_ids[0], pbo_ids[1]]);
    });
}

#[test]
fn gles2_sync_readback_preserves_fbo_and_never_queries_es3_enums() {
    MOCK_GL.with(|cell| {
        let mut st = cell.borrow_mut();
        *st = MockGlState {
            draw_fbo: 5,
            read_fbo: 5,
            pack_alignment: 4,
            pack_pbo: 0,
            fbo_pixels: vec![12, 34, 56, 255],
            ..Default::default()
        };
    });

    let mut gl = make_mock_offscreen(false, false);
    let mut dst = Vec::new();
    gl.read_rgba(1, 1, true, &mut dst);
    assert_eq!(dst, vec![12, 34, 56, 255]);

    MOCK_GL.with(|cell| {
        let st = cell.borrow();
        assert_eq!(st.draw_fbo, 5);
        assert_eq!(st.read_fbo, 5);
        assert_eq!(st.pack_alignment, 4);
        assert!(!st.queried_enums.contains(&GL_READ_FRAMEBUFFER_BINDING));
        assert!(!st.queried_enums.contains(&GL_PIXEL_PACK_BUFFER_BINDING));
    });
}
