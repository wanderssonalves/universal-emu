//! Exports C-ABI (`extern "C"`) para chamada direta via `dart:ffi` no Flutter (Windows e Android).

use std::ffi::{c_char, CStr};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::slice;

fn ffi_catch<T, F: FnOnce() -> T>(fallback: T, f: F) -> T {
    catch_unwind(AssertUnwindSafe(f)).unwrap_or(fallback)
}

/// Inicializa o contexto global Android (`JavaVM*` + `GlobalRef` de `applicationContext`)
/// exigido por `ndk-context` (`cpal` / `oboe` / AAudio) antes de iniciar qualquer core Libretro.
///
/// # Safety
/// Deve ser invocada pela JVM/ART via JNI a partir de `MainActivity.nativeInitAndroidContext(applicationContext)`.
#[cfg(target_os = "android")]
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

unsafe fn write_c_message(out_msg: *mut u8, out_cap: usize, msg: &str) {
    if out_msg.is_null() || out_cap == 0 {
        return;
    }
    let bytes = msg.as_bytes();
    let copy_len = bytes.len().min(out_cap.saturating_sub(1));
    if copy_len > 0 {
        let dst = slice::from_raw_parts_mut(out_msg, copy_len);
        dst.copy_from_slice(&bytes[..copy_len]);
    }
    *out_msg.add(copy_len) = 0;
}

unsafe fn cstr_to_string(ptr: *const c_char) -> Option<String> {
    if ptr.is_null() {
        return None;
    }
    CStr::from_ptr(ptr).to_str().ok().map(String::from)
}

/// Inicia uma sessão de emulação libretro.
///
/// # Safety
/// Os ponteiros `core_path`, `rom_path`, `system_dir` e `save_dir` devem ser nulos
/// ou strings C terminadas em NUL válidas durante a chamada.
#[no_mangle]
pub unsafe extern "C" fn emu_start(
    core_path: *const c_char,
    rom_path: *const c_char,
    system_dir: *const c_char,
    save_dir: *const c_char,
) -> i32 {
    ffi_catch(-3, || {
        emu_start_with_error(
            core_path,
            rom_path,
            system_dir,
            save_dir,
            std::ptr::null_mut(),
            0,
        )
    })
}

/// Inicia uma sessão de emulação libretro gravando eventual mensagem de erro em `out_msg`.
///
/// # Safety
/// Os ponteiros de entrada devem ser nulos ou strings C terminadas em NUL válidas.
/// Se `out_msg` não for nulo e `out_cap > 0`, `out_msg` deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_start_with_error(
    core_path: *const c_char,
    rom_path: *const c_char,
    system_dir: *const c_char,
    save_dir: *const c_char,
    out_msg: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        write_c_message(out_msg, out_cap, "");
        let (Some(c), Some(r), Some(sys), Some(sav)) = (
            cstr_to_string(core_path),
            cstr_to_string(rom_path),
            cstr_to_string(system_dir),
            cstr_to_string(save_dir),
        ) else {
            return -1;
        };

        let core_id = std::path::Path::new(&c)
            .file_stem()
            .and_then(|stem| stem.to_str())
            .map(|stem| stem.trim_end_matches("_libretro").to_ascii_lowercase());
        match crate::start_emulation(c, r, sys.clone(), sav) {
            Ok(()) => 0,
            Err(error) => {
                if !out_msg.is_null() && out_cap > 0 {
                    if core_id.as_deref() == Some("mednafen_saturn")
                        && !["mpr-17933.bin", "sega_101.bin"].iter()
                            .any(|file| std::path::Path::new(&sys).join(file).is_file())
                    {
                        write_c_message(out_msg, out_cap, &format!(
                            "BIOS do Saturn ausente em '{sys}'. Use mpr-17933.bin para EUA/Europa ou sega_101.bin para Japão."
                        ));
                        return -2;
                    }
                    if let Some(id @ ("pcsx2" | "lrps2")) = core_id.as_deref() {
                        let diagnostic = crate::diagnose_core_firmware(id.to_string(), sys);
                        if !diagnostic.ready {
                            write_c_message(out_msg, out_cap, &diagnostic.message);
                            return -2;
                        }
                    }
                    write_c_message(out_msg, out_cap, &error);
                }
                -2
            }
        }
    })
}

#[no_mangle]
pub extern "C" fn emu_stop() {
    ffi_catch((), crate::stop_emulation);
}

#[no_mangle]
pub extern "C" fn emu_pause() {
    ffi_catch((), crate::pause_emulation);
}

#[no_mangle]
pub extern "C" fn emu_resume() {
    ffi_catch((), crate::resume_emulation);
}

#[no_mangle]
pub extern "C" fn emu_reset() {
    ffi_catch((), crate::reset_emulation);
}

#[no_mangle]
pub extern "C" fn emu_send_input(port: u32, bitmask: u16) {
    ffi_catch((), || crate::send_input(port as usize, bitmask));
}

fn clamp_analog_axis(v: f32) -> i16 {
    if v.is_nan() {
        return 0;
    }
    (v.clamp(-1.0, 1.0) * 32767.0).round() as i16
}

/// Atualiza os eixos analógicos (`lx, ly, rx, ry` em `-1.0..=1.0`) da porta especificada (`0..4`).
/// Retorna `0` em sucesso ou `-1` se a porta for inválida.
#[no_mangle]
pub extern "C" fn emu_send_analog(port: u32, lx: f32, ly: f32, rx: f32, ry: f32) -> i32 {
    ffi_catch(-1, || {
        if port >= 4 {
            return -1;
        }
        crate::send_analog(
            port as usize,
            clamp_analog_axis(lx),
            clamp_analog_axis(ly),
            clamp_analog_axis(rx),
            clamp_analog_axis(ry),
        );
        0
    })
}

/// Lê a intensidade atual de vibração (`strong` e `weak`, `0..=65535`) da porta (`0..4`).
/// Retorna `0` em sucesso ou `-1` se a porta for inválida ou algum ponteiro for nulo.
///
/// # Safety
/// `out_strong` e `out_weak` devem ser nulos (caso em que retorna `-1`) ou apontar para
/// posições `u16` válidas e graváveis durante a chamada.
#[no_mangle]
pub unsafe extern "C" fn emu_poll_rumble(
    port: u32,
    out_strong: *mut u16,
    out_weak: *mut u16,
) -> i32 {
    ffi_catch(-1, || {
        if port >= 4 || out_strong.is_null() || out_weak.is_null() {
            return -1;
        }
        let (strong, weak) = crate::poll_rumble(port as usize);
        *out_strong = strong;
        *out_weak = weak;
        0
    })
}

#[no_mangle]
pub extern "C" fn emu_set_volume(volume: f32) {
    ffi_catch((), || crate::set_volume(volume));
}

#[no_mangle]
pub extern "C" fn emu_set_fast_forward(multiplier: f32) {
    ffi_catch((), || crate::set_fast_forward(multiplier));
}

/// Executa um passo de Rewind (retorna `0` em sucesso, `-1` se indisponível/hardcore/vazio).
#[no_mangle]
pub extern "C" fn emu_rewind_step() -> i32 {
    ffi_catch(-1, || if crate::rewind_step() { 0 } else { -1 })
}

/// Habilita (`enabled != 0`) ou desabilita (`enabled == 0`) a captura de snapshots para Rewind.
/// Retorna `0` em sucesso ou `-1` em erro interno.
#[no_mangle]
pub extern "C" fn emu_set_rewind_enabled(enabled: i32) -> i32 {
    ffi_catch(-1, || {
        crate::set_rewind_enabled(enabled != 0);
        0
    })
}

#[no_mangle]
pub extern "C" fn emu_swap_disc(disc_index: u32) {
    ffi_catch((), || crate::swap_disc(disc_index));
}

