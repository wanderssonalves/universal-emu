pub mod bios;

use serde::{Deserialize, Serialize};
use std::collections::{HashMap, HashSet};
use std::fs::{self, File};
use std::io::{self, Cursor, Read};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use thiserror::Error;
use zip::ZipArchive;

static STAGING_COUNTER: AtomicU64 = AtomicU64::new(1);

const MAX_ARCHIVE_BYTES: usize = 256 * 1024 * 1024;
const MAX_ENTRY_COUNT: usize = 64;
const MAX_ENTRY_UNCOMPRESSED_BYTES: u64 = 256 * 1024 * 1024;
const MAX_TOTAL_UNCOMPRESSED_BYTES: u64 = 512 * 1024 * 1024;

const REQUIRED_LIBRETRO_EXPORTS: &[&str] = &[
    "retro_init",
    "retro_deinit",
    "retro_api_version",
    "retro_get_system_info",
    "retro_get_system_av_info",
    "retro_load_game",
    "retro_run",
];

#[derive(Debug, Clone, Copy)]
struct InstallLimits {
    max_archive_bytes: usize,
    max_entry_count: usize,
    max_entry_uncompressed_bytes: u64,
    max_total_uncompressed_bytes: u64,
}

impl Default for InstallLimits {
    fn default() -> Self {
        Self {
            max_archive_bytes: MAX_ARCHIVE_BYTES,
            max_entry_count: MAX_ENTRY_COUNT,
            max_entry_uncompressed_bytes: MAX_ENTRY_UNCOMPRESSED_BYTES,
            max_total_uncompressed_bytes: MAX_TOTAL_UNCOMPRESSED_BYTES,
        }
    }
}

#[derive(Debug, Error)]
pub enum CoreManagerError {
    #[error("Erro de I/O: {0}")]
    Io(#[from] io::Error),
    #[error("Erro ao ler catálogo JSON: {0}")]
    Json(#[from] serde_json::Error),
    #[error("Erro HTTP ao baixar core: {0}")]
    Http(#[from] reqwest::Error),
    #[error("Erro ao extrair arquivo ZIP: {0}")]
    Zip(#[from] zip::result::ZipError),
    #[error("Core '{0}' não encontrado no catálogo")]
    NotFound(String),
    #[error("Plataforma '{0}' não possui download disponível para este core")]
    UnsupportedPlatform(String),
    #[error("Falha na verificação SHA-256: esperado {expected}, obtido {actual}")]
    IntegrityCheckFailed { expected: String, actual: String },
    #[error("Violação de segurança no arquivo ZIP: {0}")]
    SecurityViolation(String),
    #[error("Binário de core inválido: {0}")]
    InvalidBinary(String),
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CoreManifest {
    pub id: String,
    pub name: String,
    pub system: String,
    #[serde(default = "default_backend")]
    pub backend: String,
    pub extensions: Vec<String>,
    pub requires_bios: bool,
    pub downloads: HashMap<String, String>,
    #[serde(default)]
    pub sha256: HashMap<String, String>,
}

fn default_backend() -> String {
    "libretro".to_string()
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CoreCatalog {
    pub version: u32,
    pub cores: Vec<CoreManifest>,
}

/// Retorna a chave da plataforma atual para consulta em `cores_catalog.json`.
pub fn current_platform_key() -> &'static str {
    #[cfg(all(target_os = "windows", target_arch = "x86_64"))]
    {
        "windows-x86_64"
    }
    #[cfg(all(target_os = "android", target_arch = "aarch64"))]
    {
        "android-arm64"
    }
    #[cfg(not(any(
        all(target_os = "windows", target_arch = "x86_64"),
        all(target_os = "android", target_arch = "aarch64")
    )))]
    {
        "unknown"
    }
}

fn core_binary_extension() -> &'static str {
    #[cfg(target_os = "windows")]
    {
        "dll"
    }
    #[cfg(target_os = "macos")]
    {
        "dylib"
    }
    #[cfg(not(any(target_os = "windows", target_os = "macos")))]
    {
        "so"
    }
}

fn core_alias_stem(core_id: &str) -> &str {
    match core_id {
        "ue_ps3" => "rpcs3",
        "ue_vita" => "vita3k",
        "ue_wiiu" => "cemu",
        other => other,
    }
}

/// Retorna os nomes exatos de arquivo esperados dentro do ZIP para um `core_id`.
pub fn expected_core_filenames(core_id: &str) -> Vec<String> {
    let ext = core_binary_extension();
    let stem = core_alias_stem(core_id);
    let mut names = vec![format!("{stem}_libretro.{ext}").to_lowercase()];
    if stem != core_id {
        names.push(format!("{core_id}_libretro.{ext}").to_lowercase());
    }
    #[cfg(target_os = "android")]
    {
        names.push(format!("{stem}_libretro_android.{ext}").to_lowercase());
        if stem != core_id {
            names.push(format!("{core_id}_libretro_android.{ext}").to_lowercase());
        }
    }
    names
}

