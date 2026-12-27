//! Exports JNI específicos do Android (`ndk_context` e `ANativeWindow` surface pull).

use super::ffi_catch;

/// Inicializa o contexto global Android (`JavaVM*` + `GlobalRef` de `applicationContext`)
/// exigido por `ndk-context` (`cpal` / `oboe` / AAudio) antes de iniciar qualquer core Libretro.
///
/// # Safety
/// Deve ser invocada pela JVM/ART via JNI a partir de `MainActivity.nativeInitAndroidContext(applicationContext)`.
#[no_mangle]
pub unsafe extern "C" fn Java_io_github_wanderssonalves_universal_1emu_MainActivity_nativeInitAndroidContext(
    env: *mut jni_sys::JNIEnv,
    _thiz: jni_sys::jobject,
    context: jni_sys::jobject,
) {
    ffi_catch((), || {
        use std::ffi::c_void;
        use std::sync::Once;

        static INIT_ANDROID_CTX: Once = Once::new();
        if env.is_null() || (*env).is_null() || context.is_null() {
            log::error!("[android] nativeInitAndroidContext recebeu JNIEnv ou Context nulo");
            return;
        }

        INIT_ANDROID_CTX.call_once(|| {
            let vtable = **env;
            let (Some(get_java_vm), Some(new_global_ref)) =
                (vtable.GetJavaVM, vtable.NewGlobalRef)
            else {
                log::error!("[android] Tabela JNIEnv sem GetJavaVM ou NewGlobalRef");
                return;
            };

            let mut java_vm: *mut jni_sys::JavaVM = std::ptr::null_mut();
            let status = get_java_vm(env, &mut java_vm);
            if status != jni_sys::JNI_OK || java_vm.is_null() {
                log::error!("[android] GetJavaVM falhou com status={status}");
                return;
            }

            let global_context = new_global_ref(env, context);
            if global_context.is_null() {
                log::error!("[android] NewGlobalRef falhou para applicationContext");
                return;
            }

            ndk_context::initialize_android_context(
                java_vm as *mut c_void,
                global_context as *mut c_void,
            );
            crate::logger::log_message(
                crate::logger::LOG_LEVEL_INFO,
                "Android ndk_context initialized successfully via JNI",
            );
            log::info!("Android ndk_context initialized successfully via JNI");
        });
    });
}

mod android_native_window {
    use std::ffi::c_void;

    pub const WINDOW_FORMAT_RGBA_8888: i32 = 1;

    #[repr(C)]
    #[allow(non_camel_case_types)]
    pub struct ANativeWindow_Buffer {
        pub width: i32,
        pub height: i32,
        pub stride: i32,
        pub format: i32,
        pub bits: *mut c_void,
        pub reserved: [u32; 6],
    }

    extern "C" {
        pub fn ANativeWindow_fromSurface(env: *mut c_void, surface: *mut c_void) -> *mut c_void;
        pub fn ANativeWindow_release(window: *mut c_void);
        pub fn ANativeWindow_getWidth(window: *mut c_void) -> i32;
        pub fn ANativeWindow_getHeight(window: *mut c_void) -> i32;
        pub fn ANativeWindow_getFormat(window: *mut c_void) -> i32;
        pub fn ANativeWindow_setBuffersGeometry(
            window: *mut c_void,
            width: i32,
            height: i32,
            format: i32,
        ) -> i32;
        pub fn ANativeWindow_lock(
            window: *mut c_void,
            out_buffer: *mut ANativeWindow_Buffer,
            in_out_dirty_bounds: *mut c_void,
        ) -> i32;
        pub fn ANativeWindow_unlockAndPost(window: *mut c_void) -> i32;
    }

    pub struct NativeWindowGuard(pub *mut c_void);

    impl Drop for NativeWindowGuard {
        fn drop(&mut self) {
            if !self.0.is_null() {
                unsafe {
                    ANativeWindow_release(self.0);
                }
            }
        }
    }
}

