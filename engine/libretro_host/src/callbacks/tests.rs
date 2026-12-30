use std::collections::HashMap;
use std::ffi::{c_uint, c_void, CStr, CString};
use std::path::Path;
use std::sync::atomic::Ordering;
use std::sync::{Arc, RwLock};

use crate::audio::AudioRing;
use crate::ffi_types::*;
use crate::video::{FrameBuffer, PixelFormat};

use super::core_defaults::lookup_hardcoded_core_var_for_platform;
use super::env_cb::{resolve_hw_render_profile, RETRO_HW_CONTEXT_OPENGLES_VERSION};
use super::input_cb::{RetroSensorInterface, POINTER_PRESSED};
use super::*;

static CALLBACK_TEST_LOCK: std::sync::Mutex<()> = std::sync::Mutex::new(());

fn lock_callback_tests() -> std::sync::MutexGuard<'static, ()> {
    CALLBACK_TEST_LOCK
        .lock()
        .unwrap_or_else(|e| e.into_inner())
}

fn install_test_context(ps2_bios: Option<CString>) {
    install_context(CallbackContext {
        pixel_format: PixelFormat::ZeroRgb1555,
        system_dir: CString::new(".").unwrap(),
        ps2_bios,
        save_dir: CString::new(".").unwrap(),
        framebuffer: Arc::new(RwLock::new(FrameBuffer::default())),
        audio: AudioRing::new_silent(48_000.0),
        av_info: retro_system_av_info::default(),
        input_bitmasks: [0; 4],
        analog_axes: [[0; 4]; 4],
        disk_control: None,
        hw_render: None,
        gl_ctx: None,
        memory_map: Vec::new(),
        switch_docked: false,
        switch_controller_profile: 0,
        vars_dirty: false,
        shake_frames_remaining: 0,
        touch_frames_remaining: 0,
        touch_x: 0,
        touch_y: 0,
        core_id: String::new(),
        var_value_cache: HashMap::new(),
    });
}

#[test]
fn lrps2_receives_selected_bios_for_current_session_only() {
    let _guard = lock_callback_tests();
    let mut option = retro_variable {
        key: c"pcsx2_bios".as_ptr(),
        value: std::ptr::null(),
    };
    for name in [Some(c"console.bin"), None] {
        install_test_context(name.map(CStr::to_owned));
        unsafe {
            assert_eq!(
                environment_callback(
                    RETRO_ENVIRONMENT_GET_VARIABLE,
                    (&mut option as *mut retro_variable).cast(),
                ),
                name.is_some()
            );
            if let Some(expected) = name {
                assert!(!option.value.is_null());
                assert_eq!(CStr::from_ptr(option.value), expected);
            } else {
                assert!(option.value.is_null());
            }
        }
        clear_context();
    }
}

#[test]
fn experimental_sensor_command_exposes_simulated_motion() {
    let _guard = lock_callback_tests();
    unsafe extern "C" fn set_sensor_stub(_: c_uint, _: c_uint, _: c_uint) -> bool {
        false
    }
    unsafe extern "C" fn get_sensor_stub(_: c_uint, _: c_uint) -> f32 {
        0.0
    }
    install_test_context(None);
    let mut sensors = RetroSensorInterface {
        set_sensor_state: set_sensor_stub,
        get_sensor_input: get_sensor_stub,
    };
    unsafe {
        assert!(environment_callback(
            RETRO_ENVIRONMENT_GET_SENSOR_INTERFACE,
            (&mut sensors as *mut RetroSensorInterface).cast(),
        ));
        assert!((sensors.set_sensor_state)(0, 0, 60));
        assert_eq!((sensors.get_sensor_input)(0, 1), -1.0);
        trigger_shake_or_touch(true, false);
        assert_ne!((sensors.get_sensor_input)(0, 0), 0.0);
    }
    clear_context();
}

