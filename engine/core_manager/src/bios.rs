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
pub fn validate_known_bios(path: &Path) -> Result<BiosValidationResult, BiosError> {
    let filename = path
        .file_name()
        .and_then(|n| n.to_str())
        .ok_or_else(|| BiosError::UnknownBios(path.display().to_string()))?;

    let spec = known_bios_specs()
        .into_iter()
        .find(|s| s.filename.eq_ignore_ascii_case(filename))
        .ok_or_else(|| BiosError::UnknownBios(filename.to_string()))?;

    validate_bios_file(path, &spec.md5)
}
