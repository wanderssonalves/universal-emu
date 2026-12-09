pub mod bios;

use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::fs::{self, File};
use std::io::{self, Cursor};
use std::path::PathBuf;
use thiserror::Error;
use zip::ZipArchive;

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
        #[cfg(target_os = "windows")]
        let ext = "dll";
        #[cfg(target_os = "macos")]
        let ext = "dylib";
        #[cfg(not(any(target_os = "windows", target_os = "macos")))]
        let ext = "so";

        let stem = match core_id {
            "ue_ps3" => "rpcs3",
            "ue_vita" => "vita3k",
            "ue_wiiu" => "cemu",
            other => other,
        };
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

    /// Baixa o arquivo `.zip` do core via HTTPS (rustls) e extrai o binário `.dll`/`.so`.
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

        fs::create_dir_all(&self.cores_dir)?;

        let bytes = reqwest::blocking::get(url)?.error_for_status()?.bytes()?;
        let mut archive = ZipArchive::new(Cursor::new(bytes))?;
        let target_path = self.core_binary_path(core_id);

        for i in 0..archive.len() {
            let mut file = archive.by_index(i)?;
            let name = file.name().to_lowercase();
            if name.ends_with(".dll") || name.ends_with(".so") || name.ends_with(".dylib") {
                let mut out = File::create(&target_path)?;
                io::copy(&mut file, &mut out)?;
                return Ok(target_path);
            }
        }

        Err(CoreManagerError::NotFound(format!(
            "Binário do core '{core_id}' não encontrado dentro do ZIP"
        )))
    }

    pub fn remove_core(&self, core_id: &str) -> Result<(), CoreManagerError> {
        let path = self.core_binary_path(core_id);
        if path.exists() {
            fs::remove_file(path)?;
        }
        Ok(())
    }
}