#[test]
fn preferred_hw_render_matches_target_platform() {
    let _guard = lock_callback_tests();
    install_test_context(None);
    let mut preferred: c_uint = 0;
    unsafe {
        assert!(!environment_callback(
            RETRO_ENVIRONMENT_GET_PREFERRED_HW_RENDER,
            std::ptr::null_mut(),
        ));
        assert!(environment_callback(
            RETRO_ENVIRONMENT_GET_PREFERRED_HW_RENDER,
            (&mut preferred as *mut c_uint).cast(),
        ));
    }
    #[cfg(target_os = "android")]
    assert_eq!(preferred, RETRO_HW_CONTEXT_OPENGLES3);
    #[cfg(target_os = "windows")]
    assert_eq!(preferred, RETRO_HW_CONTEXT_OPENGL_CORE);
    clear_context();
}

#[test]
fn hw_render_profile_validates_gles_versions() {
    let mk = |context_type: c_uint, major: c_uint, minor: c_uint| retro_hw_render_callback {
        context_type,
        version_major: major,
        version_minor: minor,
        ..Default::default()
    };

    assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES2, 0, 0)).is_some());
    assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES3, 0, 0)).is_some());
    assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 2, 0)).is_some());
    assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 3, 0)).is_some());
    assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 3, 1)).is_some());
    assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 3, 2)).is_some());

    // Versões inválidas devem ser rejeitadas
    assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 0, 0)).is_none());
    assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 1, 1)).is_none());
    assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 2, 1)).is_none());
    assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 3, 3)).is_none());
    assert!(resolve_hw_render_profile(&mk(RETRO_HW_CONTEXT_OPENGLES_VERSION, 4, 0)).is_none());
    assert!(resolve_hw_render_profile(&mk(99, 0, 0)).is_none());
}

#[test]
fn rumble_interface_updates_and_clears_lock_free_atomics() {
    let _guard = lock_callback_tests();
    clear_all_rumble();
    install_test_context(None);
    let mut iface = retro_rumble_interface::default();

    unsafe {
        assert!(!environment_callback(
            RETRO_ENVIRONMENT_GET_RUMBLE_INTERFACE,
            std::ptr::null_mut(),
        ));
        assert!(environment_callback(
            RETRO_ENVIRONMENT_GET_RUMBLE_INTERFACE,
            (&mut iface as *mut retro_rumble_interface).cast(),
        ));
        let set_state = iface.set_rumble_state.expect("rumble callback registered");

        assert!(set_state(0, RETRO_RUMBLE_STRONG, 42000));
        assert!(set_state(0, RETRO_RUMBLE_WEAK, 15000));
        assert!(set_state(3, RETRO_RUMBLE_STRONG, u16::MAX));
        assert!(!set_state(4, RETRO_RUMBLE_STRONG, 1000));
        assert!(!set_state(0, 99, 1000));
    }

    assert_eq!(poll_rumble(0), (42000, 15000));
    assert_eq!(poll_rumble(3), (u16::MAX, 0));
    assert_eq!(poll_rumble(4), (0, 0));

    clear_all_rumble();
    assert_eq!(poll_rumble(0), (0, 0));
    assert_eq!(poll_rumble(3), (0, 0));
    clear_context();
}

fn install_test_context_with_core(core_id: &str, system_dir: &Path) {
    install_context(CallbackContext {
        pixel_format: PixelFormat::ZeroRgb1555,
        system_dir: CString::new(system_dir.to_string_lossy().as_ref()).unwrap(),
        ps2_bios: None,
        save_dir: CString::new(system_dir.to_string_lossy().as_ref()).unwrap(),
        framebuffer: Arc::new(RwLock::new(FrameBuffer::default())),
        audio: AudioRing::new_silent(48_000.0),
        av_info: retro_system_av_info::default(),
        input_bitmasks: [0; 4],
        analog_axes: [[0; 4]; 4],
        disk_control: None,
        hw_render: None,
        gl_ctx: None,
        memory_map: Vec::new(),
        switch_docked: false,
        switch_controller_profile: 0,
        vars_dirty: false,
        shake_frames_remaining: 0,
        touch_frames_remaining: 0,
        touch_x: 0,
        touch_y: 0,
        core_id: core_id.to_string(),
        var_value_cache: HashMap::new(),
    });
}

