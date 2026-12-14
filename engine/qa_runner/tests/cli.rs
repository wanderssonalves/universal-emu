#![cfg(windows)]
use serde_json::Value;
use std::{fs, process::Command};

#[test]
fn audit_missing_dll_without_exposing_profile_or_mutating_it() {
    let base = std::env::temp_dir().join(format!(
        "ue-privacy-test-{}-{}",
        std::process::id(),
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    fs::create_dir(&base).unwrap();
    let profile = base.join("private-account");
    fs::create_dir(&profile).unwrap();
    let catalog = r#"{"cores":[{"id":"test","extensions":["test"],"requires_bios":false}]}"#;
    fs::write(base.join("cores_catalog.json"), catalog).unwrap();
    let library = br#"[{"coreId":"test","romPath":"private-title.test"}]"#;
    fs::write(profile.join("library.json"), library).unwrap();
    let result = Command::new(env!("CARGO_BIN_EXE_ue_self_eval"))
        .arg("--repo")
        .arg(&base)
        .arg("--desktop")
        .arg(&base)
        .arg("--profile")
        .arg(&profile)
        .arg("--out")
        .arg(&base)
        .arg("--strict")
        .output()
        .unwrap();
    assert_eq!(result.status.code(), Some(1));
    for extension in ["json", "md"] {
        let text = fs::read_to_string(base.join(format!("SELF-EVAL-REPORT.{extension}"))).unwrap();
        assert!(
            !text.contains("private-")
                && !text.contains("ue-privacy-test")
                && !text.contains("Users")
        );
        if extension == "json" {
            let report: Value = serde_json::from_str(&text).unwrap();
            assert_eq!(report["catalog"]["desktop"], false);
            assert_eq!(report["cores"][0]["status"], "FALHA");
            assert_eq!(report["cores"][0]["abi"]["exists"], false);
        }
    }
    assert_eq!(fs::read(profile.join("library.json")).unwrap(), library);
    fs::remove_dir_all(base).unwrap();
}

#[test]
fn standalone_core_validates_emulator_exe_instead_of_libretro_dll() {
    let base = std::env::temp_dir().join(format!(
        "ue-standalone-test-{}-{}",
        std::process::id(),
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    fs::create_dir(&base).unwrap();
    let profile = base.join("profile");
    fs::create_dir(&profile).unwrap();

    // Minimal valid x64 PE executable header (MZ + PE\0\0 + AMD64 + EXECUTABLE_IMAGE + PE32+)
    let mut fake_exe = vec![0u8; 128];
    fake_exe[0..2].copy_from_slice(b"MZ");
    fake_exe[60..64].copy_from_slice(&64u32.to_le_bytes());
    fake_exe[64..70].copy_from_slice(b"PE\0\0\x64\x86");
    fake_exe[64 + 22] = 0x02; // IMAGE_FILE_EXECUTABLE_IMAGE
    fake_exe[64 + 24..64 + 26].copy_from_slice(&[0x0b, 2]); // PE32+

    let rpcs3_dir = base.join("emulators").join("rpcs3");
    fs::create_dir_all(&rpcs3_dir).unwrap();
    fs::write(rpcs3_dir.join("rpcs3.exe"), &fake_exe).unwrap();

    let catalog = r#"{"cores":[
        {"id":"ue_ps3","backend":"standalone","extensions":["iso"],"requires_bios":false},
        {"id":"ue_switch","backend":"standalone","extensions":["nsp"],"requires_bios":false}
    ]}"#;
    fs::write(base.join("cores_catalog.json"), catalog).unwrap();

    let result = Command::new(env!("CARGO_BIN_EXE_ue_self_eval"))
        .arg("--repo")
        .arg(&base)
        .arg("--desktop")
        .arg(&base)
        .arg("--profile")
        .arg(&profile)
        .arg("--out")
        .arg(&base)
        .output()
        .unwrap();
    assert!(result.status.success());

    let text = fs::read_to_string(base.join("SELF-EVAL-REPORT.json")).unwrap();
    let report: Value = serde_json::from_str(&text).unwrap();

    // ue_ps3 has a valid standalone exe -> not penalized as FALHA / missing DLL
    assert_eq!(report["cores"][0]["id"], "ue_ps3");
    assert_eq!(report["cores"][0]["abi"]["exists"], true);
    assert_eq!(report["cores"][0]["abi"]["x64"], true);
    assert!(report["cores"][0]["abi"]["error"].is_null());
    assert_eq!(report["cores"][0]["status"], "DEPENDÊNCIA");

    // ue_switch has no exe -> reports missing standalone executable, not DLL
    assert_eq!(report["cores"][1]["id"], "ue_switch");
    assert_eq!(report["cores"][1]["abi"]["exists"], false);
    assert_eq!(
        report["cores"][1]["abi"]["error"],
        "executável standalone ausente"
    );
    assert_eq!(report["cores"][1]["status"], "FALHA");

    fs::remove_dir_all(base).unwrap();
}