#[no_mangle]
pub extern "C" fn emu_set_switch_mode(docked: i32, controller_profile: u32) {
    ffi_catch((), || {
        crate::set_switch_mode(docked != 0, controller_profile);
    });
}

#[no_mangle]
pub extern "C" fn emu_trigger_shake_or_touch(shake: i32, touch: i32) {
    ffi_catch((), || {
        crate::trigger_shake_or_touch(shake != 0, touch != 0);
    });
}

/// Atualiza o estado contínuo da Stylus / Touchscreen (`x, y` em `-32767..=32767`).
#[no_mangle]
pub extern "C" fn emu_set_pointer(pressed: i32, x: i16, y: i16) {
    ffi_catch((), || {
        crate::set_pointer(pressed != 0, x, y);
    });
}

#[no_mangle]
pub extern "C" fn emu_set_hw_accel(enabled: i32) {
    ffi_catch((), || {
        libretro_host::callbacks::set_hw_accel_n64_psp(enabled != 0);
    });
}

/// Define a escala de resolução interna para um core específico.
///
/// # Safety
/// `core_id` deve ser nulo ou uma string C terminada em NUL válida.
#[no_mangle]
pub unsafe extern "C" fn emu_set_core_resolution(core_id: *const c_char, scale: u32) -> i32 {
    ffi_catch(-1, || {
        let Some(id) = cstr_to_string(core_id) else {
            return -1;
        };
        libretro_host::callbacks::set_core_resolution(&id, scale);
        0
    })
}

/// Retorna as atribuições de controles por porta em JSON.
///
/// # Safety
/// Se `out_json` não for nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_get_player_assignments(out_json: *mut u8, out_cap: usize) -> i32 {
    ffi_catch(-1, || {
        if out_json.is_null() || out_cap == 0 {
            return -1;
        }
        let assignments = libretro_host::winmm_pad::get_player_assignments();
        let mut map = serde_json::Map::new();
        for (port, name) in assignments.iter().enumerate() {
            map.insert(
                port.to_string(),
                serde_json::Value::String(name.clone().unwrap_or_default()),
            );
        }
        let json = serde_json::Value::Object(map).to_string();
        write_c_message(out_json, out_cap, &json);
        json.len().min(out_cap.saturating_sub(1)) as i32
    })
}

/// Atribui um dispositivo de entrada a uma porta de jogador (`0..4`).
///
/// # Safety
/// `device_name` deve ser nulo ou uma string C terminada em NUL válida.
#[no_mangle]
pub unsafe extern "C" fn emu_set_player_assignment(port: u32, device_name: *const c_char) -> i32 {
    ffi_catch(-1, || {
        if port >= 4 {
            return -1;
        }
        let name = if device_name.is_null() {
            None
        } else {
            cstr_to_string(device_name)
        };
        match libretro_host::winmm_pad::set_player_assignment(port, name.as_deref()) {
            Ok(()) => 0,
            Err(_) => -2,
        }
    })
}

/// Lista os dispositivos de entrada conectados em formato JSON.
///
/// # Safety
/// Se `out_json` não for nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_list_input_devices(out_json: *mut u8, out_cap: usize) -> i32 {
    ffi_catch(-1, || {
        if out_json.is_null() || out_cap == 0 {
            return -1;
        }
        let devs = libretro_host::winmm_pad::list_connected_devices();
        let items: Vec<serde_json::Value> = devs
            .into_iter()
            .map(|(port, name)| serde_json::json!({ "port": port, "name": name }))
            .collect();
        let json = serde_json::to_string(&items).unwrap_or_else(|_| "[]".to_string());
        write_c_message(out_json, out_cap, &json);
        items.len() as i32
    })
}

#[no_mangle]
pub extern "C" fn emu_poll_port_gamepad(port: u32) -> u32 {
    ffi_catch(0, || {
        let p = libretro_host::winmm_pad::poll_winmm_pad(port);
        if p.connected {
            0x1_0000u32 | (p.bitmask as u32)
        } else {
            0
        }
    })
}

/// Faz polling dos eixos analógicos da porta especificada (`[lx, ly, rx, ry]`).
///
/// # Safety
/// Se `out_xy` não for nulo, deve apontar para um array gravável de ao menos 4 `f32`.
#[no_mangle]
pub unsafe extern "C" fn emu_poll_port_sticks(port: u32, out_xy: *mut f32) -> i32 {
    ffi_catch(0, || {
        if out_xy.is_null() {
            return 0;
        }
        let p = libretro_host::winmm_pad::poll_winmm_pad(port);
        let out = slice::from_raw_parts_mut(out_xy, 4);
        if p.connected {
            out[0] = p.lx;
            out[1] = p.ly;
            out[2] = p.rx;
            out[3] = p.ry;
            1
        } else {
            out.fill(0.0);
            0
        }
    })
}

/// Enfileira um comando assíncrono de save state.
///
/// # Safety
/// `path` deve ser nulo ou uma string C terminada em NUL válida.
#[no_mangle]
pub unsafe extern "C" fn emu_save_state(path: *const c_char) {
    ffi_catch((), || {
        if let Some(p) = cstr_to_string(path) {
            crate::save_state(p);
        }
    });
}

/// Enfileira um comando assíncrono de load state.
///
/// # Safety
/// `path` deve ser nulo ou uma string C terminada em NUL válida.
#[no_mangle]
pub unsafe extern "C" fn emu_load_state(path: *const c_char) {
    ffi_catch((), || {
        if let Some(p) = cstr_to_string(path) {
            crate::load_state(p);
        }
    });
}

/// Retorna `1` se a sessão ativa suporta Save States (`retro_serialize_size() > 0`), ou `0` caso contrário.
#[no_mangle]
pub extern "C" fn emu_can_save_state() -> i32 {
    ffi_catch(0, || if crate::can_save_state() { 1 } else { 0 })
}

/// Retorna o `session_id` (> 0) da sessão ativa, ou `0` se não houver sessão ativa.
#[no_mangle]
pub extern "C" fn emu_current_session_id() -> u64 {
    ffi_catch(0, crate::current_session_id)
}

/// Salva o estado de forma confirmada (síncrona com timeout) e atômica.
/// Retorno: `0=Ok`, `2=Unsupported`, `3=DiskError`, `4=IncompatibleState`,
/// `5=SessionClosed`, `6=CoreFailed`, `7=Timeout`, `-1=InvalidArgs`.
///
/// # Safety
/// `path` deve ser nulo ou string C válida. `out_op_id`, se não nulo, deve apontar para um `u64` gravável.
/// `out_msg`, se não nulo e `out_msg_cap > 0`, deve apontar para um buffer gravável de ao menos `out_msg_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_save_state_ex(
    path: *const c_char,
    expected_session_id: u64,
    timeout_ms: u32,
    out_op_id: *mut u64,
    out_msg: *mut u8,
    out_msg_cap: usize,
) -> i32 {
    ffi_catch(libretro_host::StateOpStatus::CoreFailed.as_i32(), || {
        let Some(p) = cstr_to_string(path) else {
            write_c_message(out_msg, out_msg_cap, "Caminho de save state inválido.");
            return -1;
        };
        let res = crate::save_state_confirmed(p, expected_session_id, timeout_ms);
        if !out_op_id.is_null() {
            *out_op_id = res.op_id;
        }
        write_c_message(out_msg, out_msg_cap, &res.message);
        res.status.as_i32()
    })
}