#[test]
fn core_options_v0_v1_v2_parsing_and_dirty_flag_persistence() {
    let _guard = lock_callback_tests();
    let nanos = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap()
        .as_nanos();
    let root = std::env::temp_dir().join(format!("ue_core_opts_{nanos}"));
    let sys_dir = root.join("system");
    std::fs::create_dir_all(&sys_dir).unwrap();

    install_test_context_with_core("snes9x_libretro", &sys_dir);

    // Verifica versão reportada = 2
    let mut opts_ver: c_uint = 0;
    unsafe {
        assert!(environment_callback(
            RETRO_ENVIRONMENT_GET_CORE_OPTIONS_VERSION,
            (&mut opts_ver as *mut c_uint).cast(),
        ));
    }
    assert_eq!(opts_ver, 2);

    // --- v0: RETRO_ENVIRONMENT_SET_VARIABLES ---
    let v0_vars = [
        retro_variable {
            key: c"snes9x_aspect".as_ptr(),
            value: c"Preferred aspect ratio; 4:3|8:7|uncorrected".as_ptr(),
        },
        retro_variable {
            key: std::ptr::null(),
            value: std::ptr::null(),
        },
    ];
    unsafe {
        assert!(environment_callback(
            RETRO_ENVIRONMENT_SET_VARIABLES,
            v0_vars.as_ptr() as *mut c_void,
        ));
    }
    let entries_v0 = get_core_options();
    assert_eq!(entries_v0.len(), 1);
    assert_eq!(entries_v0[0].key, "snes9x_aspect");
    assert_eq!(entries_v0[0].desc, "Preferred aspect ratio");
    assert_eq!(entries_v0[0].values, vec!["4:3", "8:7", "uncorrected"]);
    assert_eq!(entries_v0[0].default_value, "4:3");
    assert_eq!(entries_v0[0].current_value, "4:3");

    // --- v1: RETRO_ENVIRONMENT_SET_CORE_OPTIONS ---
    let mut v1_def = retro_core_option_definition {
        key: c"snes9x_overclock".as_ptr(),
        desc: c"Reduce Slowdown".as_ptr(),
        info: c"Overclock SuperFX".as_ptr(),
        default_value: c"compatible".as_ptr(),
        ..Default::default()
    };
    v1_def.values[0] = retro_core_option_value {
        value: c"disabled".as_ptr(),
        label: c"Disabled".as_ptr(),
    };
    v1_def.values[1] = retro_core_option_value {
        value: c"compatible".as_ptr(),
        label: c"Compatible".as_ptr(),
    };
    let v1_defs = [v1_def, retro_core_option_definition::default()];
    unsafe {
        assert!(environment_callback(
            RETRO_ENVIRONMENT_SET_CORE_OPTIONS,
            v1_defs.as_ptr() as *mut c_void,
        ));
    }
    let entries_v1 = get_core_options();
    assert_eq!(entries_v1.len(), 1);
    assert_eq!(entries_v1[0].key, "snes9x_overclock");
    assert_eq!(entries_v1[0].desc, "Reduce Slowdown");
    assert_eq!(entries_v1[0].info, "Overclock SuperFX");
    assert_eq!(entries_v1[0].values, vec!["disabled", "compatible"]);
    assert_eq!(entries_v1[0].default_value, "compatible");
    assert_eq!(entries_v1[0].current_value, "compatible");

    // --- v2: RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2 ---
    let v2_cats = [
        retro_core_option_v2_category {
            key: c"video".as_ptr(),
            desc: c"Video Settings".as_ptr(),
            info: c"Display options".as_ptr(),
        },
        retro_core_option_v2_category::default(),
    ];
    let mut v2_def = retro_core_option_v2_definition {
        key: c"snes9x_blargg".as_ptr(),
        desc: c"Blargg NTSC Filter".as_ptr(),
        desc_categorized: c"NTSC Filter".as_ptr(),
        info: c"Legacy info".as_ptr(),
        info_categorized: c"Applies NTSC video filter".as_ptr(),
        category_key: c"video".as_ptr(),
        default_value: c"disabled".as_ptr(),
        ..Default::default()
    };
    v2_def.values[0] = retro_core_option_value {
        value: c"disabled".as_ptr(),
        label: c"Disabled".as_ptr(),
    };
    v2_def.values[1] = retro_core_option_value {
        value: c"rgb".as_ptr(),
        label: c"RGB".as_ptr(),
    };
    let v2_defs = [v2_def, retro_core_option_v2_definition::default()];
    let v2_bundle = retro_core_options_v2 {
        categories: v2_cats.as_ptr(),
        definitions: v2_defs.as_ptr(),
    };
    unsafe {
        assert!(environment_callback(
            RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2,
            (&v2_bundle as *const retro_core_options_v2) as *mut c_void,
        ));
    }
    let entries_v2 = get_core_options();
    assert_eq!(entries_v2.len(), 1);
    assert_eq!(entries_v2[0].key, "snes9x_blargg");
    assert_eq!(entries_v2[0].desc, "NTSC Filter");
    assert_eq!(entries_v2[0].info, "Applies NTSC video filter");
    assert_eq!(entries_v2[0].category, "Video Settings");
    assert_eq!(entries_v2[0].values, vec!["disabled", "rgb"]);
    assert_eq!(entries_v2[0].current_value, "disabled");

    // --- set_core_option marca VARS_DIRTY_GLOBAL e atualiza GET_VARIABLE ---
    let mut updated = false;
    unsafe {
        // Limpa qualquer estado anterior
        let _ = environment_callback(
            RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE,
            (&mut updated as *mut bool).cast(),
        );
    }
    assert!(set_core_option("snes9x_blargg", "rgb"));
    unsafe {
        assert!(environment_callback(
            RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE,
            (&mut updated as *mut bool).cast(),
        ));
        assert!(
            updated,
            "GET_VARIABLE_UPDATE deve retornar true após set_core_option"
        );

        let mut var = retro_variable {
            key: c"snes9x_blargg".as_ptr(),
            value: std::ptr::null(),
        };
        assert!(environment_callback(
            RETRO_ENVIRONMENT_GET_VARIABLE,
            (&mut var as *mut retro_variable).cast(),
        ));
        assert!(!var.value.is_null());
        assert_eq!(CStr::from_ptr(var.value).to_str().unwrap(), "rgb");
    }

    // Verifica persistência em <system_dir>/../core_options/<core_id>.json
    let persisted = root.join("core_options").join("snes9x.json");
    assert!(persisted.is_file());

    // Nova sessão deve recarregar o override persistido automaticamente
    clear_context();
    install_test_context_with_core("snes9x_libretro", &sys_dir);
    unsafe {
        assert!(environment_callback(
            RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2,
            (&v2_bundle as *const retro_core_options_v2) as *mut c_void,
        ));
    }
    let reloaded = get_core_options();
    assert_eq!(reloaded[0].current_value, "rgb");

    clear_context();
    let _ = std::fs::remove_dir_all(&root);
}