/// Copia o último framebuffer RGBA8888 diretamente para o `ANativeWindow` (`Surface`) do Flutter
/// no Android em passagem única, eliminando cópias intermediárias em Dart/`ByteArray`/`Bitmap`.
///
/// # Safety
/// Deve ser invocada pela JVM/ART via JNI com `env` válido, `surface` apontando para `android.view.Surface`
/// e `out_meta` nulo ou um `jintArray` válido.
#[no_mangle]
pub unsafe extern "C" fn Java_io_github_wanderssonalves_universal_1emu_VideoTextureHandler_nativePullFrameToSurface(
    env: *mut jni_sys::JNIEnv,
    _thiz: jni_sys::jobject,
    surface: jni_sys::jobject,
    last_frame_id: jni_sys::jlong,
    out_meta: jni_sys::jintArray,
) -> jni_sys::jlong {
    ffi_catch(0, || {
        use android_native_window::{
            ANativeWindow_Buffer, ANativeWindow_fromSurface, ANativeWindow_getFormat,
            ANativeWindow_getHeight, ANativeWindow_getWidth, ANativeWindow_lock,
            ANativeWindow_setBuffersGeometry, ANativeWindow_unlockAndPost, NativeWindowGuard,
            WINDOW_FORMAT_RGBA_8888,
        };
        use std::ffi::c_void;

        if env.is_null() || (*env).is_null() || surface.is_null() {
            return 0;
        }

        // Checagem rápida zero-alloc antes de tocar na ANativeWindow.
        let Some((probe_width, probe_height)) = crate::with_latest_frame(|fb| {
            if fb.frame_id == 0
                || fb.frame_id == (last_frame_id as u64)
                || fb.width == 0
                || fb.height == 0
            {
                return None;
            }
            let required_bytes = (fb.width as usize)
                .checked_mul(fb.height as usize)
                .and_then(|px| px.checked_mul(4))?;
            if fb.pixels_rgba.len() < required_bytes {
                return None;
            }
            Some((fb.width, fb.height))
        })
        .flatten() else {
            return 0;
        };

        let window = ANativeWindow_fromSurface(env as *mut c_void, surface as *mut c_void);
        if window.is_null() {
            return 0;
        }
        let window_guard = NativeWindowGuard(window);

        let target_w = probe_width as i32;
        let target_h = probe_height as i32;
        if ANativeWindow_getWidth(window) != target_w
            || ANativeWindow_getHeight(window) != target_h
            || ANativeWindow_getFormat(window) != WINDOW_FORMAT_RGBA_8888
        {
            let _ = ANativeWindow_setBuffersGeometry(
                window,
                target_w,
                target_h,
                WINDOW_FORMAT_RGBA_8888,
            );
        }

        let mut buf: ANativeWindow_Buffer = std::mem::zeroed();
        if ANativeWindow_lock(window, &mut buf, std::ptr::null_mut()) != 0 || buf.bits.is_null() {
            return 0;
        }

        // Adquire RwLockReadGuard apenas para a cópia direta em memória e libera antes do unlockAndPost.
        let copied = crate::with_latest_frame(|fb| {
            if fb.frame_id == 0
                || fb.frame_id == (last_frame_id as u64)
                || fb.width == 0
                || fb.height == 0
            {
                return None;
            }
            let required_bytes = (fb.width as usize)
                .checked_mul(fb.height as usize)
                .and_then(|px| px.checked_mul(4))?;
            if fb.pixels_rgba.len() < required_bytes {
                return None;
            }

            let copy_w = (fb.width as usize).min(buf.width.max(0) as usize);
            let copy_h = (fb.height as usize).min(buf.height.max(0) as usize);
            let src_row_bytes = (fb.width as usize) * 4;
            let dst_stride_bytes = (buf.stride.max(0) as usize) * 4;
            let copy_row_bytes = copy_w * 4;

            if copy_row_bytes > 0 && dst_stride_bytes >= copy_row_bytes {
                let src_ptr = fb.pixels_rgba.as_ptr();
                let dst_ptr = buf.bits as *mut u8;
                let fb_h = fb.height as usize;
                for y in 0..copy_h {
                    let src_y = if fb.bottom_left_origin {
                        fb_h - 1 - y
                    } else {
                        y
                    };
                    std::ptr::copy_nonoverlapping(
                        src_ptr.add(src_y * src_row_bytes),
                        dst_ptr.add(y * dst_stride_bytes),
                        copy_row_bytes,
                    );
                }
            }
            Some((fb.frame_id, fb.width, fb.height))
        })
        .flatten();

        let _ = ANativeWindow_unlockAndPost(window);
        drop(window_guard);

        let Some((frame_id, out_w, out_h)) = copied else {
            return 0;
        };

        if !out_meta.is_null() {
            let vtable = **env;
            if let (Some(get_array_len), Some(set_int_region)) =
                (vtable.GetArrayLength, vtable.SetIntArrayRegion)
            {
                if get_array_len(env, out_meta) >= 3 {
                    let meta: [jni_sys::jint; 3] =
                        [out_w as jni_sys::jint, out_h as jni_sys::jint, 0];
                    set_int_region(env, out_meta, 0, 3, meta.as_ptr());
                }
            }
        }

        frame_id as jni_sys::jlong
    })
}