/// Carrega o estado de forma confirmada (síncrona com timeout) e validada.
/// Retorno: `0=Ok`, `2=Unsupported`, `3=DiskError`, `4=IncompatibleState`,
/// `5=SessionClosed`, `6=CoreFailed`, `7=Timeout`, `-1=InvalidArgs`.
///
/// # Safety
/// `path` deve ser nulo ou string C válida. `out_op_id`, se não nulo, deve apontar para um `u64` gravável.
/// `out_msg`, se não nulo e `out_msg_cap > 0`, deve apontar para um buffer gravável de ao menos `out_msg_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_load_state_ex(
    path: *const c_char,
    expected_session_id: u64,
    timeout_ms: u32,
    out_op_id: *mut u64,
    out_msg: *mut u8,
    out_msg_cap: usize,
) -> i32 {
    ffi_catch(libretro_host::StateOpStatus::CoreFailed.as_i32(), || {
        let Some(p) = cstr_to_string(path) else {
            write_c_message(out_msg, out_msg_cap, "Caminho de save state inválido.");
            return -1;
        };
        let res = crate::load_state_confirmed(p, expected_session_id, timeout_ms);
        if !out_op_id.is_null() {
            *out_op_id = res.op_id;
        }
        write_c_message(out_msg, out_msg_cap, &res.message);
        res.status.as_i32()
    })
}

fn copy_frame_pixels_upright(
    src: &[u8],
    width: u32,
    height: u32,
    bottom_left_origin: bool,
    dst: &mut [u8],
) {
    let row_bytes = (width as usize).saturating_mul(4);
    let h = height as usize;
    let total_bytes = row_bytes.saturating_mul(h);
    if bottom_left_origin
        && row_bytes > 0
        && h > 0
        && src.len() >= total_bytes
        && dst.len() >= total_bytes
    {
        for y in 0..h {
            let src_off = (h - 1 - y) * row_bytes;
            let dst_off = y * row_bytes;
            dst[dst_off..dst_off + row_bytes]
                .copy_from_slice(&src[src_off..src_off + row_bytes]);
        }
    } else {
        let copy_len = src.len().min(dst.len());
        dst[..copy_len].copy_from_slice(&src[..copy_len]);
    }
}

/// Copia o último framebuffer RGBA8888 para `out_buf` se `frame_id != last_frame_id`.
/// Quando `fb.bottom_left_origin` é `true`, inverte as linhas verticalmente em passagem única
/// diretamente para `out_buf`, garantindo imagem sempre orientada `top-left` sem custo extra na thread de emulação.
/// Retorna o novo `frame_id` (> 0) em caso de atualização, ou `0` se não houver frame novo.
///
/// # Safety
/// `out_buf` deve apontar para um buffer gravável de ao menos `out_cap` bytes (quando não nulo).
/// `out_width` e `out_height`, quando não nulos, devem apontar para `u32` graváveis.
#[no_mangle]
pub unsafe extern "C" fn emu_copy_frame(
    last_frame_id: u64,
    out_buf: *mut u8,
    out_cap: usize,
    out_width: *mut u32,
    out_height: *mut u32,
) -> u64 {
    ffi_catch(0, || {
        if out_buf.is_null() || out_width.is_null() || out_height.is_null() {
            return 0;
        }
        crate::with_latest_frame(|fb| {
            if fb.frame_id == 0 || fb.frame_id == last_frame_id {
                return 0;
            }
            // O Flutter usa as dimensões para ampliar o buffer e tentar de novo.
            if out_cap == 0 || fb.pixels_rgba.len() > out_cap {
                *out_width = fb.width;
                *out_height = fb.height;
                return 0;
            }

            if !fb.pixels_rgba.is_empty() {
                let dst = slice::from_raw_parts_mut(out_buf, fb.pixels_rgba.len());
                copy_frame_pixels_upright(
                    &fb.pixels_rgba,
                    fb.width,
                    fb.height,
                    fb.bottom_left_origin,
                    dst,
                );
            }
            *out_width = fb.width;
            *out_height = fb.height;
            fb.frame_id
        })
        .unwrap_or(0)
    })
}

#[cfg(target_os = "android")]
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
#[cfg(target_os = "android")]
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

/// Verifica se um core está instalado em `cores_dir`.
///
/// # Safety
/// `cores_dir` e `core_id` devem ser nulos ou strings C terminadas em NUL válidas.
#[no_mangle]
pub unsafe extern "C" fn emu_is_core_installed(
    cores_dir: *const c_char,
    core_id: *const c_char,
) -> i32 {
    ffi_catch(0, || {
        let (Some(dir), Some(id)) = (cstr_to_string(cores_dir), cstr_to_string(core_id)) else {
            return 0;
        };
        if crate::is_core_installed(dir, id) { 1 } else { 0 }
    })
}

/// Instala um core a partir do JSON do catálogo.
///
/// # Safety
/// `cores_dir`, `catalog_json` e `core_id` devem ser nulos ou strings C terminadas em NUL válidas.
#[no_mangle]
pub unsafe extern "C" fn emu_install_core(
    cores_dir: *const c_char,
    catalog_json: *const c_char,
    core_id: *const c_char,
) -> i32 {
    ffi_catch(-3, || {
        let (Some(dir), Some(cat), Some(id)) = (
            cstr_to_string(cores_dir),
            cstr_to_string(catalog_json),
            cstr_to_string(core_id),
        ) else {
            return -1;
        };
        match crate::install_core(dir, cat, id) {
            Ok(_) => 0,
            Err(_) => -2,
        }
    })
}

/// Remove um core instalado de `cores_dir`.
///
/// # Safety
/// `cores_dir` e `core_id` devem ser nulos ou strings C terminadas em NUL válidas.
#[no_mangle]
pub unsafe extern "C" fn emu_remove_core(
    cores_dir: *const c_char,
    core_id: *const c_char,
) -> i32 {
    ffi_catch(-3, || {
        let (Some(dir), Some(id)) = (cstr_to_string(cores_dir), cstr_to_string(core_id)) else {
            return -1;
        };
        match crate::remove_core(dir, id) {
            Ok(()) => 0,
            Err(_) => -2,
        }
    })
}

/// Baixa/retorna o caminho local da capa (`libretro-thumbnails`) gravando UTF-8 em `out_buf`.
/// Retorna o tamanho em bytes (>0) em caso de sucesso, ou 0 se não encontrada.
///
/// # Safety
/// Os ponteiros de entrada devem ser nulos ou strings C válidas.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_fetch_cover(
    cache_root: *const c_char,
    system: *const c_char,
    title: *const c_char,
    crc32: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> usize {
    ffi_catch(0, || {
        if out_buf.is_null() || out_cap == 0 {
            return 0;
        }
        let (Some(root), Some(sys), Some(t), Some(crc)) = (
            cstr_to_string(cache_root),
            cstr_to_string(system),
            cstr_to_string(title),
            cstr_to_string(crc32),
        ) else {
            return 0;
        };
        let Ok(path) = crate::fetch_cover(root, sys, t, crc) else {
            return 0;
        };
        let bytes = path.as_bytes();
        if bytes.len() >= out_cap {
            return 0;
        }
        if !bytes.is_empty() {
            let dst = slice::from_raw_parts_mut(out_buf, bytes.len());
            dst.copy_from_slice(bytes);
        }
        *out_buf.add(bytes.len()) = 0;
        bytes.len()
    })
}

/// Valida um arquivo de BIOS contra o hash MD5 esperado.
/// Retorna `1` se válido, `0` se inválido, `-1` se erro de leitura.
///
/// # Safety
/// `path` e `expected_md5` devem ser nulos ou strings C terminadas em NUL válidas.
#[no_mangle]
pub unsafe extern "C" fn emu_validate_bios(
    path: *const c_char,
    expected_md5: *const c_char,
) -> i32 {
    ffi_catch(-1, || {
        let (Some(p), Some(md5)) = (cstr_to_string(path), cstr_to_string(expected_md5)) else {
            return -1;
        };
        match crate::validate_bios(p, md5) {
            Ok(res) => {
                if res.valid { 1 } else { 0 }
            }
            Err(_) => -1,
        }
    })
}