#[test]
fn continuous_pointer_updates_lock_free_and_resets_on_clear() {
    let _guard = lock_callback_tests();
    install_test_context(None);
    unsafe {
        assert_eq!(input_state_callback(0, 6, 0, 2), 0);
        set_pointer(true, 12345, -24576);
        assert_eq!(input_state_callback(0, 6, 0, 0), 12345);
        assert_eq!(input_state_callback(0, 6, 0, 1), -24576);
        assert_eq!(input_state_callback(0, 6, 0, 2), 1);
        assert_eq!(input_state_callback(0, 6, 0, 3), 1);

        set_pointer(false, 12345, -24576);
        assert_eq!(input_state_callback(0, 6, 0, 2), 0);
        assert_eq!(input_state_callback(0, 6, 0, 3), 0);

        // Pulse touch fallback continua funcionando.
        trigger_shake_or_touch(false, true);
        assert_eq!(input_state_callback(0, 6, 0, 2), 1);
        assert_eq!(input_state_callback(0, 6, 0, 0), 0);
        assert_eq!(input_state_callback(0, 6, 0, 1), 0);
    }
    clear_context();
    assert!(!POINTER_PRESSED.load(Ordering::Acquire));
}

#[test]
fn dual_screen_cores_expose_deterministic_top_bottom_defaults() {
    let _guard = lock_callback_tests();
    install_test_context(None);
    let expected = [
        (c"melonds_screen_layout", "Top/Bottom"),
        (c"melonds_screen_gap", "0"),
        (c"melonds_touch_mode", "Touch"),
        (c"melonds_mic_input", "Blow Noise"),
        (c"citra_layout_option", "Default Top-Bottom Screen"),
        (c"citra_swap_screen", "Top"),
    ];
    unsafe {
        for (key, want) in expected {
            let mut var = retro_variable {
                key: key.as_ptr(),
                value: std::ptr::null(),
            };
            assert!(environment_callback(
                RETRO_ENVIRONMENT_GET_VARIABLE,
                (&mut var as *mut retro_variable).cast(),
            ));
            assert!(!var.value.is_null());
            assert_eq!(CStr::from_ptr(var.value).to_str().unwrap(), want);
        }
    }
    clear_context();
}

