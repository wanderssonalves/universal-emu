use std::fs;
use std::path::{Path, PathBuf};
use std::thread;
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use crossbeam_channel::bounded;

use crate::rewind::RewindBuffer;
use crate::state_io::StateOpStatus;

use super::rom_prep::{dolphin_needs_nunchuk, normalize_prosystem_header};
use super::worker_loop::{
    execute_load_state, execute_save_state, next_readback_skip_state, try_capture_rewind_frame,
};
use super::*;

fn test_temp_dir(name: &str) -> PathBuf {
    let nanos = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap()
        .as_nanos();
    std::env::temp_dir().join(format!("ue_sess_{name}_{nanos}"))
}

#[test]
fn unrelated_a78_mapper_is_never_rewritten() {
    let mut bytes = vec![0; 128 + 131072];
    bytes[53..55].copy_from_slice(&[8, 2]);
    let original = bytes.clone();
    normalize_prosystem_header(Path::new("prosystem_libretro.dll"), &mut bytes);
    assert_eq!(bytes, original);
    normalize_prosystem_header(Path::new("prosystem_libretro.dll"), &mut []);
}

#[test]
fn dolphin_uses_nunchuk_for_galaxy_wii_disc() {
    let dir = test_temp_dir("dolphin_nunchuk");
    fs::create_dir_all(&dir).unwrap();
    let rom = dir.join("game.nkit.iso");
    let mut header = [0; 28];
    header[..6].copy_from_slice(b"RMGE01");
    header[0x18..].copy_from_slice(&[0x5d, 0x1c, 0x9e, 0xa3]);
    fs::write(&rom, header).unwrap();
    assert!(dolphin_needs_nunchuk(&rom));

    header[..6].copy_from_slice(b"RMCE01");
    fs::write(&rom, header).unwrap();
    assert!(!dolphin_needs_nunchuk(&rom));
    fs::remove_dir_all(&dir).unwrap();
}

#[test]
fn save_state_unsupported_core_returns_unsupported() {
    let dir = test_temp_dir("unsupported");
    let path = dir.join("slot1.state");
    let res = execute_save_state(42, 7, &path, || 0, |_| unreachable!());
    assert_eq!(res.session_id, 42);
    assert_eq!(res.op_id, 7);
    assert_eq!(res.status, StateOpStatus::Unsupported);
    assert!(!path.exists());
}

#[test]
fn save_state_core_failure_returns_core_failed() {
    let dir = test_temp_dir("core_fail");
    let path = dir.join("slot1.state");
    let res = execute_save_state(10, 11, &path, || 128, |_| false);
    assert_eq!(res.status, StateOpStatus::CoreFailed);
    assert!(!path.exists());
}

#[test]
fn save_and_load_state_roundtrip_and_incompatible_rejection() {
    let dir = test_temp_dir("roundtrip");
    let path = dir.join("slot1.state");
    let payload = b"emulator-state-bytes-v1";

    let save_res = execute_save_state(5, 100, &path, || payload.len(), |buf| {
        buf.copy_from_slice(payload);
        true
    });
    assert_eq!(save_res.status, StateOpStatus::Ok);
    assert_eq!(save_res.session_id, 5);
    assert_eq!(save_res.op_id, 100);

    let mut loaded = Vec::new();
    let load_ok = execute_load_state(5, 101, &path, |bytes| {
        loaded.extend_from_slice(bytes);
        true
    });
    assert_eq!(load_ok.status, StateOpStatus::Ok);
    assert_eq!(loaded, payload);

    let load_reject = execute_load_state(5, 102, &path, |_| false);
    assert_eq!(load_reject.status, StateOpStatus::IncompatibleState);

    let _ = fs::remove_dir_all(&dir);
}