/// Abre um emulador standalone externo (ex: RPCS3, Cemu, Ryujinx, Vita3K) passando a ROM.
struct StandaloneSession {
    child: std::process::Child,
    started_at: std::time::Instant,
    stop_watcher: std::sync::Arc<std::sync::atomic::AtomicBool>,
}

static LAST_STANDALONE: std::sync::Mutex<Option<StandaloneSession>> =
    std::sync::Mutex::new(None);

#[cfg(target_os = "windows")]
fn send_wm_close_to_pid(target_pid: u32) {
    use std::ffi::c_void;

    const WM_CLOSE: u32 = 0x0010;
    type EnumWindowsProc = unsafe extern "system" fn(hwnd: *mut c_void, lparam: isize) -> i32;

    #[link(name = "user32")]
    extern "system" {
        fn EnumWindows(lpEnumFunc: EnumWindowsProc, lParam: isize) -> i32;
        fn GetWindowThreadProcessId(hWnd: *mut c_void, lpdwProcessId: *mut u32) -> u32;
        fn PostMessageW(hWnd: *mut c_void, Msg: u32, wParam: usize, lParam: isize) -> i32;
    }

    unsafe extern "system" fn enum_cb(hwnd: *mut c_void, lparam: isize) -> i32 {
        let target = lparam as u32;
        let mut pid: u32 = 0;
        GetWindowThreadProcessId(hwnd, &mut pid);
        if pid == target {
            PostMessageW(hwnd, WM_CLOSE, 0, 0);
        }
        1
    }

    unsafe {
        EnumWindows(enum_cb, target_pid as isize);
    }
}

#[cfg(not(target_os = "windows"))]
fn send_wm_close_to_pid(_target_pid: u32) {}

fn spawn_standalone_exit_watcher(
    pid: u32,
    stop: std::sync::Arc<std::sync::atomic::AtomicBool>,
) {
    use std::sync::atomic::Ordering;
    use std::time::{Duration, Instant};

    // Select (bit 2) + Start (bit 3)
    const EXIT_COMBO: u16 = (1 << 2) | (1 << 3);

    let _ = std::thread::Builder::new()
        .name("standalone-exit-watcher".to_string())
        .spawn(move || {
            let mut hold_start: Option<Instant> = None;
            let mut idle_ticks: u32 = 0;

            while !stop.load(Ordering::Relaxed) {
                std::thread::sleep(Duration::from_millis(50));
                if stop.load(Ordering::Relaxed) {
                    break;
                }

                // Periodically check if the process already exited on its own.
                idle_ticks = idle_ticks.wrapping_add(1);
                if idle_ticks.is_multiple_of(20) {
                    let still_running = LAST_STANDALONE
                        .lock()
                        .ok()
                        .and_then(|mut guard| {
                            guard.as_mut().map(|s| {
                                s.child.id() == pid && s.child.try_wait().ok().flatten().is_none()
                            })
                        })
                        .unwrap_or(false);
                    if !still_running {
                        break;
                    }
                }

                let ports = libretro_host::winmm_pad::poll_all_ports();
                let combo_held = ports
                    .iter()
                    .any(|pad| pad.connected && (pad.bitmask & EXIT_COMBO) == EXIT_COMBO);

                if combo_held {
                    let started = *hold_start.get_or_insert_with(Instant::now);
                    if started.elapsed() >= Duration::from_secs(2) {
                        send_wm_close_to_pid(pid);
                        // Wait up to 2s for graceful exit, then fallback to kill().
                        let deadline = Instant::now() + Duration::from_secs(2);
                        while Instant::now() < deadline && !stop.load(Ordering::Relaxed) {
                            let exited = LAST_STANDALONE
                                .lock()
                                .ok()
                                .map(|mut guard| match guard.as_mut() {
                                    Some(s) if s.child.id() == pid => {
                                        s.child.try_wait().ok().flatten().is_some()
                                    }
                                    _ => true,
                                })
                                .unwrap_or(true);
                            if exited {
                                return;
                            }
                            std::thread::sleep(Duration::from_millis(100));
                        }
                        if let Ok(mut guard) = LAST_STANDALONE.lock() {
                            if let Some(s) = guard.as_mut() {
                                if s.child.id() == pid && s.child.try_wait().ok().flatten().is_none()
                                {
                                    let _ = s.child.kill();
                                }
                            }
                        }
                        break;
                    }
                } else {
                    hold_start = None;
                }
            }
        });
}

fn resolve_rpcs3_target(rom: &str) -> String {
    let p = std::path::Path::new(rom);
    if p.is_dir() {
        let eboot_ps3 = p.join("PS3_GAME").join("USRDIR").join("EBOOT.BIN");
        if eboot_ps3.is_file() {
            return eboot_ps3.to_string_lossy().into_owned();
        }
        let eboot_usr = p.join("USRDIR").join("EBOOT.BIN");
        if eboot_usr.is_file() {
            return eboot_usr.to_string_lossy().into_owned();
        }
    }
    rom.to_string()
}

/// Consulta o status da sessão standalone atual.
/// Retorna `1` enquanto o processo está rodando, `0` quando encerrou (gravando segundos decorridos
/// em `out_elapsed_secs`), ou `-1` se não houver sessão ativa.
///
/// # Safety
/// `out_elapsed_secs`, se não nulo, deve apontar para um `u32` gravável.
#[no_mangle]
pub unsafe extern "C" fn emu_poll_standalone_session(out_elapsed_secs: *mut u32) -> i32 {
    ffi_catch(-1, || {
        let Ok(mut guard) = LAST_STANDALONE.lock() else {
            return -1;
        };
        let Some(session) = guard.as_mut() else {
            return -1;
        };
        let elapsed = session.started_at.elapsed().as_secs().min(u32::MAX as u64) as u32;
        match session.child.try_wait() {
            Ok(Some(_status)) => {
                session
                    .stop_watcher
                    .store(true, std::sync::atomic::Ordering::Relaxed);
                if !out_elapsed_secs.is_null() {
                    *out_elapsed_secs = elapsed;
                }
                *guard = None;
                0
            }
            Ok(None) => {
                if !out_elapsed_secs.is_null() {
                    *out_elapsed_secs = elapsed;
                }
                1
            }
            Err(_) => {
                session
                    .stop_watcher
                    .store(true, std::sync::atomic::Ordering::Relaxed);
                if !out_elapsed_secs.is_null() {
                    *out_elapsed_secs = elapsed;
                }
                *guard = None;
                0
            }
        }
    })
}