#[test]
fn hw_accel_n64_psp_starts_enabled_and_supports_explicit_toggle() {
    let _guard = lock_callback_tests();
    assert!(hw_accel_n64_psp(), "HW_ACCEL_N64_PSP must default to true");
    install_test_context(None);

    let query_var = |key: &CStr| -> String {
        let mut var = retro_variable {
            key: key.as_ptr(),
            value: std::ptr::null(),
        };
        unsafe {
            assert!(environment_callback(
                RETRO_ENVIRONMENT_GET_VARIABLE,
                (&mut var as *mut retro_variable).cast(),
            ));
            assert!(!var.value.is_null());
            CStr::from_ptr(var.value).to_str().unwrap().to_string()
        }
    };

    assert_eq!(query_var(c"mupen64plus-rdp-plugin"), "gliden64");
    assert_eq!(query_var(c"mupen64plus-rsp-plugin"), "hle");
    assert_eq!(query_var(c"mupen64plus-ThreadedRenderer"), "True");
    assert_eq!(query_var(c"mupen64plus-EnableShadersStorage"), "True");
    assert_eq!(query_var(c"mupen64plus-EnableCopyColorToRDRAM"), "Async");
    assert_eq!(query_var(c"mupen64plus-CountPerOp"), "0");

    assert_eq!(query_var(c"ppsspp_software_rendering"), "disabled");
    assert_eq!(query_var(c"ppsspp_backend"), "opengl");
    assert_eq!(query_var(c"ppsspp_gpu_hardware_transform"), "enabled");
    assert_eq!(query_var(c"ppsspp_vertex_cache"), "enabled");
    assert_eq!(query_var(c"ppsspp_lazy_texture_caching"), "enabled");
    assert_eq!(query_var(c"ppsspp_fast_memory"), "enabled");
    assert_eq!(query_var(c"ppsspp_auto_frameskip"), "disabled");

    // Explicit toggle remains functional
    set_hw_accel_n64_psp(false);
    assert!(!hw_accel_n64_psp());
    assert_eq!(query_var(c"mupen64plus-rdp-plugin"), "angrylion");
    assert_eq!(query_var(c"ppsspp_software_rendering"), "enabled");

    set_hw_accel_n64_psp(true);
    assert!(hw_accel_n64_psp());
    assert_eq!(query_var(c"mupen64plus-rdp-plugin"), "gliden64");
    assert_eq!(query_var(c"ppsspp_software_rendering"), "disabled");

    clear_context();
}

