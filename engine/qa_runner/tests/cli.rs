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