struct StagingDirGuard(PathBuf);

impl Drop for StagingDirGuard {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

/// Gerencia quais emuladores (cores) o usuário escolheu manter instalados.
pub struct CoreManager {
    cores_dir: PathBuf,
}

impl CoreManager {
    pub fn new(cores_dir: PathBuf) -> Self {
        Self { cores_dir }
    }

    pub fn load_catalog_from_str(raw_json: &str) -> Result<CoreCatalog, CoreManagerError> {
        Ok(serde_json::from_str(raw_json)?)
    }

    pub fn core_binary_path(&self, core_id: &str) -> PathBuf {
        let ext = core_binary_extension();
        let stem = core_alias_stem(core_id);
        let alias = self.cores_dir.join(format!("{stem}_libretro.{ext}"));
        if alias.exists() {
            return alias;
        }
        let exact = self.cores_dir.join(format!("{core_id}_libretro.{ext}"));
        if exact.exists() {
            return exact;
        }
        alias
    }

    pub fn is_installed(&self, core_id: &str) -> bool {
        if !self.core_binary_path(core_id).exists() {
            return false;
        }
        if core_id == "ue_switch" {
            let dir = self.cores_dir.join("ue_switch");
            return dir.join("SwitchHost.dll").exists()
                && dir.join("SwitchHost.runtimeconfig.json").exists()
                && dir.join("dotnet").join("host").join("fxr").exists();
        }
        true
    }

    /// Baixa o arquivo `.zip` do core via HTTPS e instala com validação de segurança,
    /// staging, verificação de binário e troca atômica com rollback.
    pub fn install_core(
        &self,
        catalog: &CoreCatalog,
        core_id: &str,
    ) -> Result<PathBuf, CoreManagerError> {
        let manifest = catalog
            .cores
            .iter()
            .find(|c| c.id == core_id)
            .ok_or_else(|| CoreManagerError::NotFound(core_id.to_string()))?;

        let platform = current_platform_key();
        let url = manifest
            .downloads
            .get(platform)
            .ok_or_else(|| CoreManagerError::UnsupportedPlatform(platform.to_string()))?;

        let bytes = reqwest::blocking::get(url)?.error_for_status()?.bytes()?;
        self.install_core_from_bytes(manifest, platform, &bytes)
    }

    /// Instala um core a partir dos bytes de um arquivo `.zip` já baixado.
    pub fn install_core_from_bytes(
        &self,
        manifest: &CoreManifest,
        platform: &str,
        zip_bytes: &[u8],
    ) -> Result<PathBuf, CoreManagerError> {
        self.install_core_from_bytes_with_limits(
            manifest,
            platform,
            zip_bytes,
            InstallLimits::default(),
        )
    }