#[test]
fn default_3d_resolution_scale_is_platform_smart() {
    assert_eq!(default_3d_resolution_scale(true), 1);
    assert!(default_3d_resolution_scale(false) >= 2);
}

#[test]
fn mobile_and_3d_core_performance_defaults_respect_user_overrides() {
    let _guard = lock_callback_tests();
    install_test_context(None);

    let expected = [
        (c"melonds_threaded_renderer", "enabled"),
        (c"melonds_jit_enable", "enabled"),
        (c"citra_use_cpu_jit", "enabled"),
        (c"citra_use_hw_renderer", "enabled"),
        (c"citra_use_hw_shader", "enabled"),
        (c"citra_use_shader_jit", "enabled"),
        (c"citra_shaders_accurate_mul", "enabled"),
        (c"citra_use_acc_geo_shaders", "disabled"),
        (c"citra_use_vsync_new", "disabled"),
        (c"citra_audio_stretching", "enabled"),
        (c"pcsx_rearmed_drc", "enabled"),
        (c"pcsx_rearmed_neon_interlace_enable", "enabled"),
        (c"pcsx_rearmed_neon_enhancement_enable", "disabled"),
        (c"reicast_threaded_rendering", "enabled"),
        (c"flycast_threaded_rendering", "enabled"),
        (c"reicast_alpha_sorting", "per-triangle (normal)"),
        (c"flycast_alpha_sorting", "per-triangle (normal)"),
        (c"dolphin_wait_for_shaders", "disabled"),
        (c"dolphin_efb_to_texture", "enabled"),
        (c"dolphin_CPUThread", "enabled"),
    ];

    unsafe {
        for (key, want) in expected {
            let mut var = retro_variable {
                key: key.as_ptr(),
                value: std::ptr::null(),
            };
            assert!(environment_callback(
                RETRO_ENVIRONMENT_GET_VARIABLE,
                (&mut var as *mut retro_variable).cast(),
            ));
            assert!(!var.value.is_null(), "missing value for {:?}", key);
            assert_eq!(CStr::from_ptr(var.value).to_str().unwrap(), want);
        }

        // User override via Core Options sheet must always take precedence over defaults.
        assert!(set_core_option("citra_shaders_accurate_mul", "disabled"));
        assert!(set_core_option("pcsx_rearmed_neon_enhancement_enable", "enabled"));

        let mut citra_mul = retro_variable {
            key: c"citra_shaders_accurate_mul".as_ptr(),
            value: std::ptr::null(),
        };
        assert!(environment_callback(
            RETRO_ENVIRONMENT_GET_VARIABLE,
            (&mut citra_mul as *mut retro_variable).cast(),
        ));
        assert_eq!(CStr::from_ptr(citra_mul.value).to_str().unwrap(), "disabled");

        let mut pcsx_enh = retro_variable {
            key: c"pcsx_rearmed_neon_enhancement_enable".as_ptr(),
            value: std::ptr::null(),
        };
        assert!(environment_callback(
            RETRO_ENVIRONMENT_GET_VARIABLE,
            (&mut pcsx_enh as *mut retro_variable).cast(),
        ));
        assert_eq!(CStr::from_ptr(pcsx_enh.value).to_str().unwrap(), "enabled");
    }

    clear_context();
}

