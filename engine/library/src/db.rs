//! Schema SQLite oficial e persistência local da biblioteca.

use std::fs;
use std::path::Path;

use serde::{Deserialize, Serialize};

use crate::{GameEntry, LibraryError};

/// Schema SQLite pronto para ativação com `rusqlite`.
pub const SQLITE_SCHEMA: &str = r#"
CREATE TABLE IF NOT EXISTS installed_cores (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    system TEXT NOT NULL,
    binary_path TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS games (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    system TEXT NOT NULL,
    core_id TEXT NOT NULL,
    crc32 TEXT,
    sha1 TEXT,
    cover_path TEXT
);

CREATE TABLE IF NOT EXISTS game_discs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    game_id TEXT NOT NULL REFERENCES games(id) ON DELETE CASCADE,
    disc_number INTEGER NOT NULL,
    rom_path TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS play_history (
    game_id TEXT PRIMARY KEY REFERENCES games(id) ON DELETE CASCADE,
    last_played_at INTEGER NOT NULL,
    play_seconds INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS settings (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
);
"#;

#[derive(Debug, Default, Clone, Serialize, Deserialize)]
pub struct LibraryStore {
    pub games: Vec<GameEntry>,
}

impl LibraryStore {
    pub fn load(path: &Path) -> Result<Self, LibraryError> {
        if !path.exists() {
            return Ok(Self::default());
        }
        let raw = fs::read_to_string(path)?;
        Ok(serde_json::from_str(&raw).unwrap_or_default())
    }

    pub fn save(&self, path: &Path) -> Result<(), LibraryError> {
        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent)?;
        }
        let json = serde_json::to_string_pretty(self).unwrap_or_else(|_| "{}".to_string());
        fs::write(path, json)?;
        Ok(())
    }
}