    fn install_core_from_bytes_with_limits(
        &self,
        manifest: &CoreManifest,
        platform: &str,
        zip_bytes: &[u8],
        limits: InstallLimits,
    ) -> Result<PathBuf, CoreManagerError> {
        if zip_bytes.len() > limits.max_archive_bytes {
            return Err(CoreManagerError::SecurityViolation(format!(
                "Arquivo ZIP excede o limite de {} bytes",
                limits.max_archive_bytes
            )));
        }

        if let Some(expected) = manifest.sha256.get(platform).map(|s| s.trim()) {
            if !expected.is_empty() {
                let actual = sha256_hex(zip_bytes);
                if !actual.eq_ignore_ascii_case(expected) {
                    return Err(CoreManagerError::IntegrityCheckFailed {
                        expected: expected.to_lowercase(),
                        actual,
                    });
                }
            }
        }

        let mut archive = ZipArchive::new(Cursor::new(zip_bytes))?;
        if archive.len() > limits.max_entry_count {
            return Err(CoreManagerError::SecurityViolation(format!(
                "ZIP contém {} entradas (máximo permitido: {})",
                archive.len(),
                limits.max_entry_count
            )));
        }

        let expected_names = expected_core_filenames(&manifest.id);
        let mut seen_entries = HashSet::new();
        let mut total_uncompressed: u64 = 0;
        let mut matched_index: Option<usize> = None;

        for i in 0..archive.len() {
            let entry = archive.by_index(i)?;
            let raw_name = entry.name().to_string();

            validate_zip_entry_path(&raw_name)?;
            if entry.enclosed_name().is_none() {
                return Err(CoreManagerError::SecurityViolation(format!(
                    "Caminho inseguro no ZIP: '{raw_name}'"
                )));
            }

            if let Some(mode) = entry.unix_mode() {
                // S_IFMT = 0o170000, S_IFLNK = 0o120000
                if (mode & 0o170000) == 0o120000 {
                    return Err(CoreManagerError::SecurityViolation(format!(
                        "Link simbólico não permitido no ZIP: '{raw_name}'"
                    )));
                }
            }

            let normalized = normalize_zip_path(&raw_name);
            if !seen_entries.insert(normalized.clone()) {
                return Err(CoreManagerError::SecurityViolation(format!(
                    "Entrada duplicada no ZIP: '{raw_name}'"
                )));
            }

            let entry_size = entry.size();
            if entry_size > limits.max_entry_uncompressed_bytes {
                return Err(CoreManagerError::SecurityViolation(format!(
                    "Entrada '{raw_name}' excede o tamanho máximo permitido ({entry_size} bytes)"
                )));
            }
            total_uncompressed = total_uncompressed
                .checked_add(entry_size)
                .ok_or_else(|| {
                    CoreManagerError::SecurityViolation(
                        "Overflow no tamanho descomprimido total do ZIP".to_string(),
                    )
                })?;
            if total_uncompressed > limits.max_total_uncompressed_bytes {
                return Err(CoreManagerError::SecurityViolation(format!(
                    "Tamanho descomprimido total do ZIP excede o limite de {} bytes",
                    limits.max_total_uncompressed_bytes
                )));
            }

            if !entry.is_dir() {
                if let Some(file_name) = normalized.rsplit('/').next() {
                    if expected_names.iter().any(|exp| exp == file_name) {
                        if matched_index.is_some() {
                            return Err(CoreManagerError::SecurityViolation(format!(
                                "Múltiplos binários candidatos encontrados no ZIP para '{}'",
                                manifest.id
                            )));
                        }
                        matched_index = Some(i);
                    }
                }
            }
        }

        let target_index = matched_index.ok_or_else(|| {
            CoreManagerError::NotFound(format!(
                "Binário esperado ({}) para o core '{}' não encontrado dentro do ZIP",
                expected_names.join(" ou "),
                manifest.id
            ))
        })?;

        fs::create_dir_all(&self.cores_dir)?;

        let seq = STAGING_COUNTER.fetch_add(1, Ordering::Relaxed);
        let staging_dir = self.cores_dir.join(format!(
            ".staging_{}_{}_{}",
            manifest.id,
            std::process::id(),
            seq
        ));
        fs::create_dir_all(&staging_dir)?;
        let _staging_guard = StagingDirGuard(staging_dir.clone());

        let target_path = self.core_binary_path(&manifest.id);
        let staged_file_name = target_path
            .file_name()
            .ok_or_else(|| CoreManagerError::InvalidBinary("Nome de destino inválido".into()))?;
        let staged_path = staging_dir.join(staged_file_name);

        {
            let entry = archive.by_index(target_index)?;
            let mut limited = entry.take(limits.max_entry_uncompressed_bytes.saturating_add(1));
            let mut out = File::create(&staged_path)?;
            let written = io::copy(&mut limited, &mut out)?;
            if written > limits.max_entry_uncompressed_bytes {
                return Err(CoreManagerError::SecurityViolation(format!(
                    "Entrada descomprimida excede o limite de {} bytes",
                    limits.max_entry_uncompressed_bytes
                )));
            }
            out.sync_all()?;
        }

        validate_staged_core_binary(&staged_path)?;

        atomic_swap_with_rollback(&staged_path, &target_path, seq)?;

        Ok(target_path)
    }