/// Inicia um emulador standalone externo passando a ROM informada.
///
/// # Safety
/// `exe_path` e `rom_path` devem ser nulos ou strings C terminadas em NUL válidas.
#[no_mangle]
pub unsafe extern "C" fn emu_launch_standalone(
    exe_path: *const c_char,
    rom_path: *const c_char,
) -> i32 {
    ffi_catch(-3, || {
        let (Some(exe), Some(rom)) = (cstr_to_string(exe_path), cstr_to_string(rom_path)) else {
            return -1;
        };
        // Encerra qualquer instância anterior travada em segundo plano para evitar lock de saves/NAND.
        if let Ok(mut guard) = LAST_STANDALONE.lock() {
            if let Some(mut prev) = guard.take() {
                prev.stop_watcher
                    .store(true, std::sync::atomic::Ordering::Relaxed);
                if prev.child.try_wait().ok().flatten().is_none() {
                    let _ = prev.child.kill();
                    let _ = prev.child.wait();
                }
            }
        }
        let exe_lower = std::path::Path::new(&exe)
            .file_name()
            .and_then(|n| n.to_str())
            .unwrap_or("")
            .to_lowercase();
        let mut cmd = std::process::Command::new(&exe);
        #[cfg(target_os = "windows")]
        {
            use std::os::windows::process::CommandExt;
            // CREATE_NO_WINDOW: oculta completamente janelas de console (ex.: Ryujinx Console).
            cmd.creation_flags(0x0800_0000);
        }
        if let Some(parent) = std::path::Path::new(&exe).parent() {
            cmd.current_dir(parent);
            if exe_lower.contains("ryujinx") || exe_lower.contains("eden") {
                let cfg_path = parent.join("portable").join("Config.json");
                if let Ok(raw) = std::fs::read_to_string(&cfg_path) {
                    let updated = raw
                        .replace("\"show_console\": true", "\"show_console\": false")
                        .replace("\"show_confirm_exit\": true", "\"show_confirm_exit\": false")
                        .replace(
                            "\"check_updates_on_start\": true",
                            "\"check_updates_on_start\": false",
                        );
                    if updated != raw {
                        let _ = std::fs::write(&cfg_path, updated);
                    }
                }
            }
            if exe_lower.contains("rpcs3") {
                let gui_dir = parent.join("GuiConfigs");
                let qss_path = gui_dir.join("UniversalEmu.qss");
                if !qss_path.exists() {
                    let _ = std::fs::create_dir_all(&gui_dir);
                    let _ = std::fs::write(
                        &qss_path,
                        include_str!("../../../app/assets/themes/UniversalEmu.qss"),
                    );
                }
            }
        }
        if exe_lower.contains("ryujinx") || exe_lower.contains("eden") || exe_lower.contains("yuzu")
        {
            cmd.arg("--fullscreen").arg(&rom);
        } else if exe_lower.contains("cemu") {
            cmd.arg("-f").arg("-g").arg(&rom);
        } else if exe_lower.contains("rpcs3") {
            let target = resolve_rpcs3_target(&rom);
            cmd.arg("--no-gui").arg(&target);
        } else if exe_lower.contains("vita3k") {
            // Vita3K takes a content path as a positional argument. Its -r
            // option takes an already installed title ID.
            cmd.arg("--fullscreen").arg(&rom);
        } else {
            cmd.arg(&rom);
        }
        match cmd.spawn() {
            Ok(child) => {
                let pid = child.id();
                let stop = std::sync::Arc::new(std::sync::atomic::AtomicBool::new(false));
                if let Ok(mut guard) = LAST_STANDALONE.lock() {
                    *guard = Some(StandaloneSession {
                        child,
                        started_at: std::time::Instant::now(),
                        stop_watcher: std::sync::Arc::clone(&stop),
                    });
                }
                spawn_standalone_exit_watcher(pid, stop);
                0
            }
            Err(_) => -2,
        }
    })
}

/// Faz polling do primeiro gamepad físico conectado para navegação de UI.
/// Bit 31 indica se há ao menos 1 gamepad conectado.
/// Bits 0..11 representam os botões pressionados:
/// 0=B(South), 1=Y(West), 2=Select, 3=Start, 4=Up, 5=Down, 6=Left, 7=Right,
/// 8=A(East), 9=X(North), 10=L1(LeftTrigger), 11=R1(RightTrigger).
#[no_mangle]
pub extern "C" fn emu_poll_ui_gamepad() -> u32 {
    ffi_catch(0, || {
        // Combina TODAS as portas conectadas. Um backend pode expor um controle
        // "fantasma" ocioso em uma porta (XInput/gilrs/WinMM) enquanto o controle
        // real aparece em outra (HID). Ler apenas a primeira porta faria a UI
        // ignorar os botões do controle ativo.
        let ports = libretro_host::winmm_pad::poll_all_ports();
        let mut mask = 0u32;
        let mut connected = false;
        for pad in ports.iter().filter(|pad| pad.connected) {
            connected = true;
            mask |= pad.bitmask as u32;
        }
        if connected {
            (1 << 31) | mask
        } else {
            0
        }
    })
}

/// Retorna a posição atual dos analógicos (`lx, ly, rx, ry` em -1.0..1.0) para visualização ao vivo.
///
/// # Safety
/// `out_lx`, `out_ly`, `out_rx` e `out_ry`, quando não nulos, devem apontar para `f32` graváveis.
#[no_mangle]
pub unsafe extern "C" fn emu_poll_ui_sticks(
    out_lx: *mut f32,
    out_ly: *mut f32,
    out_rx: *mut f32,
    out_ry: *mut f32,
) -> i32 {
    ffi_catch(0, || {
        if out_lx.is_null() || out_ly.is_null() || out_rx.is_null() || out_ry.is_null() {
            return 0;
        }
        let ports = libretro_host::winmm_pad::poll_all_ports();
        // Escolhe a porta com maior deflexão para o preview refletir o controle
        // que o jogador está realmente usando, mesmo que exista um pad ocioso
        // enumerado antes dele.
        let mut best: Option<&libretro_host::winmm_pad::PadSnapshot> = None;
        let mut best_mag = -1.0f32;
        for pad in ports.iter().filter(|pad| pad.connected) {
            let mag = pad
                .lx
                .abs()
                .max(pad.ly.abs())
                .max(pad.rx.abs())
                .max(pad.ry.abs());
            if mag > best_mag {
                best_mag = mag;
                best = Some(pad);
            }
        }
        if let Some(pad) = best {
            *out_lx = pad.lx;
            *out_ly = pad.ly;
            *out_rx = pad.rx;
            *out_ry = pad.ry;
            return 1;
        }
        *out_lx = 0.0;
        *out_ly = 0.0;
        *out_rx = 0.0;
        *out_ry = 0.0;
        0
    })
}

unsafe fn write_bytes_to_buf(out_buf: *mut u8, out_cap: usize, bytes: &[u8]) -> i32 {
    if out_buf.is_null() || out_cap == 0 {
        return -1;
    }
    if bytes.len() > out_cap {
        return -10;
    }
    if !bytes.is_empty() {
        let dst = slice::from_raw_parts_mut(out_buf, bytes.len());
        dst.copy_from_slice(bytes);
    }
    bytes.len() as i32
}

/// Define o sistema da próxima sessão para identificação no RetroAchievements.
///
/// # Safety
/// `system` deve ser nulo ou uma string C terminada em NUL válida.
#[no_mangle]
pub unsafe extern "C" fn emu_ra_set_next_system(system: *const c_char) {
    ffi_catch((), || {
        if let Some(sys) = cstr_to_string(system) {
            crate::set_next_system(sys);
        }
    });
}

/// Realiza login no RetroAchievements com usuário e senha.
///
/// # Safety
/// `username` e `password` devem ser nulos ou strings C válidas.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_ra_login_password(
    username: *const c_char,
    password: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let (Some(u), Some(p)) = (cstr_to_string(username), cstr_to_string(password)) else {
            return -1;
        };
        match crate::ra_login_with_password(u, p) {
            Ok(json) => write_bytes_to_buf(out_buf, out_cap, json.as_bytes()),
            Err(err) => {
                let _ = write_bytes_to_buf(out_buf, out_cap, err.as_bytes());
                -2
            }
        }
    })
}

/// Realiza login no RetroAchievements com usuário e token.
///
/// # Safety
/// `username` e `token` devem ser nulos ou strings C válidas.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_ra_login_token(
    username: *const c_char,
    token: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let (Some(u), Some(t)) = (cstr_to_string(username), cstr_to_string(token)) else {
            return -1;
        };
        match crate::ra_login_with_token(u, t) {
            Ok(json) => write_bytes_to_buf(out_buf, out_cap, json.as_bytes()),
            Err(err) => {
                let _ = write_bytes_to_buf(out_buf, out_cap, err.as_bytes());
                -2
            }
        }
    })
}