#[test]
fn non_bios_cores_never_blame_bios_and_hw_reset_reports_egl() {
    assert!(!core_requires_mandatory_bios("mgba"));
    assert!(!core_requires_mandatory_bios("libmgba_libretro_android"));
    assert!(!core_requires_mandatory_bios("citra"));
    assert!(!core_requires_mandatory_bios("snes9x"));
    assert!(core_requires_mandatory_bios("pcsx2"));
    assert!(core_requires_mandatory_bios("mednafen_saturn"));

    let gba_err = HostError::GameLoadFailed {
        core: "mgba".to_string(),
        rom: "emerald.gba".to_string(),
        requires_bios: core_requires_mandatory_bios("mgba"),
        reason: None,
    }
    .to_string();
    assert!(!gba_err.to_ascii_lowercase().contains("bios"));

    let citra_err = HostError::GameLoadFailed {
        core: "citra".to_string(),
        rom: "game.3ds".to_string(),
        requires_bios: core_requires_mandatory_bios("citra"),
        reason: None,
    }
    .to_string();
    assert!(citra_err.contains("descriptografada"));

    let hw_err = HostError::HwContextResetFailed {
        core: "citra".to_string(),
        details: "EGL_BAD_MATCH".to_string(),
    }
    .to_string();
    assert!(hw_err.contains("OpenGL/EGL"));
    assert!(!hw_err.to_ascii_lowercase().contains("bios"));
}

#[test]
fn prepare_rom_for_core_extracts_gba_from_zip() {
    use std::io::Write;
    let dir = test_temp_dir("zip_rom");
    fs::create_dir_all(&dir).unwrap();
    let zip_path = dir.join("pokemon_emerald.zip");
    {
        let f = fs::File::create(&zip_path).unwrap();
        let mut z = zip::ZipWriter::new(f);
        let opts = zip::write::SimpleFileOptions::default();
        z.start_file("readme.txt", opts).unwrap();
        z.write_all(b"info").unwrap();
        z.start_file("folder/emerald.gba", opts).unwrap();
        z.write_all(b"GBA_ROM_DATA_1234").unwrap();
        z.finish().unwrap();
    }

    let extracted = prepare_rom_for_core("mgba", &zip_path, &dir).unwrap();
    assert_eq!(
        extracted.file_name().and_then(|n| n.to_str()),
        Some("emerald.gba")
    );
    assert_eq!(fs::read(&extracted).unwrap(), b"GBA_ROM_DATA_1234");
    let _ = fs::remove_dir_all(&dir);
}

#[test]
fn session_startup_panic_reports_readable_error_without_hanging() {
    let (init_tx, init_rx) = bounded::<Result<(), HostError>>(1);
    let handle = thread::spawn(move || {
        run_core_with_panic_guard("mgba", "emerald.gba", &init_tx, || {
            panic!("ndk-context not initialized");
        });
    });

    let result = init_rx
        .recv_timeout(Duration::from_secs(2))
        .expect("init_rx must receive panic error without hanging");
    handle
        .join()
        .expect("worker thread must not unwind past guard");

    let err_msg = result.expect_err("expected HostError on panic").to_string();
    assert!(
        err_msg.contains("Panic interno na thread de emulação: ndk-context not initialized"),
        "unexpected error message: {err_msg}"
    );
    assert!(!err_msg.to_ascii_lowercase().contains("bios"));
}

#[test]
fn core_supports_realtime_rewind_whitelists_only_lightweight_2d_cores() {
    let supported_2d = [
        "mgba",
        "libmgba_libretro_android",
        "snes9x",
        "fceumm",
        "gambatte",
        "genesis_plus_gx",
        "picodrive",
        "stella",
        "prosystem",
        "mednafen_ngp",
        "mednafen_vb",
    ];
    for core in supported_2d {
        assert!(
            core_supports_realtime_rewind(core),
            "expected realtime rewind enabled for 2D core '{core}'"
        );
    }

    let unsupported_heavy = [
        "melonds",
        "citra",
        "libcitra_libretro_android",
        "azahar",
        "libazahar_libretro_android",
        "ppsspp",
        "mupen64plus_next",
        "mupen64plus_next_gles3",
        "libmupen64plus_next_gles3_libretro_android",
        "pcsx_rearmed",
        "mednafen_saturn",
        "flycast",
        "dolphin",
        "pcsx2",
        "lrps2",
        "play",
    ];
    for core in unsupported_heavy {
        assert!(
            !core_supports_realtime_rewind(core),
            "expected realtime rewind disabled for heavy/3D core '{core}'"
        );
    }
}