    pub fn remove_core(&self, core_id: &str) -> Result<(), CoreManagerError> {
        let path = self.core_binary_path(core_id);
        if path.exists() {
            fs::remove_file(path)?;
        }
        Ok(())
    }
}

fn validate_zip_entry_path(raw_name: &str) -> Result<(), CoreManagerError> {
    if raw_name.is_empty() || raw_name.contains('\0') {
        return Err(CoreManagerError::SecurityViolation(
            "Nome de entrada vazio ou contendo byte nulo".to_string(),
        ));
    }
    if raw_name.starts_with('/') || raw_name.starts_with('\\') {
        return Err(CoreManagerError::SecurityViolation(format!(
            "Caminho absoluto não permitido no ZIP: '{raw_name}'"
        )));
    }
    let bytes = raw_name.as_bytes();
    if bytes.len() >= 2 && bytes[0].is_ascii_alphabetic() && bytes[1] == b':' {
        return Err(CoreManagerError::SecurityViolation(format!(
            "Prefixo de drive não permitido no ZIP: '{raw_name}'"
        )));
    }
    for component in raw_name.split(['/', '\\']) {
        if component == ".." {
            return Err(CoreManagerError::SecurityViolation(format!(
                "Path traversal ('..') não permitido no ZIP: '{raw_name}'"
            )));
        }
    }
    Ok(())
}

fn normalize_zip_path(raw_name: &str) -> String {
    let replaced = raw_name.replace('\\', "/");
    let parts: Vec<&str> = replaced
        .split('/')
        .filter(|part| !part.is_empty() && *part != ".")
        .collect();
    parts.join("/").to_lowercase()
}

fn atomic_swap_with_rollback(
    staged_path: &Path,
    target_path: &Path,
    seq: u64,
) -> Result<(), CoreManagerError> {
    let had_existing = target_path.exists();
    let backup_path = if had_existing {
        let file_name = target_path
            .file_name()
            .and_then(|n| n.to_str())
            .unwrap_or("core");
        let backup = target_path.with_file_name(format!(
            ".{file_name}.bak_{}_{}",
            std::process::id(),
            seq
        ));
        fs::rename(target_path, &backup)?;
        Some(backup)
    } else {
        None
    };

    match fs::rename(staged_path, target_path) {
        Ok(()) => {
            if let Some(backup) = backup_path {
                let _ = fs::remove_file(backup);
            }
            Ok(())
        }
        Err(err) => {
            if let Some(backup) = backup_path {
                let _ = fs::rename(&backup, target_path);
            }
            Err(CoreManagerError::Io(err))
        }
    }
}

/// Valida o binário extraído no diretório de staging sem executá-lo.
/// Em Windows/DLLs, valida cabeçalho PE32+ x64, flag DLL e exports obrigatórios do libretro.
pub fn validate_staged_core_binary(path: &Path) -> Result<(), CoreManagerError> {
    let bytes = fs::read(path)?;
    #[cfg(target_os = "windows")]
    {
        validate_pe64_libretro_dll(&bytes)
    }
    #[cfg(not(target_os = "windows"))]
    {
        if bytes.len() < 4 {
            return Err(CoreManagerError::InvalidBinary(
                "Binário muito pequeno".to_string(),
            ));
        }
        Ok(())
    }
}

/// Valida estaticamente um binário PE32+ (x86_64) DLL e verifica os símbolos exportados do libretro.
pub fn validate_pe64_libretro_dll(bytes: &[u8]) -> Result<(), CoreManagerError> {
    if bytes.len() < 0x40 || &bytes[0..2] != b"MZ" {
        return Err(CoreManagerError::InvalidBinary(
            "Assinatura DOS 'MZ' ausente".to_string(),
        ));
    }

    let pe_offset = read_u32_le(bytes, 0x3C)? as usize;
    if pe_offset + 4 + 20 > bytes.len() || &bytes[pe_offset..pe_offset + 4] != b"PE\0\0" {
        return Err(CoreManagerError::InvalidBinary(
            "Assinatura PE ausente ou truncada".to_string(),
        ));
    }

    let coff_offset = pe_offset + 4;
    let machine = read_u16_le(bytes, coff_offset)?;
    if machine != 0x8664 {
        return Err(CoreManagerError::InvalidBinary(format!(
            "Arquitetura PE inválida: esperado x86_64 (0x8664), obtido 0x{machine:04X}"
        )));
    }

    let num_sections = read_u16_le(bytes, coff_offset + 2)? as usize;
    let size_of_optional_header = read_u16_le(bytes, coff_offset + 16)? as usize;
    let characteristics = read_u16_le(bytes, coff_offset + 18)?;
    if (characteristics & 0x2000) == 0 {
        return Err(CoreManagerError::InvalidBinary(
            "Arquivo PE não possui flag IMAGE_FILE_DLL".to_string(),
        ));
    }

    let opt_offset = coff_offset + 20;
    if size_of_optional_header < 120 || opt_offset + size_of_optional_header > bytes.len() {
        return Err(CoreManagerError::InvalidBinary(
            "Optional Header PE32+ ausente ou truncado".to_string(),
        ));
    }

    let magic = read_u16_le(bytes, opt_offset)?;
    if magic != 0x020B {
        return Err(CoreManagerError::InvalidBinary(format!(
            "Optional Header não é PE32+ (esperado 0x020B, obtido 0x{magic:04X})"
        )));
    }

    let number_of_rva_and_sizes = read_u32_le(bytes, opt_offset + 108)?;
    if number_of_rva_and_sizes < 1 {
        return Err(CoreManagerError::InvalidBinary(
            "Tabela de Data Directories não contém Export Directory".to_string(),
        ));
    }

    let export_rva = read_u32_le(bytes, opt_offset + 112)?;
    let export_size = read_u32_le(bytes, opt_offset + 116)?;
    if export_rva == 0 || export_size < 40 {
        return Err(CoreManagerError::InvalidBinary(
            "DLL não possui tabela de exports válida".to_string(),
        ));
    }

    let sections_offset = opt_offset + size_of_optional_header;
    let sections_end = sections_offset
        .checked_add(num_sections.saturating_mul(40))
        .ok_or_else(|| CoreManagerError::InvalidBinary("Overflow na tabela de seções".into()))?;
    if sections_end > bytes.len() {
        return Err(CoreManagerError::InvalidBinary(
            "Tabela de seções PE truncada".to_string(),
        ));
    }

    let mut sections = Vec::with_capacity(num_sections);
    for idx in 0..num_sections {
        let base = sections_offset + idx * 40;
        let virtual_size = read_u32_le(bytes, base + 8)?;
        let virtual_address = read_u32_le(bytes, base + 12)?;
        let raw_size = read_u32_le(bytes, base + 16)?;
        let raw_ptr = read_u32_le(bytes, base + 20)?;
        sections.push((virtual_address, virtual_size, raw_size, raw_ptr));
    }

    let rva_to_offset = |rva: u32| -> Option<usize> {
        for &(va, vsz, rsz, rptr) in &sections {
            let span = vsz.max(rsz);
            if rva >= va && rva < va.saturating_add(span) {
                let delta = rva - va;
                if delta < rsz {
                    return (rptr as usize).checked_add(delta as usize);
                }
            }
        }
        None
    };

    let export_off = rva_to_offset(export_rva).ok_or_else(|| {
        CoreManagerError::InvalidBinary("Export Directory fora das seções PE".to_string())
    })?;
    if export_off + 40 > bytes.len() {
        return Err(CoreManagerError::InvalidBinary(
            "Export Directory truncado".to_string(),
        ));
    }

    let number_of_names = read_u32_le(bytes, export_off + 24)? as usize;
    let address_of_names_rva = read_u32_le(bytes, export_off + 32)?;
    if number_of_names == 0 || number_of_names > 65_536 {
        return Err(CoreManagerError::InvalidBinary(format!(
            "Número de exports inválido: {number_of_names}"
        )));
    }

    let names_off = rva_to_offset(address_of_names_rva).ok_or_else(|| {
        CoreManagerError::InvalidBinary("AddressOfNames fora das seções PE".to_string())
    })?;
    let names_end = names_off
        .checked_add(number_of_names * 4)
        .ok_or_else(|| CoreManagerError::InvalidBinary("Overflow em AddressOfNames".into()))?;
    if names_end > bytes.len() {
        return Err(CoreManagerError::InvalidBinary(
            "Tabela AddressOfNames truncada".to_string(),
        ));
    }

    let mut exported = HashSet::new();
    for i in 0..number_of_names {
        let name_rva = read_u32_le(bytes, names_off + i * 4)?;
        if let Some(name_off) = rva_to_offset(name_rva) {
            if let Some(rel_end) = bytes[name_off..].iter().position(|&b| b == 0) {
                if let Ok(sym) = std::str::from_utf8(&bytes[name_off..name_off + rel_end]) {
                    exported.insert(sym);
                }
            }
        }
    }

    let missing: Vec<&str> = REQUIRED_LIBRETRO_EXPORTS
        .iter()
        .copied()
        .filter(|sym| !exported.contains(sym))
        .collect();
    if !missing.is_empty() {
        return Err(CoreManagerError::InvalidBinary(format!(
            "DLL não exporta símbolos libretro obrigatórios: {}",
            missing.join(", ")
        )));
    }

    Ok(())
}

fn read_u16_le(bytes: &[u8], offset: usize) -> Result<u16, CoreManagerError> {
    let slice = bytes
        .get(offset..offset + 2)
        .ok_or_else(|| CoreManagerError::InvalidBinary("Leitura PE fora dos limites".into()))?;
    Ok(u16::from_le_bytes([slice[0], slice[1]]))
}

fn read_u32_le(bytes: &[u8], offset: usize) -> Result<u32, CoreManagerError> {
    let slice = bytes
        .get(offset..offset + 4)
        .ok_or_else(|| CoreManagerError::InvalidBinary("Leitura PE fora dos limites".into()))?;
    Ok(u32::from_le_bytes([slice[0], slice[1], slice[2], slice[3]]))
}

/// Implementação padrão FIPS 180-4 de SHA-256 em Rust puro, retornando hex minúsculo.
pub fn sha256_hex(data: &[u8]) -> String {
    const K: [u32; 64] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4,
        0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe,
        0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f,
        0x4a7484aa, 0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
        0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc,
        0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
        0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070, 0x19a4c116,
        0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7,
        0xc67178f2,
    ];