#[no_mangle]
pub extern "C" fn emu_ra_logout() {
    ffi_catch((), crate::ra_logout);
}

/// Obtém os dados do usuário autenticado no RetroAchievements em JSON.
///
/// # Safety
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_ra_user_info(out_buf: *mut u8, out_cap: usize) -> i32 {
    ffi_catch(-1, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        match crate::ra_get_user_info() {
            Some(json) => write_bytes_to_buf(out_buf, out_cap, json.as_bytes()),
            None => 0,
        }
    })
}

#[no_mangle]
pub extern "C" fn emu_ra_set_hardcore(enabled: i32) {
    ffi_catch((), || crate::ra_set_hardcore(enabled != 0));
}

/// Obtém o resumo do jogo atual no RetroAchievements em JSON.
///
/// # Safety
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_ra_game_summary(out_buf: *mut u8, out_cap: usize) -> i32 {
    ffi_catch(-1, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        match crate::ra_get_game_summary() {
            Some(json) => write_bytes_to_buf(out_buf, out_cap, json.as_bytes()),
            None => 0,
        }
    })
}

/// Coleta eventos pendentes do RetroAchievements em JSON.
///
/// # Safety
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_ra_poll_events(out_buf: *mut u8, out_cap: usize) -> i32 {
    ffi_catch(-1, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let json = crate::ra_poll_events();
        write_bytes_to_buf(out_buf, out_cap, json.as_bytes())
    })
}

/// Pré-visualiza as conquistas de uma ROM no RetroAchievements.
///
/// # Safety
/// `system` e `rom_path` devem ser nulos ou strings C válidas.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_ra_preview_game(
    system: *const c_char,
    rom_path: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let (Some(sys), Some(rom)) = (cstr_to_string(system), cstr_to_string(rom_path)) else {
            return -1;
        };
        match crate::ra_preview_game(sys, rom) {
            Ok(json) => write_bytes_to_buf(out_buf, out_cap, json.as_bytes()),
            Err(err) => {
                let _ = write_bytes_to_buf(out_buf, out_cap, err.as_bytes());
                -2
            }
        }
    })
}

/// Consulta a versão do firmware de Switch instalado.
///
/// # Safety
/// `cores_dir` e `system_dir` devem ser nulos ou strings C válidas.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_switch_get_firmware_version(
    cores_dir: *const c_char,
    system_dir: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let (Some(cores), Some(sys)) = (cstr_to_string(cores_dir), cstr_to_string(system_dir))
        else {
            return -1;
        };
        match libretro_host::switch_firmware_op(
            std::path::Path::new(&cores),
            std::path::Path::new(&sys),
            None,
        ) {
            Ok(ver) => write_bytes_to_buf(out_buf, out_cap, ver.as_bytes()),
            Err(err) => {
                let _ = write_bytes_to_buf(out_buf, out_cap, err.as_bytes());
                -2
            }
        }
    })
}

/// Instala firmware de Switch a partir de `source_path`.
///
/// # Safety
/// `cores_dir`, `system_dir` e `source_path` devem ser nulos ou strings C válidas.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_switch_install_firmware(
    cores_dir: *const c_char,
    system_dir: *const c_char,
    source_path: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let (Some(cores), Some(sys), Some(src)) = (
            cstr_to_string(cores_dir),
            cstr_to_string(system_dir),
            cstr_to_string(source_path),
        ) else {
            return -1;
        };
        match libretro_host::switch_firmware_op(
            std::path::Path::new(&cores),
            std::path::Path::new(&sys),
            Some(&src),
        ) {
            Ok(ver) => write_bytes_to_buf(out_buf, out_cap, ver.as_bytes()),
            Err(err) => {
                let _ = write_bytes_to_buf(out_buf, out_cap, err.as_bytes());
                -2
            }
        }
    })
}

/// Diagnostica requisitos de BIOS/firmware para um core (ex: `ue_ps3`, `ue_vita`, `ue_wiiu`)
/// e grava o JSON `CoreFirmwareDiagnostic` em `out_buf`.
///
/// # Safety
/// `core_id` e `system_dir` devem ser nulos ou strings C válidas.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_diagnose_core_firmware(
    core_id: *const c_char,
    system_dir: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let (Some(id), Some(sys)) = (cstr_to_string(core_id), cstr_to_string(system_dir)) else {
            return -1;
        };
        let diag = crate::diagnose_core_firmware(id, sys);
        match serde_json::to_string(&diag) {
            Ok(json) => write_bytes_to_buf(out_buf, out_cap, json.as_bytes()),
            Err(_) => -2,
        }
    })
}

/// Compacta todos os saves de `save_dir` em um arquivo ZIP em `dest_zip_path`.
/// Retorna a quantidade de arquivos exportados (>= 0), `-1` para ponteiros inválidos, ou `-2` em erro de I/O.
///
/// # Safety
/// `save_dir` e `dest_zip_path` devem ser nulos ou strings C terminadas em NUL válidas.
#[no_mangle]
pub unsafe extern "C" fn emu_export_saves_zip(
    save_dir: *const c_char,
    dest_zip_path: *const c_char,
) -> i32 {
    ffi_catch(-3, || {
        let (Some(src), Some(dst)) = (cstr_to_string(save_dir), cstr_to_string(dest_zip_path))
        else {
            return -1;
        };
        match crate::export_saves_zip(src, dst) {
            Ok(count) => count as i32,
            Err(_) => -2,
        }
    })
}

/// Restaura saves de um arquivo ZIP em `zip_path` para `save_dir` (com proteção contra Zip Slip e backup prévio).
/// Retorna a quantidade de arquivos importados (>= 0), `-1` para ponteiros inválidos, ou `-2` em erro.
///
/// # Safety
/// `save_dir` e `zip_path` devem ser nulos ou strings C terminadas em NUL válidas.
#[no_mangle]
pub unsafe extern "C" fn emu_import_saves_zip(
    save_dir: *const c_char,
    zip_path: *const c_char,
) -> i32 {
    ffi_catch(-3, || {
        let (Some(dir), Some(zip)) = (cstr_to_string(save_dir), cstr_to_string(zip_path)) else {
            return -1;
        };
        match crate::import_saves_zip(std::path::Path::new(&dir), std::path::Path::new(&zip)) {
            Ok(count) => count as i32,
            Err(_) => -2,
        }
    })
}

/// Protege um segredo UTF-8 usando Windows DPAPI (`CryptProtectData`), gravando o
/// resultado em Base64 UTF-8 em `out_buf`.
/// Retorna a quantidade de bytes gravados (`>= 0`) em sucesso, ou `< 0` em erro
/// (`-1` argumentos inválidos, `-2` falha/indisponível na plataforma, `-3` pânico, `-10` buffer insuficiente).
///
/// # Safety
/// `plain` deve ser nulo ou uma string C terminada em NUL válida.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_protect_secret(
    plain: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let Some(text) = cstr_to_string(plain) else {
            return -1;
        };
        match crate::secret::protect_secret(&text) {
            Ok(cipher_b64) => write_bytes_to_buf(out_buf, out_cap, cipher_b64.as_bytes()),
            Err(_) => -2,
        }
    })
}

/// Desprotege um segredo em Base64 gerado por `emu_protect_secret` usando Windows DPAPI (`CryptUnprotectData`),
/// gravando o texto UTF-8 original em `out_buf`.
/// Retorna a quantidade de bytes gravados (`>= 0`) em sucesso, ou `< 0` em erro
/// (`-1` argumentos inválidos, `-2` falha/indisponível na plataforma, `-3` pânico, `-10` buffer insuficiente).
///
/// # Safety
/// `cipher_b64` deve ser nulo ou uma string C terminada em NUL válida.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_unprotect_secret(
    cipher_b64: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let Some(cipher) = cstr_to_string(cipher_b64) else {
            return -1;
        };
        match crate::secret::unprotect_secret(&cipher) {
            Ok(plain) => write_bytes_to_buf(out_buf, out_cap, plain.as_bytes()),
            Err(_) => -2,
        }
    })
}