#[test]
fn software_video_refresh_marks_top_left_origin() {
    let _guard = lock_callback_tests();
    let fb = Arc::new(RwLock::new(FrameBuffer {
        width: 0,
        height: 0,
        frame_id: 0,
        bottom_left_origin: true,
        pixels_rgba: Vec::new(),
    }));
    install_context(CallbackContext {
        pixel_format: PixelFormat::Xrgb8888,
        system_dir: CString::new(".").unwrap(),
        ps2_bios: None,
        save_dir: CString::new(".").unwrap(),
        framebuffer: Arc::clone(&fb),
        audio: AudioRing::new_silent(48_000.0),
        av_info: retro_system_av_info::default(),
        input_bitmasks: [0; 4],
        analog_axes: [[0; 4]; 4],
        disk_control: None,
        hw_render: None,
        gl_ctx: None,
        memory_map: Vec::new(),
        switch_docked: false,
        switch_controller_profile: 0,
        vars_dirty: false,
        shake_frames_remaining: 0,
        touch_frames_remaining: 0,
        touch_x: 0,
        touch_y: 0,
        core_id: String::new(),
        var_value_cache: HashMap::new(),
    });

    let px = 0x00112233u32.to_le_bytes();
    unsafe {
        video_refresh_callback(px.as_ptr().cast(), 1, 1, 4);
    }

    let guard = fb.read().unwrap();
    assert_eq!(guard.width, 1);
    assert_eq!(guard.height, 1);
    assert_eq!(guard.frame_id, 1);
    assert!(!guard.bottom_left_origin);
    assert_eq!(guard.pixels_rgba, vec![0x11, 0x22, 0x33, 255]);
    drop(guard);
    clear_context();
}

#[test]
fn citra_3ds_and_android_core_defaults_eliminate_stutters_and_create_cache_dirs() {
    let _guard = lock_callback_tests();
    let nanos = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap()
        .as_nanos();
    let root = std::env::temp_dir().join(format!("ue_citra_dirs_{nanos}"));
    let sys_dir = root.join("system");
    let sav_dir = root.join("saves");
    std::fs::create_dir_all(&sys_dir).unwrap();
    std::fs::create_dir_all(&sav_dir).unwrap();

    install_context(CallbackContext {
        pixel_format: PixelFormat::ZeroRgb1555,
        system_dir: CString::new(sys_dir.to_string_lossy().as_ref()).unwrap(),
        ps2_bios: None,
        save_dir: CString::new(sav_dir.to_string_lossy().as_ref()).unwrap(),
        framebuffer: Arc::new(RwLock::new(FrameBuffer::default())),
        audio: AudioRing::new_silent(48_000.0),
        av_info: retro_system_av_info::default(),
        input_bitmasks: [0; 4],
        analog_axes: [[0; 4]; 4],
        disk_control: None,
        hw_render: None,
        gl_ctx: None,
        memory_map: Vec::new(),
        switch_docked: false,
        switch_controller_profile: 0,
        vars_dirty: false,
        shake_frames_remaining: 0,
        touch_frames_remaining: 0,
        touch_x: 0,
        touch_y: 0,
        core_id: "citra".to_string(),
        var_value_cache: HashMap::new(),
    });

    for base in [&sys_dir, &sav_dir] {
        assert!(base.join("Citra").join("shaders").is_dir());
        assert!(base.join("Citra").join("cache").join("shaders").is_dir());
        assert!(base.join("Citra").join("sysdata").is_dir());
    }

    let expected_android = [
        // 3DS (Citra)
        (b"citra_is_new_3ds".as_slice(), "enabled"),
        (b"citra_use_disk_shader_cache".as_slice(), "disabled"),
        (b"citra_use_async_shader_compilation".as_slice(), "enabled"),
        (b"citra_use_async_presentation".as_slice(), "enabled"),
        (b"citra_render_3d".as_slice(), "off"),
        (b"citra_factor_3d".as_slice(), "0"),
        (b"citra_filter_mode".as_slice(), "enabled"),
        (b"citra_texture_filter".as_slice(), "none"),
        (b"citra_custom_textures".as_slice(), "disabled"),
        // PSP / N64 / PS1 / SNES on Android
        (b"ppsspp_block_transfer_gpu".as_slice(), "enabled"),
        (b"ppsspp_spline_quality".as_slice(), "low"),
        (b"ppsspp_duplicate_frames".as_slice(), "disabled"),
        (b"mupen64plus-MultiSampling".as_slice(), "0"),
        (b"mupen64plus-FXAA".as_slice(), "0"),
        (b"mupen64plus-HybridFilter".as_slice(), "False"),
        (b"pcsx_rearmed_async_cd".as_slice(), "enabled"),
        (b"snes9x_blargg".as_slice(), "disabled"),
    ];

    ACTIVE_CTX.with(|cell| {
        let borrow = cell.borrow();
        let ctx = borrow.as_ref().unwrap();
        for (key, want) in expected_android {
            let ptr = lookup_hardcoded_core_var_for_platform(ctx, key, true);
            assert!(
                !ptr.is_null(),
                "expected Android default for {}",
                String::from_utf8_lossy(key)
            );
            let got = unsafe { CStr::from_ptr(ptr).to_str().unwrap() };
            assert_eq!(got, want, "mismatch for {}", String::from_utf8_lossy(key));
        }

        // Android-only overrides leave desktop defaults untouched where specified
        for android_only in [
            b"ppsspp_spline_quality".as_slice(),
            b"ppsspp_duplicate_frames".as_slice(),
            b"mupen64plus-MultiSampling".as_slice(),
            b"mupen64plus-FXAA".as_slice(),
            b"mupen64plus-HybridFilter".as_slice(),
            b"snes9x_blargg".as_slice(),
        ] {
            let desktop_ptr = lookup_hardcoded_core_var_for_platform(ctx, android_only, false);
            assert!(
                desktop_ptr.is_null(),
                "expected null on desktop for {}",
                String::from_utf8_lossy(android_only)
            );
        }
    });

    clear_context();
    let _ = std::fs::remove_dir_all(&root);
}