    let mut h: [u32; 8] = [
        0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab,
        0x5be0cd19,
    ];

    let bit_len = (data.len() as u64).wrapping_mul(8);
    let mut padded = Vec::with_capacity((data.len() + 9).div_ceil(64) * 64);
    padded.extend_from_slice(data);
    padded.push(0x80);
    while (padded.len() % 64) != 56 {
        padded.push(0);
    }
    padded.extend_from_slice(&bit_len.to_be_bytes());

    for chunk in padded.as_chunks::<64>().0 {
        let mut w = [0u32; 64];
        for i in 0..16 {
            w[i] = u32::from_be_bytes([
                chunk[i * 4],
                chunk[i * 4 + 1],
                chunk[i * 4 + 2],
                chunk[i * 4 + 3],
            ]);
        }
        for i in 16..64 {
            let s0 = w[i - 15].rotate_right(7) ^ w[i - 15].rotate_right(18) ^ (w[i - 15] >> 3);
            let s1 = w[i - 2].rotate_right(17) ^ w[i - 2].rotate_right(19) ^ (w[i - 2] >> 10);
            w[i] = w[i - 16]
                .wrapping_add(s0)
                .wrapping_add(w[i - 7])
                .wrapping_add(s1);
        }

        let [mut a, mut b, mut c, mut d, mut e, mut f, mut g, mut hh] = h;
        for i in 0..64 {
            let s1 = e.rotate_right(6) ^ e.rotate_right(11) ^ e.rotate_right(25);
            let ch = (e & f) ^ ((!e) & g);
            let temp1 = hh
                .wrapping_add(s1)
                .wrapping_add(ch)
                .wrapping_add(K[i])
                .wrapping_add(w[i]);
            let s0 = a.rotate_right(2) ^ a.rotate_right(13) ^ a.rotate_right(22);
            let maj = (a & b) ^ (a & c) ^ (b & c);
            let temp2 = s0.wrapping_add(maj);

            hh = g;
            g = f;
            f = e;
            e = d.wrapping_add(temp1);
            d = c;
            c = b;
            b = a;
            a = temp1.wrapping_add(temp2);
        }

        h[0] = h[0].wrapping_add(a);
        h[1] = h[1].wrapping_add(b);
        h[2] = h[2].wrapping_add(c);
        h[3] = h[3].wrapping_add(d);
        h[4] = h[4].wrapping_add(e);
        h[5] = h[5].wrapping_add(f);
        h[6] = h[6].wrapping_add(g);
        h[7] = h[7].wrapping_add(hh);
    }