/// Retorna as opções dinâmicas do core ativo em formato JSON (`CoreOptionEntry[]`), gravando UTF-8 em `out_buf`.
/// Retorna a quantidade de bytes gravados (`>= 0`) em sucesso, `-1` para argumentos inválidos,
/// `-3` em pânico ou `-10` se `out_cap` for insuficiente.
///
/// # Safety
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_get_core_options_json(out_buf: *mut u8, out_cap: usize) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let json = crate::get_core_options_json();
        write_bytes_to_buf(out_buf, out_cap, json.as_bytes())
    })
}

/// Define uma opção dinâmica do core em tempo real e persiste o override em disco.
/// Retorna `0` em sucesso, `-1` se `key` ou `value` for nulo/UTF-8 inválido, `-2` se a chave for vazia, ou `-3` em pânico.
///
/// # Safety
/// `key` e `value` devem ser nulos ou strings C terminadas em NUL válidas.
#[no_mangle]
pub unsafe extern "C" fn emu_set_core_option(
    key: *const c_char,
    value: *const c_char,
) -> i32 {
    ffi_catch(-3, || {
        let (Some(k), Some(v)) = (cstr_to_string(key), cstr_to_string(value)) else {
            return -1;
        };
        if crate::set_core_option(k, v) {
            0
        } else {
            -2
        }
    })
}

/// Reseta todos os cheats ativos na sessão de emulação.
/// Retorna `0` em sucesso, `-2` se não houver sessão ativa, ou `-3` em pânico.
#[no_mangle]
pub extern "C" fn emu_cheat_reset() -> i32 {
    ffi_catch(-3, crate::cheat_reset)
}

/// Aplica (`enabled != 0`) ou desativa (`enabled == 0`) um cheat no índice especificado.
/// Retorna `0` em sucesso, `-1` para ponteiro nulo/UTF-8 inválido, `-2` se não houver sessão ativa,
/// `-3` em pânico, ou `-4` (`HARDCORE_LOCKED`) se RetroAchievements Hardcore estiver ativo e `enabled != 0`.
///
/// # Safety
/// `code` deve ser nulo ou uma string C terminada em NUL válida.
#[no_mangle]
pub unsafe extern "C" fn emu_cheat_set(
    index: u32,
    enabled: i32,
    code: *const c_char,
) -> i32 {
    ffi_catch(-3, || {
        let Some(code_str) = cstr_to_string(code) else {
            return -1;
        };
        crate::cheat_set(index, enabled != 0, code_str)
    })
}

/// Copia as últimas linhas do ring buffer de logs (até 500 linhas, separadas por `\n`) em UTF-8 para `out_buf`.
/// Retorna a quantidade de bytes gravados (`>= 0`) em sucesso, `-1` para argumentos inválidos,
/// `-3` em pânico ou `-10` se `out_cap` for insuficiente.
///
/// # Safety
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_get_recent_logs(out_buf: *mut u8, out_cap: usize) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let logs = crate::logger::get_recent_logs();
        write_bytes_to_buf(out_buf, out_cap, logs.as_bytes())
    })
}

