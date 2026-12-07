pub mod covers;
pub mod db;
pub mod hasher;
pub mod scanner;

use serde::{Deserialize, Serialize};
use std::path::{Path, PathBuf};
use thiserror::Error;

#[derive(Debug, Error)]
pub enum LibraryError {
    #[error("Erro ao ler diretório de ROMs: {0}")]
    Io(#[from] std::io::Error),
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct GameEntry {
    pub id: String,
    pub title: String,
    pub system: String,
    pub core_id: String,
    pub rom_path: PathBuf,
    pub crc32: Option<String>,
    pub sha1: Option<String>,
    pub cover_url: Option<String>,
}

/// Compatibilidade direta: retorna a lista plana de caminhos encontrados.
pub fn scan_directory(
    dir: &Path,
    allowed_extensions: &[String],
) -> Result<Vec<PathBuf>, LibraryError> {
    let grouped = scanner::scan_and_group(dir, allowed_extensions)?;
    Ok(grouped
        .into_iter()
        .flat_map(|g| g.discs.into_iter().map(|d| d.path))
        .collect())
}