    let mut out = [0u8; 32];
    for (i, word) in h.iter().enumerate() {
        out[i * 4..i * 4 + 4].copy_from_slice(&word.to_be_bytes());
    }
    hex::encode(out)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Write;
    use zip::write::SimpleFileOptions;
    use zip::ZipWriter;

    fn temp_cores_dir(label: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!(
            "ue_core_manager_test_{}_{}_{}",
            label,
            std::process::id(),
            STAGING_COUNTER.fetch_add(1, Ordering::Relaxed)
        ));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    fn build_valid_pe64_libretro_dll(extra_exports: &[&str], tag: &[u8]) -> Vec<u8> {
        let mut symbols: Vec<&str> = REQUIRED_LIBRETRO_EXPORTS.to_vec();
        symbols.extend_from_slice(extra_exports);

        let pe_offset: usize = 0x80;
        let opt_size: usize = 240; // Standard PE32+ Optional Header with 16 data directories
        let sections_offset = pe_offset + 4 + 20 + opt_size;
        let raw_ptr: usize = 0x400;
        let va: u32 = 0x1000;

        // Build .edata section contents
        let num_names = symbols.len() as u32;
        let export_dir_size: usize = 40;
        let names_table_off = export_dir_size;
        let mut strings_off = names_table_off + (symbols.len() * 4);
        let mut name_rvas = Vec::with_capacity(symbols.len());
        let mut string_blob = Vec::new();
        for sym in &symbols {
            name_rvas.push(va + strings_off as u32);
            string_blob.extend_from_slice(sym.as_bytes());
            string_blob.push(0);
            strings_off += sym.len() + 1;
        }
        string_blob.extend_from_slice(tag);

        let mut edata = vec![0u8; export_dir_size + symbols.len() * 4];
        // NumberOfNames at +24
        edata[24..28].copy_from_slice(&num_names.to_le_bytes());
        // AddressOfNames at +32
        edata[32..36].copy_from_slice(&(va + names_table_off as u32).to_le_bytes());
        for (i, rva) in name_rvas.iter().enumerate() {
            let off = names_table_off + i * 4;
            edata[off..off + 4].copy_from_slice(&rva.to_le_bytes());
        }
        edata.extend_from_slice(&string_blob);

        let raw_size = edata.len().div_ceil(0x200) * 0x200;
        let mut buf = vec![0u8; raw_ptr + raw_size];

        // DOS header
        buf[0..2].copy_from_slice(b"MZ");
        buf[0x3C..0x40].copy_from_slice(&(pe_offset as u32).to_le_bytes());

        // PE signature + COFF header
        buf[pe_offset..pe_offset + 4].copy_from_slice(b"PE\0\0");
        let coff = pe_offset + 4;
        buf[coff..coff + 2].copy_from_slice(&0x8664u16.to_le_bytes()); // AMD64
        buf[coff + 2..coff + 4].copy_from_slice(&1u16.to_le_bytes()); // 1 section
        buf[coff + 16..coff + 18].copy_from_slice(&(opt_size as u16).to_le_bytes());
        buf[coff + 18..coff + 20].copy_from_slice(&0x2002u16.to_le_bytes()); // EXECUTABLE | DLL

        // Optional header (PE32+)
        let opt = coff + 20;
        buf[opt..opt + 2].copy_from_slice(&0x020Bu16.to_le_bytes());
        buf[opt + 108..opt + 112].copy_from_slice(&16u32.to_le_bytes());
        buf[opt + 112..opt + 116].copy_from_slice(&va.to_le_bytes()); // Export RVA
        buf[opt + 116..opt + 120].copy_from_slice(&(edata.len() as u32).to_le_bytes());

        // Section header (.edata)
        buf[sections_offset..sections_offset + 6].copy_from_slice(b".edata");
        buf[sections_offset + 8..sections_offset + 12]
            .copy_from_slice(&(edata.len() as u32).to_le_bytes());
        buf[sections_offset + 12..sections_offset + 16].copy_from_slice(&va.to_le_bytes());
        buf[sections_offset + 16..sections_offset + 20]
            .copy_from_slice(&(raw_size as u32).to_le_bytes());
        buf[sections_offset + 20..sections_offset + 24]
            .copy_from_slice(&(raw_ptr as u32).to_le_bytes());

        buf[raw_ptr..raw_ptr + edata.len()].copy_from_slice(&edata);
        buf
    }