/// Registra uma mensagem no logger em memória (ring buffer de 500 linhas) e arquivo rotativo.
/// Níveis: `0=DEBUG`, `1=INFO`, `2=WARN`, `3=ERROR`.
/// Retorna `0` em sucesso, `-1` se `msg` for nulo/UTF-8 inválido, ou `-3` em pânico.
///
/// # Safety
/// `msg` deve ser nulo ou uma string C terminada em NUL válida.
#[no_mangle]
pub unsafe extern "C" fn emu_log_message(level: i32, msg: *const c_char) -> i32 {
    ffi_catch(-3, || {
        let Some(text) = cstr_to_string(msg) else {
            return -1;
        };
        crate::logger::log_message(level, &text);
        0
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::ffi::CString;

    #[test]
    fn ffi_catch_prevents_unwind() {
        let val = ffi_catch(-99, || {
            panic!("simulated panic across FFI");
        });
        assert_eq!(val, -99);
    }

    #[test]
    fn ffi_save_and_load_state_ex_handle_closed_session_and_null_path() {
        unsafe {
            assert_eq!(emu_can_save_state(), 0);
            assert_eq!(emu_current_session_id(), 0);

            let mut op_id: u64 = 0;
            let mut msg = [0u8; 256];
            let rc_null = emu_save_state_ex(
                std::ptr::null(),
                0,
                500,
                &mut op_id,
                msg.as_mut_ptr(),
                msg.len(),
            );
            assert_eq!(rc_null, -1);

            let path = CString::new("slot1.state").unwrap();
            let rc_closed = emu_save_state_ex(
                path.as_ptr(),
                0,
                500,
                &mut op_id,
                msg.as_mut_ptr(),
                msg.len(),
            );
            assert_eq!(rc_closed, libretro_host::StateOpStatus::SessionClosed.as_i32());
            assert!(op_id > 0);
        }
    }

    #[test]
    fn ffi_rejects_null_pointers_and_zero_capacity() {
        unsafe {
            let mut buf = [0u8; 16];
            assert_eq!(emu_get_player_assignments(std::ptr::null_mut(), 16), -1);
            assert_eq!(emu_get_player_assignments(buf.as_mut_ptr(), 0), -1);
            assert_eq!(emu_list_input_devices(std::ptr::null_mut(), 16), -1);
            assert_eq!(emu_list_input_devices(buf.as_mut_ptr(), 0), -1);
            assert_eq!(emu_ra_user_info(std::ptr::null_mut(), 16), -1);
            assert_eq!(emu_ra_user_info(buf.as_mut_ptr(), 0), -1);
            assert_eq!(emu_ra_game_summary(std::ptr::null_mut(), 16), -1);
            assert_eq!(emu_ra_game_summary(buf.as_mut_ptr(), 0), -1);
            assert_eq!(emu_ra_poll_events(std::ptr::null_mut(), 16), -1);
            assert_eq!(emu_ra_poll_events(buf.as_mut_ptr(), 0), -1);
            assert_eq!(
                emu_diagnose_core_firmware(std::ptr::null(), std::ptr::null(), buf.as_mut_ptr(), 16),
                -1
            );
            assert_eq!(
                emu_diagnose_core_firmware(std::ptr::null(), std::ptr::null(), buf.as_mut_ptr(), 0),
                -1
            );
            assert_eq!(
                emu_fetch_cover(
                    std::ptr::null(),
                    std::ptr::null(),
                    std::ptr::null(),
                    std::ptr::null(),
                    std::ptr::null_mut(),
                    0
                ),
                0
            );
            assert_eq!(
                emu_copy_frame(0, std::ptr::null_mut(), 0, std::ptr::null_mut(), std::ptr::null_mut()),
                0
            );
            assert_eq!(emu_import_saves_zip(std::ptr::null(), std::ptr::null()), -1);
            assert_eq!(emu_protect_secret(std::ptr::null(), buf.as_mut_ptr(), 16), -1);
            assert_eq!(emu_protect_secret(std::ptr::null(), std::ptr::null_mut(), 16), -1);
            assert_eq!(emu_protect_secret(std::ptr::null(), buf.as_mut_ptr(), 0), -1);
            assert_eq!(emu_unprotect_secret(std::ptr::null(), buf.as_mut_ptr(), 16), -1);
            assert_eq!(emu_unprotect_secret(std::ptr::null(), std::ptr::null_mut(), 16), -1);
            assert_eq!(emu_unprotect_secret(std::ptr::null(), buf.as_mut_ptr(), 0), -1);
            assert_eq!(emu_set_rewind_enabled(1), 0);
            assert_eq!(emu_rewind_step(), -1);
            let mut strong = 0u16;
            let mut weak = 0u16;
            assert_eq!(emu_poll_rumble(0, std::ptr::null_mut(), &mut weak), -1);
            assert_eq!(emu_poll_rumble(0, &mut strong, std::ptr::null_mut()), -1);
            assert_eq!(
                emu_poll_rumble(0, std::ptr::null_mut(), std::ptr::null_mut()),
                -1
            );
            assert_eq!(emu_poll_rumble(4, &mut strong, &mut weak), -1);
            assert_eq!(emu_get_core_options_json(std::ptr::null_mut(), 16), -1);
            assert_eq!(emu_get_core_options_json(buf.as_mut_ptr(), 0), -1);
            assert_eq!(emu_set_core_option(std::ptr::null(), std::ptr::null()), -1);
            assert_eq!(emu_cheat_set(0, 1, std::ptr::null()), -1);
            assert_eq!(emu_get_recent_logs(std::ptr::null_mut(), 16), -1);
            assert_eq!(emu_get_recent_logs(buf.as_mut_ptr(), 0), -1);
            assert_eq!(emu_log_message(1, std::ptr::null()), -1);
        }
    }

    #[test]
    fn ffi_cheat_hardcore_lock_returns_minus_4() {
        use std::sync::atomic::Ordering;

        let code = CString::new("7E0010:99").unwrap();
        crate::CHEAT_HARDCORE_TEST_OVERRIDE.store(true, Ordering::SeqCst);
        unsafe {
            assert_eq!(
                emu_cheat_set(0, 1, code.as_ptr()),
                crate::CHEAT_ERR_HARDCORE_LOCKED
            );
            assert_eq!(emu_cheat_set(0, 1, code.as_ptr()), -4);
            // Desativar cheat (enabled == 0) não é bloqueado por Hardcore Lock (sem sessão retorna -2).
            assert_ne!(emu_cheat_set(0, 0, code.as_ptr()), -4);
        }
        crate::CHEAT_HARDCORE_TEST_OVERRIDE.store(false, Ordering::SeqCst);
    }

    #[test]
    fn ffi_log_message_and_get_recent_logs_roundtrip() {
        unsafe {
            let msg = CString::new("fase_c_ffi_log_probe").unwrap();
            assert_eq!(emu_log_message(1, msg.as_ptr()), 0);

            let mut buf = vec![0u8; 65536];
            let written = emu_get_recent_logs(buf.as_mut_ptr(), buf.len());
            assert!(written > 0);
            let text = std::str::from_utf8(&buf[..written as usize]).unwrap();
            assert!(text.contains("fase_c_ffi_log_probe"));
        }
    }

    #[test]
    fn ffi_send_analog_clamping_and_port_validation() {
        assert_eq!(clamp_analog_axis(0.0), 0);
        assert_eq!(clamp_analog_axis(1.0), 32767);
        assert_eq!(clamp_analog_axis(-1.0), -32767);
        assert_eq!(clamp_analog_axis(2.5), 32767);
        assert_eq!(clamp_analog_axis(-99.0), -32767);
        assert_eq!(clamp_analog_axis(f32::INFINITY), 32767);
        assert_eq!(clamp_analog_axis(f32::NEG_INFINITY), -32767);
        assert_eq!(clamp_analog_axis(f32::NAN), 0);
        assert_eq!(clamp_analog_axis(0.5), 16384);
        assert_eq!(clamp_analog_axis(-0.5), -16384);

        assert_eq!(emu_send_analog(0, 1.5, -1.5, 0.25, -0.25), 0);
        assert_eq!(emu_send_analog(3, 0.0, 0.0, 0.0, 0.0), 0);
        assert_eq!(emu_send_analog(4, 0.0, 0.0, 0.0, 0.0), -1);
    }

    #[test]
    fn ffi_poll_rumble_reads_and_clears_port_state() {
        libretro_host::callbacks::clear_all_rumble();
        unsafe {
            assert!(libretro_host::callbacks::rumble_set_state(
                1,
                libretro_host::ffi_types::RETRO_RUMBLE_STRONG,
                50000,
            ));
            assert!(libretro_host::callbacks::rumble_set_state(
                1,
                libretro_host::ffi_types::RETRO_RUMBLE_WEAK,
                25000,
            ));
            let mut strong = 0u16;
            let mut weak = 0u16;
            assert_eq!(emu_poll_rumble(1, &mut strong, &mut weak), 0);
            assert_eq!(strong, 50000);
            assert_eq!(weak, 25000);

            libretro_host::callbacks::clear_all_rumble();
            assert_eq!(emu_poll_rumble(1, &mut strong, &mut weak), 0);
            assert_eq!(strong, 0);
            assert_eq!(weak, 0);
        }
    }

    #[test]
    fn copy_frame_pixels_upright_handles_top_left_and_bottom_left_single_pass() {
        // 2x3 image:
        // row 0: [1,1,1,255, 2,2,2,255]
        // row 1: [3,3,3,255, 4,4,4,255]
        // row 2: [5,5,5,255, 6,6,6,255]
        let src: Vec<u8> = vec![
            1, 1, 1, 255, 2, 2, 2, 255, // row 0
            3, 3, 3, 255, 4, 4, 4, 255, // row 1
            5, 5, 5, 255, 6, 6, 6, 255, // row 2
        ];
        let mut dst_top_left = vec![0u8; src.len()];
        copy_frame_pixels_upright(&src, 2, 3, false, &mut dst_top_left);
        assert_eq!(dst_top_left, src);

        let mut dst_bottom_left = vec![0u8; src.len()];
        copy_frame_pixels_upright(&src, 2, 3, true, &mut dst_bottom_left);
        let expected_flipped: Vec<u8> = vec![
            5, 5, 5, 255, 6, 6, 6, 255, // row 2 -> dst row 0
            3, 3, 3, 255, 4, 4, 4, 255, // row 1 -> dst row 1
            1, 1, 1, 255, 2, 2, 2, 255, // row 0 -> dst row 2
        ];
        assert_eq!(dst_bottom_left, expected_flipped);
    }

    #[cfg(target_os = "windows")]
    #[test]
    fn ffi_protect_and_unprotect_secret_roundtrip() {
        unsafe {
            let secret = CString::new("ra_secret_token_ffi_test").unwrap();
            let mut cipher_buf = [0u8; 4096];
            let cipher_len =
                emu_protect_secret(secret.as_ptr(), cipher_buf.as_mut_ptr(), cipher_buf.len());
            assert!(cipher_len > 0);

            let cipher_str = std::str::from_utf8(&cipher_buf[..cipher_len as usize]).unwrap();
            let cipher_cstr = CString::new(cipher_str).unwrap();
            let mut plain_buf = [0u8; 4096];
            let plain_len =
                emu_unprotect_secret(cipher_cstr.as_ptr(), plain_buf.as_mut_ptr(), plain_buf.len());
            assert_eq!(plain_len as usize, "ra_secret_token_ffi_test".len());
            assert_eq!(
                std::str::from_utf8(&plain_buf[..plain_len as usize]).unwrap(),
                "ra_secret_token_ffi_test"
            );

            // Buffer too small returns -10
            let mut tiny = [0u8; 4];
            assert_eq!(
                emu_protect_secret(secret.as_ptr(), tiny.as_mut_ptr(), tiny.len()),
                -10
            );
        }
    }
}