#[test]
fn skip_next_video_readback_drops_single_frame_copy_and_resets_cleanly() {
    let _guard = lock_callback_tests();
    let fb = Arc::new(RwLock::new(FrameBuffer::default()));
    install_context(CallbackContext {
        pixel_format: PixelFormat::Xrgb8888,
        system_dir: CString::new(".").unwrap(),
        ps2_bios: None,
        save_dir: CString::new(".").unwrap(),
        framebuffer: Arc::clone(&fb),
        audio: AudioRing::new_silent(48_000.0),
        av_info: retro_system_av_info::default(),
        input_bitmasks: [0; 4],
        analog_axes: [[0; 4]; 4],
        disk_control: None,
        hw_render: None,
        gl_ctx: None,
        memory_map: Vec::new(),
        switch_docked: false,
        switch_controller_profile: 0,
        vars_dirty: false,
        shake_frames_remaining: 0,
        touch_frames_remaining: 0,
        touch_x: 0,
        touch_y: 0,
        core_id: String::new(),
        var_value_cache: HashMap::new(),
    });

    set_skip_next_video_readback(true);
    let px1 = 0x00112233u32.to_le_bytes();
    let px2 = 0x00445566u32.to_le_bytes();
    unsafe {
        // First refresh is skipped before touching framebuffer
        video_refresh_callback(px1.as_ptr().cast(), 1, 1, 4);
        assert_eq!(fb.read().unwrap().frame_id, 0);

        // Next refresh runs normally without extra intervention
        video_refresh_callback(px2.as_ptr().cast(), 1, 1, 4);
    }
    assert_eq!(fb.read().unwrap().frame_id, 1);
    assert_eq!(fb.read().unwrap().pixels_rgba, vec![0x44, 0x55, 0x66, 255]);

    set_skip_next_video_readback(true);
    clear_context();
    assert!(!take_skip_video_readback());
}
