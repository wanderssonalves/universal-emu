//! Callback de ambiente libretro (`RETRO_ENVIRONMENT_*`).

use std::ffi::{c_char, c_uint, c_void, CStr, CString};
use std::sync::atomic::Ordering;

use crate::ffi_types::*;
use crate::hw_render::{get_proc_address, GlOffscreen};
use crate::video::PixelFormat;

use super::core_defaults::lookup_hardcoded_core_var;
use super::core_options::{
    lookup_core_option_entry_value, lookup_core_option_override, parse_core_options_v0,
    parse_core_options_v1, parse_core_options_v2, register_core_options,
};
use super::input_cb::{
    rumble_set_state, sensor_get_input, sensor_set_state, RetroSensorInterface,
};
use super::{hw_get_current_framebuffer, log_callback, ACTIVE_CTX, PROBE_RATE, VARS_DIRTY_GLOBAL};

pub(super) const RETRO_HW_CONTEXT_OPENGLES_VERSION: c_uint = 5;

const fn preferred_hw_render_context() -> c_uint {
    #[cfg(target_os = "android")]
    {
        RETRO_HW_CONTEXT_OPENGLES3
    }
    #[cfg(target_os = "windows")]
    {
        RETRO_HW_CONTEXT_OPENGL_CORE
    }
    #[cfg(not(any(target_os = "android", target_os = "windows")))]
    {
        RETRO_HW_CONTEXT_OPENGL
    }
}

/// Valida o tipo/versão do contexto HW Render solicitado pelo core e retorna o perfil
/// `(major, minor)` a repassar para `GlOffscreen::new` (ou `None` se o pedido for inválido).
pub(super) fn resolve_hw_render_profile(hw: &retro_hw_render_callback) -> Option<Option<(u32, u32)>> {
    match hw.context_type {
        RETRO_HW_CONTEXT_OPENGL => {
            #[cfg(target_os = "android")]
            {
                None
            }
            #[cfg(not(target_os = "android"))]
            {
                Some(None)
            }
        }
        RETRO_HW_CONTEXT_OPENGL_CORE => {
            #[cfg(target_os = "android")]
            {
                None
            }
            #[cfg(not(target_os = "android"))]
            {
                Some((hw.version_major > 0).then_some((hw.version_major, hw.version_minor)))
            }
        }
        RETRO_HW_CONTEXT_OPENGLES2 => {
            #[cfg(target_os = "android")]
            {
                Some(Some((2, 0)))
            }
            #[cfg(not(target_os = "android"))]
            {
                Some(None)
            }
        }
        RETRO_HW_CONTEXT_OPENGLES3 => {
            #[cfg(target_os = "android")]
            {
                Some(Some((3, 0)))
            }
            #[cfg(not(target_os = "android"))]
            {
                Some(None)
            }
        }
        RETRO_HW_CONTEXT_OPENGLES_VERSION => {
            let valid = (hw.version_major == 2 && hw.version_minor == 0)
                || (hw.version_major == 3 && hw.version_minor <= 2);
            if !valid {
                return None;
            }
            #[cfg(target_os = "android")]
            {
                Some(Some((hw.version_major, hw.version_minor)))
            }
            #[cfg(not(target_os = "android"))]
            {
                Some(None)
            }
        }
        _ => None,
    }
}