    fn build_zip(entries: &[(&str, &[u8], Option<u32>)]) -> Vec<u8> {
        let mut cursor = Cursor::new(Vec::new());
        {
            let mut zip = ZipWriter::new(&mut cursor);
            for (name, data, unix_mode) in entries {
                let mut opts = SimpleFileOptions::default();
                if let Some(mode) = unix_mode {
                    opts = opts.unix_permissions(*mode);
                }
                zip.start_file(*name, opts).unwrap();
                zip.write_all(data).unwrap();
            }
            zip.finish().unwrap();
        }
        cursor.into_inner()
    }

    fn sample_manifest(id: &str, sha256: Option<&str>) -> CoreManifest {
        let mut sha_map = HashMap::new();
        if let Some(hash) = sha256 {
            sha_map.insert(current_platform_key().to_string(), hash.to_string());
        }
        CoreManifest {
            id: id.to_string(),
            name: id.to_string(),
            system: "Test".to_string(),
            backend: "libretro".to_string(),
            extensions: vec!["rom".to_string()],
            requires_bios: false,
            downloads: HashMap::new(),
            sha256: sha_map,
        }
    }

    #[test]
    fn sha256_matches_nist_vectors() {
        assert_eq!(
            sha256_hex(b""),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        );
        assert_eq!(
            sha256_hex(b"abc"),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        );
    }