#[test]
fn rewind_capture_skips_heavy_cores_and_caches_unsupported_serialize_size() {
    // 1) Quando !core_supports_realtime_rewind, nunca invoca retro_serialize_size / retro_serialize,
    // mesmo que rewind_buf.is_enabled() seja true.
    let mut buf = RewindBuffer::new();
    buf.set_enabled(true);
    let mut serialize_supported = None;
    try_capture_rewind_frame(
        core_supports_realtime_rewind("libcitra_libretro_android"),
        &mut serialize_supported,
        &mut buf,
        false,
        || panic!("retro_serialize_size must never be called for unsupported 3D cores"),
        |_| panic!("retro_serialize must never be called for unsupported 3D cores"),
    );
    assert_eq!(serialize_supported, None);
    assert!(buf.is_empty());

    // 2) Em core 2D elegível, se retro_serialize_size() retornar 0 na primeira checagem,
    // cacheia Some(false) e nunca repete a chamada nos frames seguintes.
    let mut size_calls = 0usize;
    try_capture_rewind_frame(
        core_supports_realtime_rewind("mgba"),
        &mut serialize_supported,
        &mut buf,
        false,
        || {
            size_calls += 1;
            0
        },
        |_| panic!("retro_serialize must not be called when size == 0"),
    );
    assert_eq!(size_calls, 1);
    assert_eq!(serialize_supported, Some(false));
    try_capture_rewind_frame(
        true,
        &mut serialize_supported,
        &mut buf,
        false,
        || panic!("retro_serialize_size must not be called after caching Some(false)"),
        |_| unreachable!(),
    );

    // 3) Se retro_serialize_size() exceder MAX_SNAPSHOT_BYTES, também cacheia Some(false).
    let mut oversize_supported = None;
    let mut oversize_calls = 0usize;
    try_capture_rewind_frame(
        true,
        &mut oversize_supported,
        &mut buf,
        false,
        || {
            oversize_calls += 1;
            crate::rewind::MAX_SNAPSHOT_BYTES + 1
        },
        |_| panic!("retro_serialize must not be called when size > MAX_SNAPSHOT_BYTES"),
    );
    assert_eq!(oversize_calls, 1);
    assert_eq!(oversize_supported, Some(false));
    try_capture_rewind_frame(
        true,
        &mut oversize_supported,
        &mut buf,
        false,
        || panic!("retro_serialize_size must not be repeated for oversized game"),
        |_| unreachable!(),
    );

    // 4) Em core 2D elegível com tamanho válido, cacheia Some(true) e captura snapshot.
    let mut ok_supported = None;
    try_capture_rewind_frame(
        true,
        &mut ok_supported,
        &mut buf,
        false,
        || 64,
        |dst| {
            dst.fill(0x5A);
            true
        },
    );
    assert_eq!(ok_supported, Some(true));
    assert_eq!(buf.len(), 1);
}

#[test]
fn smart_readback_skip_caps_at_two_consecutive_frames_and_resets_when_on_budget() {
    let budget = Duration::from_micros(16_667); // ~60 FPS
    let on_time = Duration::from_millis(14);
    let slightly_over_within_margin = Duration::from_millis(19); // <= 19.167ms (1.15x)
    let heavy_frame = Duration::from_millis(24); // > 1.15x budget

    assert_eq!(next_readback_skip_state(on_time, budget, 0), (false, 0));
    assert_eq!(
        next_readback_skip_state(slightly_over_within_margin, budget, 0),
        (false, 0)
    );

    // 1st heavy frame -> skip 1
    let (skip1, count1) = next_readback_skip_state(heavy_frame, budget, 0);
    assert!(skip1);
    assert_eq!(count1, 1);

    // 2nd consecutive heavy frame -> skip 2
    let (skip2, count2) = next_readback_skip_state(heavy_frame, budget, count1);
    assert!(skip2);
    assert_eq!(count2, 2);

    // 3rd consecutive heavy frame -> forced readback (caps at 2 consecutive skips)
    let (skip3, count3) = next_readback_skip_state(heavy_frame, budget, count2);
    assert!(!skip3);
    assert_eq!(count3, 0);

    // Recovery after 1 skip resets streak immediately when frame finishes on budget
    assert_eq!(next_readback_skip_state(on_time, budget, 1), (false, 0));
}