/// Callback de ambiente libretro (`RETRO_ENVIRONMENT_*`).
///
/// # Safety
/// `data` deve obedecer ao contrato de ponteiro/tipo definido pela especificação libretro para `cmd`.
pub unsafe extern "C" fn environment_callback(cmd: c_uint, data: *mut c_void) -> bool {
    ACTIVE_CTX.with(|cell| {
        let mut borrow = cell.borrow_mut();
        let Some(ctx) = borrow.as_mut() else {
            return false;
        };

        match cmd {
            RETRO_ENVIRONMENT_GET_CAN_DUPE => {
                if data.is_null() {
                    return false;
                }
                *(data as *mut bool) = true;
                true
            }
            RETRO_ENVIRONMENT_SET_PIXEL_FORMAT => {
                if data.is_null() {
                    return false;
                }
                let fmt = *(data as *const c_uint);
                if let Some(pf) = PixelFormat::from_retro(fmt) {
                    ctx.pixel_format = pf;
                    true
                } else {
                    false
                }
            }
            RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY => {
                if data.is_null() {
                    return false;
                }
                *(data as *mut *const c_char) = ctx.system_dir.as_ptr();
                true
            }
            RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY => {
                if data.is_null() {
                    return false;
                }
                *(data as *mut *const c_char) = ctx.save_dir.as_ptr();
                true
            }
            RETRO_ENVIRONMENT_GET_LOG_INTERFACE => {
                if data.is_null() {
                    return false;
                }
                (*(data as *mut retro_log_callback)).log = log_callback;
                true
            }
            RETRO_ENVIRONMENT_SET_INPUT_DESCRIPTORS
            | RETRO_ENVIRONMENT_SET_CONTROLLER_INFO
            | RETRO_ENVIRONMENT_SET_ROTATION
            | RETRO_ENVIRONMENT_SET_PERFORMANCE_LEVEL
            | RETRO_ENVIRONMENT_SET_SUPPORT_NO_GAME
            | RETRO_ENVIRONMENT_SET_SERIALIZATION_QUIRKS
            | 65587 /* RETRO_ENVIRONMENT_GET_INPUT_BITMASKS */ => true,
            RETRO_ENVIRONMENT_SET_VARIABLES => {
                if data.is_null() {
                    register_core_options(Vec::new());
                    return true;
                }
                let entries = parse_core_options_v0(data);
                register_core_options(entries);
                true
            }
            RETRO_ENVIRONMENT_SET_CORE_OPTIONS => {
                if data.is_null() {
                    return false;
                }
                let entries = parse_core_options_v1(data);
                register_core_options(entries);
                true
            }
            RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2 => {
                if data.is_null() {
                    return false;
                }
                let entries = parse_core_options_v2(data);
                register_core_options(entries);
                true
            }
            RETRO_ENVIRONMENT_SET_MEMORY_MAPS => {
                if !data.is_null() {
                    let mmap = &*(data as *const retro_memory_map);
                    if !mmap.descriptors.is_null() && mmap.num_descriptors > 0 {
                        let slice = std::slice::from_raw_parts(
                            mmap.descriptors,
                            mmap.num_descriptors as usize,
                        );
                        ctx.memory_map = slice.to_vec();
                    }
                }
                true
            }
            RETRO_ENVIRONMENT_GET_VARIABLE => {
                let Some(var) = (data as *mut retro_variable).as_mut() else {
                    return true;
                };
                var.value = if var.key.is_null() {
                    std::ptr::null()
                } else {
                    let key_cstr = CStr::from_ptr(var.key);
                    let key_str = key_cstr.to_str().ok();

                    // 1. Override dinâmico definido pelo usuário / persistido em disco tem prioridade máxima.
                    if let Some(overridden) = key_str.and_then(lookup_core_option_override) {
                        if let Ok(cval) = CString::new(overridden) {
                            let k = key_str.unwrap_or_default().to_string();
                            let needs_update = ctx
                                .var_value_cache
                                .get(&k)
                                .map(|existing| existing.as_bytes() != cval.as_bytes())
                                .unwrap_or(true);
                            if needs_update {
                                ctx.var_value_cache.insert(k.clone(), cval);
                            }
                            ctx.var_value_cache
                                .get(&k)
                                .map_or(std::ptr::null(), |c| c.as_ptr())
                        } else {
                            std::ptr::null()
                        }
                    } else {
                        let hardcoded = lookup_hardcoded_core_var(ctx, key_cstr.to_bytes());
                        if !hardcoded.is_null() {
                            hardcoded
                        } else if let Some(val) = key_str.and_then(lookup_core_option_entry_value) {
                            if let Ok(cval) = CString::new(val) {
                                let k = key_str.unwrap_or_default().to_string();
                                let needs_update = ctx
                                    .var_value_cache
                                    .get(&k)
                                    .map(|existing| existing.as_bytes() != cval.as_bytes())
                                    .unwrap_or(true);
                                if needs_update {
                                    ctx.var_value_cache.insert(k.clone(), cval);
                                }
                                ctx.var_value_cache
                                    .get(&k)
                                    .map_or(std::ptr::null(), |c| c.as_ptr())
                            } else {
                                std::ptr::null()
                            }
                        } else {
                            std::ptr::null()
                        }
                    }
                };
                !var.value.is_null()
            }
            RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE => {
                if !data.is_null() {
                    let global_dirty = VARS_DIRTY_GLOBAL.swap(false, Ordering::SeqCst);
                    *(data as *mut bool) = ctx.vars_dirty || global_dirty;
                    ctx.vars_dirty = false;
                }
                true
            }
            RETRO_ENVIRONMENT_GET_RUMBLE_INTERFACE => {
                if data.is_null() {
                    return false;
                }
                (*(data as *mut retro_rumble_interface)).set_rumble_state = Some(rumble_set_state);
                true
            }
            RETRO_ENVIRONMENT_GET_SENSOR_INTERFACE | 25 => {
                if data.is_null() {
                    return false;
                }
                let iface = &mut *(data as *mut RetroSensorInterface);
                iface.set_sensor_state = sensor_set_state;
                iface.get_sensor_input = sensor_get_input;
                true
            }
            RETRO_ENVIRONMENT_GET_CORE_ASSETS_DIRECTORY | RETRO_ENVIRONMENT_GET_LIBRETRO_PATH => {
                if data.is_null() {
                    return false;
                }
                *(data as *mut *const c_char) = ctx.system_dir.as_ptr();
                true
            }
            RETRO_ENVIRONMENT_GET_LANGUAGE => {
                if !data.is_null() {
                    *(data as *mut c_uint) = 0; // English default
                }
                true
            }
            RETRO_ENVIRONMENT_GET_AUDIO_VIDEO_ENABLE | 47 => {
                if !data.is_null() {
                    *(data as *mut c_uint) = 3; // Video + Audio enabled
                }
                true
            }
            RETRO_ENVIRONMENT_GET_CORE_OPTIONS_VERSION => {
                if !data.is_null() {
                    *(data as *mut c_uint) = 2;
                }
                true
            }
            RETRO_ENVIRONMENT_GET_PREFERRED_HW_RENDER => {
                if data.is_null() {
                    return false;
                }
                *(data as *mut c_uint) = preferred_hw_render_context();
                true
            }
            RETRO_ENVIRONMENT_SET_HW_RENDER => {
                if data.is_null() {
                    return false;
                }
                let cb = &mut *(data as *mut retro_hw_render_callback);
                let Some(requested) = resolve_hw_render_profile(cb) else {
                    return false;
                };
                if ctx
                    .hw_render
                    .as_ref()
                    .is_some_and(|old| resolve_hw_render_profile(old) != Some(requested))
                {
                    return false;
                }
                if ctx.gl_ctx.is_none() {
                    let Some(gl) = GlOffscreen::new(640, 480, requested) else {
                        return false;
                    };
                    ctx.gl_ctx = Some(gl);
                }
                cb.get_current_framebuffer = Some(hw_get_current_framebuffer);
                cb.get_proc_address = Some(get_proc_address);
                ctx.hw_render = Some(*cb);
                true
            }
            RETRO_ENVIRONMENT_SET_DISK_CONTROL_INTERFACE => {
                if data.is_null() {
                    return false;
                }
                ctx.disk_control = Some(*(data as *const retro_disk_control_interface));
                true
            }
            RETRO_ENVIRONMENT_SET_GEOMETRY => {
                if data.is_null() {
                    return false;
                }
                let g = *(data as *const retro_game_geometry);
                if let Some(gl) = ctx.gl_ctx.as_mut() {
                    if !gl.ensure_size(g.base_width, g.base_height) {
                        return false;
                    }
                }
                ctx.av_info.geometry = g;
                true
            }
            RETRO_ENVIRONMENT_SET_SYSTEM_AV_INFO => {
                if data.is_null() {
                    return false;
                }
                let av = *(data as *const retro_system_av_info);
                if let Some(gl) = ctx.gl_ctx.as_mut() {
                    let g = av.geometry;
                    if !gl.ensure_size(
                        g.max_width.max(g.base_width),
                        g.max_height.max(g.base_height),
                    ) {
                        return false;
                    }
                }
                ctx.av_info = av;
                if crate::PROBE.get().is_some() {
                    PROBE_RATE.store(av.timing.sample_rate.to_bits(), Ordering::Relaxed);
                }
                ctx.audio.set_input_sample_rate(av.timing.sample_rate);
                true
            }
            _ => false,
        }
    })
}