    #[test]
    fn rejects_tampered_zip_on_sha256_mismatch() {
        let dir = temp_cores_dir("sha256_mismatch");
        let mgr = CoreManager::new(dir.clone());
        let dll = build_valid_pe64_libretro_dll(&[], b"v1");
        let zip_bytes = build_zip(&[("fceumm_libretro.dll", &dll, None)]);
        let manifest = sample_manifest(
            "fceumm",
            Some("0000000000000000000000000000000000000000000000000000000000000000"),
        );

        let err = mgr
            .install_core_from_bytes(&manifest, current_platform_key(), &zip_bytes)
            .unwrap_err();
        assert!(matches!(err, CoreManagerError::IntegrityCheckFailed { .. }));
        assert!(!mgr.core_binary_path("fceumm").exists());
        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn skips_helper_dll_and_extracts_exact_core_dll_or_alias() {
        let dir = temp_cores_dir("helper_before_core");
        let mgr = CoreManager::new(dir.clone());
        let helper_dll = b"not even a valid pe helper dll";
        let core_dll = build_valid_pe64_libretro_dll(&[], b"cemu_core_payload");
        let core_filename = expected_core_filenames("ue_wiiu")[0].clone();
        let zip_entry = format!("subdir/{core_filename}");
        let zip_bytes = build_zip(&[
            ("libgcc_s_seh-1.dll", helper_dll, None),
            (&zip_entry, &core_dll, None),
        ]);
        let hash = sha256_hex(&zip_bytes);
        let manifest = sample_manifest("ue_wiiu", Some(&hash));

        let installed = mgr
            .install_core_from_bytes(&manifest, current_platform_key(), &zip_bytes)
            .expect("should extract cemu_libretro.dll and ignore helper DLL");
        assert_eq!(installed, mgr.core_binary_path("ue_wiiu"));
        let installed_bytes = fs::read(&installed).unwrap();
        assert_eq!(installed_bytes, core_dll);
        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn rejects_path_traversal_absolute_paths_and_symlinks() {
        let dir = temp_cores_dir("security_reject");
        let mgr = CoreManager::new(dir.clone());
        let dll = build_valid_pe64_libretro_dll(&[], b"v1");
        let manifest = sample_manifest("snes9x", None);

        // Path traversal
        let traversal_zip = build_zip(&[("../snes9x_libretro.dll", &dll, None)]);
        let err = mgr
            .install_core_from_bytes(&manifest, current_platform_key(), &traversal_zip)
            .unwrap_err();
        assert!(matches!(err, CoreManagerError::SecurityViolation(_)));

        // Absolute path
        let abs_zip = build_zip(&[("/snes9x_libretro.dll", &dll, None)]);
        let err = mgr
            .install_core_from_bytes(&manifest, current_platform_key(), &abs_zip)
            .unwrap_err();
        assert!(matches!(err, CoreManagerError::SecurityViolation(_)));

        // Symlink
        let mut symlink_cursor = Cursor::new(Vec::new());
        {
            let mut z = ZipWriter::new(&mut symlink_cursor);
            z.add_symlink(
                "snes9x_libretro.dll",
                "target.dll",
                SimpleFileOptions::default(),
            )
            .unwrap();
            z.finish().unwrap();
        }
        let symlink_zip = symlink_cursor.into_inner();
        let err = mgr
            .install_core_from_bytes(&manifest, current_platform_key(), &symlink_zip)
            .unwrap_err();
        assert!(matches!(err, CoreManagerError::SecurityViolation(_)));

        // Excessive entry count
        let small_limits = InstallLimits {
            max_entry_count: 1,
            ..InstallLimits::default()
        };
        let multi_zip = build_zip(&[
            ("readme.txt", b"hi", None),
            ("snes9x_libretro.dll", &dll, None),
        ]);
        let err = mgr
            .install_core_from_bytes_with_limits(
                &manifest,
                current_platform_key(),
                &multi_zip,
                small_limits,
            )
            .unwrap_err();
        assert!(matches!(err, CoreManagerError::SecurityViolation(_)));

        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn rollback_preserves_previous_version_on_validation_failure() {
        let dir = temp_cores_dir("rollback_preserve");
        let mgr = CoreManager::new(dir.clone());
        let mgba_filename = expected_core_filenames("mgba")[0].clone();
        let v1_dll = build_valid_pe64_libretro_dll(&[], b"version_1_good");
        let v1_zip = build_zip(&[(&mgba_filename, &v1_dll, None)]);
        let manifest = sample_manifest("mgba", None);

        let installed = mgr
            .install_core_from_bytes(&manifest, current_platform_key(), &v1_zip)
            .unwrap();
        assert_eq!(fs::read(&installed).unwrap(), v1_dll);

        // Attempt to update with an invalid binary (too short / missing PE header)
        let bad_zip = build_zip(&[(&mgba_filename, b"bad", None)]);
        let err = mgr
            .install_core_from_bytes(&manifest, current_platform_key(), &bad_zip)
            .unwrap_err();
        assert!(matches!(err, CoreManagerError::InvalidBinary(_)));

        // Previous good version must remain intact
        assert_eq!(fs::read(&installed).unwrap(), v1_dll);

        // No leftover staging directories
        let leftover_staging = fs::read_dir(&dir)
            .unwrap()
            .filter_map(Result::ok)
            .any(|e| e.file_name().to_string_lossy().starts_with(".staging_"));
        assert!(!leftover_staging);

        let _ = fs::remove_dir_all(dir);
    }

    #[test]
    fn catalogs_are_in_sync_and_contain_required_switch_and_aliases() {
        let workspace_root = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .parent()
            .unwrap()
            .parent()
            .unwrap()
            .to_path_buf();
        let root_catalog = fs::read_to_string(workspace_root.join("cores_catalog.json")).unwrap();
        let app_catalog =
            fs::read_to_string(workspace_root.join("app/assets/cores_catalog.json")).unwrap();
        assert_eq!(
            root_catalog, app_catalog,
            "cores_catalog.json e app/assets/cores_catalog.json devem permanecer sincronizados"
        );

        let parsed = CoreManager::load_catalog_from_str(&root_catalog).unwrap();
        let switch = parsed
            .cores
            .iter()
            .find(|c| c.id == "ue_switch")
            .expect("ue_switch presente no catálogo");
        for ext in ["nsp", "xci", "nca", "nro"] {
            assert!(
                switch.extensions.iter().any(|e| e == ext),
                "ue_switch deve incluir extensão '{ext}'"
            );
        }

        let ext = if cfg!(target_os = "windows") {
            "dll"
        } else if cfg!(target_os = "macos") {
            "dylib"
        } else {
            "so"
        };
        assert_eq!(expected_core_filenames("ue_wiiu")[0], format!("cemu_libretro.{ext}"));
        assert_eq!(expected_core_filenames("ue_vita")[0], format!("vita3k_libretro.{ext}"));
        assert_eq!(expected_core_filenames("ue_ps3")[0], format!("rpcs3_libretro.{ext}"));
    }
}
