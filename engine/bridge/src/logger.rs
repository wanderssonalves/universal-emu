//! Logger em memória com ring buffer de 500 linhas e rotação opcional de arquivo em 2 MB.

use std::collections::VecDeque;
use std::fs::{self, OpenOptions};
use std::io::Write;
use std::path::{Path, PathBuf};
use std::sync::{Mutex, OnceLock};
use std::time::{SystemTime, UNIX_EPOCH};

pub const MAX_RING_LINES: usize = 500;
pub const MAX_LOG_FILE_BYTES: u64 = 2 * 1024 * 1024;

pub const LOG_LEVEL_DEBUG: i32 = 0;
pub const LOG_LEVEL_INFO: i32 = 1;
pub const LOG_LEVEL_WARN: i32 = 2;
pub const LOG_LEVEL_ERROR: i32 = 3;

fn level_label(level: i32) -> &'static str {
    match level {
        ..=0 => "DEBUG",
        1 => "INFO",
        2 => "WARN",
        _ => "ERROR",
    }
}

fn format_timestamp() -> String {
    let dur = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default();
    format!("{}.{:03}", dur.as_secs(), dur.subsec_millis())
}

fn prev_log_path(path: &Path) -> PathBuf {
    let mut os = path.as_os_str().to_os_string();
    os.push(".prev");
    PathBuf::from(os)
}

pub struct LogStore {
    ring: VecDeque<String>,
    max_lines: usize,
    log_path: Option<PathBuf>,
    max_file_bytes: u64,
}

impl LogStore {
    pub fn new(max_lines: usize, max_file_bytes: u64) -> Self {
        Self {
            ring: VecDeque::with_capacity(max_lines),
            max_lines: max_lines.max(1),
            log_path: None,
            max_file_bytes: max_file_bytes.max(1),
        }
    }

    pub fn set_data_root(&mut self, data_root: &Path) {
        let log_dir = data_root.join("logs");
        if fs::create_dir_all(&log_dir).is_ok() {
            self.log_path = Some(log_dir.join("universal_emu.log"));
        }
    }

    pub fn set_log_path(&mut self, path: PathBuf) {
        if let Some(parent) = path.parent() {
            let _ = fs::create_dir_all(parent);
        }
        self.log_path = Some(path);
    }

    pub fn log_path(&self) -> Option<&Path> {
        self.log_path.as_deref()
    }

    pub fn push(&mut self, level: i32, msg: &str) {
        let sanitized = msg.replace(['\r', '\n'], " ");
        let trimmed = sanitized.trim();
        let entry = format!("[{}] [{}] {}", format_timestamp(), level_label(level), trimmed);

        if self.ring.len() >= self.max_lines {
            self.ring.pop_front();
        }
        self.ring.push_back(entry.clone());

        if let Some(path) = self.log_path.as_deref() {
            self.append_to_file(path, &entry);
        }
    }

    fn append_to_file(&self, path: &Path, entry: &str) {
        let line_bytes = (entry.len() + 1) as u64;
        let current_size = fs::metadata(path).map(|m| m.len()).unwrap_or(0);
        if current_size > 0 && current_size.saturating_add(line_bytes) > self.max_file_bytes {
            let prev = prev_log_path(path);
            let _ = fs::remove_file(&prev);
            let _ = fs::rename(path, &prev);
        }

        if let Some(parent) = path.parent() {
            let _ = fs::create_dir_all(parent);
        }
        if let Ok(mut file) = OpenOptions::new().create(true).append(true).open(path) {
            let _ = writeln!(file, "{entry}");
        }
    }

    pub fn recent_lines(&self) -> Vec<String> {
        self.ring.iter().cloned().collect()
    }

    pub fn recent_text(&self) -> String {
        let mut out = String::new();
        for (i, line) in self.ring.iter().enumerate() {
            if i > 0 {
                out.push('\n');
            }
            out.push_str(line);
        }
        out
    }

    pub fn len(&self) -> usize {
        self.ring.len()
    }

    pub fn is_empty(&self) -> bool {
        self.ring.is_empty()
    }
}

static GLOBAL_LOGGER: OnceLock<Mutex<LogStore>> = OnceLock::new();

fn global_logger() -> &'static Mutex<LogStore> {
    GLOBAL_LOGGER.get_or_init(|| Mutex::new(LogStore::new(MAX_RING_LINES, MAX_LOG_FILE_BYTES)))
}

/// Configura o diretório raiz de dados (`<data_root>/logs/universal_emu.log`) para persistência rotativa.
pub fn init_log_dir(data_root: &Path) {
    let mut guard = global_logger()
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    guard.set_data_root(data_root);
}

/// Configura o diretório de log apenas se ainda não houver um caminho configurado.
pub fn ensure_log_dir_from_system_dir(system_dir: &Path) {
    let mut guard = global_logger()
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    if guard.log_path().is_some() {
        return;
    }
    if let Some(parent) = system_dir.parent() {
        if !parent.as_os_str().is_empty() {
            guard.set_data_root(parent);
        }
    }
}

/// Registra uma mensagem no ring buffer de 500 linhas e no arquivo rotativo (se configurado).
pub fn log_message(level: i32, msg: &str) {
    let mut guard = global_logger()
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    guard.push(level, msg);
}

/// Retorna as linhas recentes do ring buffer concatenadas por `\n`.
pub fn get_recent_logs() -> String {
    let guard = global_logger()
        .lock()
        .unwrap_or_else(|poisoned| poisoned.into_inner());
    guard.recent_text()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn test_temp_dir(name: &str) -> PathBuf {
        let nanos = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        std::env::temp_dir().join(format!("ue_logger_{name}_{nanos}"))
    }

    #[test]
    fn ring_buffer_caps_at_500_lines_and_keeps_newest() {
        let mut store = LogStore::new(MAX_RING_LINES, MAX_LOG_FILE_BYTES);
        for i in 0..650 {
            store.push(LOG_LEVEL_INFO, &format!("event-{i}"));
        }
        assert_eq!(store.len(), 500);
        let lines = store.recent_lines();
        assert_eq!(lines.len(), 500);
        assert!(lines.first().unwrap().ends_with("event-150"));
        assert!(lines.last().unwrap().ends_with("event-649"));
    }

    #[test]
    fn rotating_file_moves_to_prev_at_2mb_threshold() {
        let root = test_temp_dir("rotate_2mb");
        let mut store = LogStore::new(MAX_RING_LINES, MAX_LOG_FILE_BYTES);
        store.set_data_root(&root);

        let log_file = root.join("logs").join("universal_emu.log");
        let prev_file = root.join("logs").join("universal_emu.log.prev");
        assert_eq!(store.log_path(), Some(log_file.as_path()));

        // Preenche o arquivo atual até quase 2 MB para acionar a rotação com uma única escrita.
        let payload = "A".repeat(4096);
        for _ in 0..512 {
            store.push(LOG_LEVEL_INFO, &payload);
        }
        // 512 * (~4120 bytes) > 2 MB -> deve ter rotacionado para .prev
        assert!(prev_file.is_file(), "arquivo .prev deve existir após ultrapassar 2 MB");
        assert!(log_file.is_file(), "novo universal_emu.log deve existir após rotação");
        let prev_size = fs::metadata(&prev_file).unwrap().len();
        let cur_size = fs::metadata(&log_file).unwrap().len();
        assert!(prev_size <= MAX_LOG_FILE_BYTES);
        assert!(prev_size > 1_500_000);
        assert!(cur_size > 0 && cur_size < MAX_LOG_FILE_BYTES);

        let _ = fs::remove_dir_all(&root);
    }
}
