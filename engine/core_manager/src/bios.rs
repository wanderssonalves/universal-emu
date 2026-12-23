use md5::{Digest, Md5};
use serde::{Deserialize, Serialize};
use std::fs::File;
use std::io::{self, Read};
use std::path::Path;
use thiserror::Error;

const CHUNK_SIZE: usize = 64 * 1024;

#[derive(Debug, Error)]
pub enum BiosError {
    #[error("Erro de I/O ao ler arquivo de BIOS: {0}")]
    Io(#[from] io::Error),
    #[error("BIOS desconhecida: '{0}'")]
    UnknownBios(String),
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct BiosSpec {
    pub filename: String,
    pub system: String,
    pub core_id: String,
    pub md5: String,
    pub required: bool,
    pub description: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct BiosValidationResult {
    pub filename: String,
    pub expected_md5: String,
    pub actual_md5: String,
    pub valid: bool,
}

/// Lista de especificações de BIOS conhecidas (apenas metadados e hashes MD5 esperados).
pub fn known_bios_specs() -> Vec<BiosSpec> {
    vec![
        BiosSpec {
            filename: "scph5500.bin".to_string(),
            system: "PlayStation".to_string(),
            core_id: "swanstation".to_string(),
            md5: "8dd7d5296a650fac7319bce665a6a53c".to_string(),
            required: true,
            description: "PlayStation BIOS (Japan)".to_string(),
        },
        BiosSpec {
            filename: "scph5501.bin".to_string(),
            system: "PlayStation".to_string(),
            core_id: "swanstation".to_string(),
            md5: "490f666e1afb15b7362b406ed1cea246".to_string(),
            required: true,
            description: "PlayStation BIOS (USA)".to_string(),
        },
        BiosSpec {
            filename: "scph5502.bin".to_string(),
            system: "PlayStation".to_string(),
            core_id: "swanstation".to_string(),
            md5: "32736f17079d0b2b7024407c39bd3050".to_string(),
            required: true,
            description: "PlayStation BIOS (Europe)".to_string(),
        },
        BiosSpec {
            filename: "gba_bios.bin".to_string(),
            system: "Game Boy Advance".to_string(),
            core_id: "mgba".to_string(),
            md5: "a860e8c0b6d573d191e4ec7db1b1e4f6".to_string(),
            required: false,
            description: "Game Boy Advance BIOS (opcional)".to_string(),
        },
        BiosSpec {
            filename: "mpr-17933.bin".to_string(),
            system: "Sega Saturn".to_string(),
            core_id: "mednafen_saturn".to_string(),
            md5: "3240872c70984b6cbfda1586cab68dbe".to_string(),
            required: true,
            description: "Sega Saturn BIOS (USA/Europe)".to_string(),
        },
        BiosSpec {
            filename: "sega_101.bin".to_string(),
            system: "Sega Saturn".to_string(),
            core_id: "mednafen_saturn".to_string(),
            md5: "85ec9ca47d8f6807718156cbcca8b964".to_string(),
            required: true,
            description: "Sega Saturn BIOS (Japan)".to_string(),
        },
        BiosSpec {
            filename: "bios7.bin".to_string(),
            system: "Nintendo DS".to_string(),
            core_id: "melonds".to_string(),
            md5: "df692a80a5b1bc90728bc3dfc76cd948".to_string(),
            required: false,
            description: "Nintendo DS ARM7 BIOS (opcional)".to_string(),
        },
        BiosSpec {
            filename: "bios9.bin".to_string(),
            system: "Nintendo DS".to_string(),
            core_id: "melonds".to_string(),
            md5: "a392174eb3e572fed6447e956bde4b25".to_string(),
            required: false,
            description: "Nintendo DS ARM9 BIOS (opcional)".to_string(),
        },
        BiosSpec {
            filename: "dc_boot.bin".to_string(),
            system: "Sega Dreamcast".to_string(),
            core_id: "flycast".to_string(),
            md5: "e10c53c2f8b90bab96ead2d368858623".to_string(),
            required: false,
            description: "Sega Dreamcast Boot BIOS (opcional — Flycast roda em HLE)".to_string(),
        },
        BiosSpec {
            filename: "PS3UPDAT.PUP".to_string(),
            system: "PlayStation 3".to_string(),
            core_id: "ue_ps3".to_string(),
            md5: String::new(),
            required: true,
            description: "Firmware oficial do PlayStation 3 (necessário para RPCS3)".to_string(),
        },
        BiosSpec {
            filename: "PSP2UPDAT.PUP".to_string(),
            system: "PlayStation Vita".to_string(),
            core_id: "ue_vita".to_string(),
            md5: String::new(),
            required: true,
            description: "Firmware oficial do PlayStation Vita (necessário para Vita3K)".to_string(),
        },
        BiosSpec {
            filename: "keys.txt".to_string(),
            system: "Wii U".to_string(),
            core_id: "ue_wiiu".to_string(),
            md5: String::new(),
            required: false,
            description: "Chaves Wii U (opcional para .wua/.rpx; necessária para .wud/.wux no Cemu)".to_string(),
        },
    ]
}

/// Calcula o hash MD5 (hex minúsculo) de um arquivo de BIOS lendo em chunks de 64 KB.
pub fn compute_file_md5(path: &Path) -> Result<String, BiosError> {
    let mut file = File::open(path)?;
    let mut hasher = Md5::new();
    let mut buffer = [0u8; CHUNK_SIZE];

    loop {
        let bytes_read = file.read(&mut buffer)?;
        if bytes_read == 0 {
            break;
        }
        hasher.update(&buffer[..bytes_read]);
    }

    Ok(hex::encode(hasher.finalize()))
}

/// Valida um arquivo de BIOS contra um hash MD5 esperado (case-insensitive).
pub fn validate_bios_file(
    path: &Path,
    expected_md5: &str,
) -> Result<BiosValidationResult, BiosError> {
    let actual_md5 = compute_file_md5(path)?;
    let expected_norm = expected_md5.trim().to_ascii_lowercase();
    let filename = path
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or_default()
        .to_string();

    Ok(BiosValidationResult {
        filename,
        valid: actual_md5 == expected_norm,
        expected_md5: expected_norm,
        actual_md5,
    })
}

/// Valida um arquivo de BIOS importado pelo usuário comparando com `known_bios_specs()`.
/// Para firmwares/chaves sem hash fixo (`md5` vazio), valida existência e conteúdo não vazio.
pub fn validate_known_bios(path: &Path) -> Result<BiosValidationResult, BiosError> {
    let filename = path
        .file_name()
        .and_then(|n| n.to_str())
        .ok_or_else(|| BiosError::UnknownBios(path.display().to_string()))?;

    let spec = known_bios_specs()
        .into_iter()
        .find(|s| s.filename.eq_ignore_ascii_case(filename))
        .ok_or_else(|| BiosError::UnknownBios(filename.to_string()))?;

    if spec.md5.is_empty() {
        let actual_md5 = compute_file_md5(path)?;
        let non_empty = std::fs::metadata(path).map(|m| m.len() > 0).unwrap_or(false);
        return Ok(BiosValidationResult {
            filename: filename.to_string(),
            expected_md5: String::new(),
            actual_md5,
            valid: non_empty,
        });
    }

    validate_bios_file(path, &spec.md5)
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
pub struct CoreFirmwareDiagnostic {
    pub core_id: String,
    pub backend_name: String,
    pub system: String,
    pub ready: bool,
    pub required: bool,
    pub expected_files: Vec<String>,
    pub found_files: Vec<String>,
    pub missing_files: Vec<String>,
    pub message: String,
}

fn non_empty_file(path: &Path) -> bool {
    path.is_file() && std::fs::metadata(path).map(|m| m.len() > 0).unwrap_or(false)
}

fn non_empty_dir(path: &Path) -> bool {
    path.is_dir()
        && std::fs::read_dir(path)
            .map(|mut d| d.next().is_some())
            .unwrap_or(false)
}

fn ps2_bios_has_rom_directory(path: &Path) -> bool {
    let Ok(metadata) = path.metadata() else {
        return false;
    };
    if !metadata.is_file() || !(0x400000..=0x800000).contains(&metadata.len()) {
        return false;
    }
    let Ok(bytes) = std::fs::read(path) else {
        return false;
    };
    let Some(reset) = bytes
        .as_chunks::<16>()
        .0
        .iter()
        .position(|entry| entry.starts_with(b"RESET\0"))
    else {
        return false;
    };
    let mut file_offset = 0usize;
    for entry in bytes[reset * 16..].as_chunks::<16>().0 {
        if entry[0] == 0 {
            break;
        }
        let size = u32::from_le_bytes([entry[12], entry[13], entry[14], entry[15]]) as usize;
        if entry.starts_with(b"ROMVER\0") {
            return size >= 14
                && bytes
                    .get(file_offset..file_offset + 14)
                    .is_some_and(|version| {
                        version[..4].iter().all(u8::is_ascii_digit)
                            && version[6..].iter().all(u8::is_ascii_digit)
                    });
        }
        file_offset = file_offset.saturating_add(size.saturating_add(15) & !15);
        if file_offset > bytes.len() {
            break;
        }
    }
    false
}

/// Diagnostica se os arquivos de BIOS/firmware esperados por um core estão presentes em `system_dir`.
pub fn diagnose_core_firmware(core_id: &str, system_dir: &Path) -> CoreFirmwareDiagnostic {
    let sys_display = system_dir.display();
    match core_id {
        "pcsx2" | "lrps2" => {
            let bios_dir = system_dir.join("pcsx2").join("bios");
            let entries = std::fs::read_dir(&bios_dir);
            let mut found = Vec::new();
            let mut invalid = false;
            let mut unreadable = false;
            match entries {
                Ok(entries) => {
                    for entry in entries {
                        let Ok(entry) = entry else {
                            unreadable = true;
                            continue;
                        };
                        if ps2_bios_has_rom_directory(&entry.path()) {
                            found.push(entry.file_name().to_string_lossy().into_owned());
                        } else if entry.path().extension().is_some_and(|ext| ext.eq_ignore_ascii_case("bin")) {
                            invalid = true;
                        }
                    }
                }
                Err(error) => unreadable = error.kind() != io::ErrorKind::NotFound,
            }
            found.sort_unstable();
            let ready = !found.is_empty();
            let dir = bios_dir.display();
            let message = if ready {
                format!("BIOS de PS2 detectada em '{dir}' ({}).", found.join(", "))
            } else if unreadable {
                format!("O LRPS2 não conseguiu ler a pasta de BIOS '{dir}'. Verifique as permissões da pasta.")
            } else if invalid {
                format!("A BIOS de PS2 em '{dir}' está incompleta ou incompatível. Use um dump extraído de 4 MiB, como SCPH-70012.bin.")
            } else {
                format!("BIOS de PS2 ausente. Coloque um dump extraído de 4 MiB, como SCPH-70012.bin, em '{dir}'.")
            };
            let expected = "pcsx2/bios/SCPH-70012.bin (nome de exemplo)".to_string();
            CoreFirmwareDiagnostic {
                core_id: core_id.to_string(),
                backend_name: "pcsx2".to_string(),
                system: "PlayStation 2".to_string(),
                ready,
                required: true,
                expected_files: vec![expected.clone()],
                found_files: found,
                missing_files: if ready { Vec::new() } else { vec![expected] },
                message,
            }
        }
        "ue_ps3" | "rpcs3" => {
            let candidates = [
                ("PS3UPDAT.PUP", system_dir.join("PS3UPDAT.PUP"), false),
                ("rpcs3/dev_flash", system_dir.join("rpcs3").join("dev_flash"), true),
                ("dev_flash", system_dir.join("dev_flash"), true),
            ];
            let found: Vec<String> = candidates
                .iter()
                .filter(|(_, p, is_dir)| if *is_dir { non_empty_dir(p) } else { non_empty_file(p) })
                .map(|(label, _, _)| (*label).to_string())
                .collect();
            let ready = !found.is_empty();
            let missing = if ready {
                Vec::new()
            } else {
                vec!["PS3UPDAT.PUP".to_string()]
            };
            let message = if ready {
                format!("Firmware PS3 detectada ({}) para RPCS3.", found.join(", "))
            } else {
                format!(
                    "Firmware PS3 ausente: coloque PS3UPDAT.PUP (ou rpcs3/dev_flash) em '{sys_display}' para executar jogos no RPCS3."
                )
            };
            CoreFirmwareDiagnostic {
                core_id: core_id.to_string(),
                backend_name: "rpcs3".to_string(),
                system: "PlayStation 3".to_string(),
                ready,
                required: true,
                expected_files: vec!["PS3UPDAT.PUP".to_string(), "rpcs3/dev_flash".to_string()],
                found_files: found,
                missing_files: missing,
                message,
            }
        }
        "ue_vita" | "vita3k" => {
            let candidates = [
                ("PSP2UPDAT.PUP", system_dir.join("PSP2UPDAT.PUP"), false),
                ("PSVUPDAT.PUP", system_dir.join("PSVUPDAT.PUP"), false),
                ("vita3k/os0", system_dir.join("vita3k").join("os0"), true),
            ];
            let found: Vec<String> = candidates
                .iter()
                .filter(|(_, p, is_dir)| if *is_dir { non_empty_dir(p) } else { non_empty_file(p) })
                .map(|(label, _, _)| (*label).to_string())
                .collect();
            let ready = !found.is_empty();
            let missing = if ready {
                Vec::new()
            } else {
                vec!["PSP2UPDAT.PUP".to_string()]
            };
            let message = if ready {
                format!("Firmware PS Vita detectada ({}) para Vita3K.", found.join(", "))
            } else {
                format!(
                    "Firmware PS Vita ausente: coloque PSP2UPDAT.PUP em '{sys_display}' para executar jogos no Vita3K."
                )
            };
            CoreFirmwareDiagnostic {
                core_id: core_id.to_string(),
                backend_name: "vita3k".to_string(),
                system: "PlayStation Vita".to_string(),
                ready,
                required: true,
                expected_files: vec!["PSP2UPDAT.PUP".to_string(), "PSVUPDAT.PUP".to_string()],
                found_files: found,
                missing_files: missing,
                message,
            }
        }
        "ue_wiiu" | "cemu" => {
            let candidates = [
                ("keys.txt", system_dir.join("keys.txt")),
                ("cemu/keys.txt", system_dir.join("cemu").join("keys.txt")),
            ];
            let found: Vec<String> = candidates
                .iter()
                .filter(|(_, p)| non_empty_file(p))
                .map(|(label, _)| (*label).to_string())
                .collect();
            let missing = if found.is_empty() {
                vec!["keys.txt".to_string()]
            } else {
                Vec::new()
            };
            let message = if found.is_empty() {
                format!(
                    "Wii U (Cemu) pronto para .wua/.rpx; para imagens criptografadas (.wud/.wux), adicione keys.txt em '{sys_display}'."
                )
            } else {
                format!("Chaves Wii U detectadas ({}) para Cemu.", found.join(", "))
            };
            CoreFirmwareDiagnostic {
                core_id: core_id.to_string(),
                backend_name: "cemu".to_string(),
                system: "Wii U".to_string(),
                ready: true,
                required: false,
                expected_files: vec!["keys.txt".to_string()],
                found_files: found,
                missing_files: missing,
                message,
            }
        }
        "swanstation" => {
            let candidates = ["scph5500.bin", "scph5501.bin", "scph5502.bin"];
            let found: Vec<String> = candidates
                .iter()
                .filter(|f| non_empty_file(&system_dir.join(f)))
                .map(|f| (*f).to_string())
                .collect();
            let ready = !found.is_empty();
            let missing: Vec<String> = if ready {
                Vec::new()
            } else {
                candidates.iter().map(|s| (*s).to_string()).collect()
            };
            let message = if ready {
                format!("BIOS PS1 detectada ({}).", found.join(", "))
            } else {
                format!(
                    "BIOS PS1 ausente: coloque scph5500.bin, scph5501.bin ou scph5502.bin em '{sys_display}'."
                )
            };
            CoreFirmwareDiagnostic {
                core_id: core_id.to_string(),
                backend_name: "swanstation".to_string(),
                system: "PlayStation".to_string(),
                ready,
                required: true,
                expected_files: candidates.iter().map(|s| (*s).to_string()).collect(),
                found_files: found,
                missing_files: missing,
                message,
            }
        }
        _ => CoreFirmwareDiagnostic {
            core_id: core_id.to_string(),
            backend_name: core_id.to_string(),
            system: String::new(),
            ready: true,
            required: false,
            expected_files: Vec::new(),
            found_files: Vec::new(),
            missing_files: Vec::new(),
            message: format!("Nenhuma BIOS obrigatória registrada para '{core_id}'."),
        },
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;
    use std::time::{SystemTime, UNIX_EPOCH};

    fn temp_dir(name: &str) -> std::path::PathBuf {
        let nanos = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let dir = std::env::temp_dir().join(format!("ue_bios_test_{name}_{nanos}"));
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    #[test]
    fn lrps2_diagnostic_checks_bios_location_and_rom_directory() {
        let dir = temp_dir("lrps2");
        let bios_dir = dir.join("pcsx2").join("bios");
        fs::create_dir_all(&bios_dir).unwrap();
        let bios = bios_dir.join("console-dump.bin");
        let mut bytes = vec![0; 0x400000];

        let missing = diagnose_core_firmware("pcsx2", &dir);
        assert!(!missing.ready);
        assert!(missing.message.contains("SCPH-70012.bin"));
        assert!(missing.message.contains(&bios_dir.display().to_string()));

        fs::write(&bios, &bytes).unwrap();
        let invalid = diagnose_core_firmware("pcsx2", &dir);
        assert!(!invalid.ready);
        assert!(invalid.message.contains("incompleta ou incompatível"));

        bytes[16..30].copy_from_slice(b"0200AC20040614");
        bytes[32..37].copy_from_slice(b"RESET");
        bytes[44] = 16;
        bytes[48..54].copy_from_slice(b"ROMVER");
        bytes[60] = 14;
        fs::write(&bios, &bytes).unwrap();
        let found = diagnose_core_firmware("lrps2", &dir);
        assert!(found.ready);
        assert_eq!(found.found_files, ["console-dump.bin"]);
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn ps3_vita_wiiu_diagnostics_report_missing_and_present_correctly() {
        let dir = temp_dir("fw_diag");

        let ps3_missing = diagnose_core_firmware("ue_ps3", &dir);
        assert!(!ps3_missing.ready);
        assert!(ps3_missing.required);
        assert_eq!(ps3_missing.backend_name, "rpcs3");
        assert!(ps3_missing.message.contains("PS3UPDAT.PUP"));

        fs::write(dir.join("PS3UPDAT.PUP"), b"dummy_pup").unwrap();
        let ps3_ok = diagnose_core_firmware("ue_ps3", &dir);
        assert!(ps3_ok.ready);
        assert!(ps3_ok.missing_files.is_empty());

        let vita_missing = diagnose_core_firmware("ue_vita", &dir);
        assert!(!vita_missing.ready);
        assert_eq!(vita_missing.backend_name, "vita3k");
        assert!(vita_missing.message.contains("PSP2UPDAT.PUP"));

        fs::write(dir.join("PSP2UPDAT.PUP"), b"dummy_vita").unwrap();
        let vita_ok = diagnose_core_firmware("ue_vita", &dir);
        assert!(vita_ok.ready);

        let wiiu_no_keys = diagnose_core_firmware("ue_wiiu", &dir);
        assert!(wiiu_no_keys.ready);
        assert!(!wiiu_no_keys.required);
        assert_eq!(wiiu_no_keys.backend_name, "cemu");
        assert_eq!(wiiu_no_keys.missing_files, vec!["keys.txt".to_string()]);

        fs::write(dir.join("keys.txt"), b"0000").unwrap();
        let wiiu_keys = diagnose_core_firmware("ue_wiiu", &dir);
        assert!(wiiu_keys.ready);
        assert!(wiiu_keys.missing_files.is_empty());

        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn validate_known_bios_accepts_variable_hash_firmware() {
        let dir = temp_dir("known_var");
        let pup = dir.join("PS3UPDAT.PUP");
        fs::write(&pup, b"ps3_fw_bytes").unwrap();
        let res = validate_known_bios(&pup).unwrap();
        assert!(res.valid);
        assert!(res.expected_md5.is_empty());
        assert!(!res.actual_md5.is_empty());
        let _ = fs::remove_dir_all(&dir);
    }
}
