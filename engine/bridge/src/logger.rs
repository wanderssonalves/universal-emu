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

const REDACTED: &str = "[REDACTED]";

const SENSITIVE_KEYS: &[&str] = &[
    "access_token",
    "refresh_token",
    "ratoken",
    "ra_token",
    "client_secret",
    "authorization",
    "password",
    "passwd",
    "secret",
    "token",
    "code",
];

fn is_ident_byte(b: u8) -> bool {
    b.is_ascii_alphanumeric() || b == b'_' || b == b'-'
}

fn is_value_delimiter(b: u8) -> bool {
    matches!(b, b' ' | b'\t' | b'\r' | b'\n' | b'&' | b'"' | b'\'' | b',' | b'}' | b']' | b';' | b')')
}

/// Redacts OAuth tokens, RetroAchievements tokens, `client_secret`, `Authorization` / `Bearer`
/// headers, and URL query parameters (`?code=`, `&token=`) before writing to logs.
pub fn redact_secrets(input: &str) -> String {
    let bytes = input.as_bytes();
    let lower = input.to_ascii_lowercase();
    let lbytes = lower.as_bytes();
    let len = bytes.len();
    let mut out = String::with_capacity(len);
    let mut i = 0usize;

    while i < len {
        // 1. Redact "Bearer <token>" (case-insensitive)
        if lbytes[i..].starts_with(b"bearer ")
            && (i == 0 || !is_ident_byte(bytes[i - 1]))
        {
            out.push_str(&input[i..i + 7]);
            i += 7;
            while i < len && bytes[i] == b' ' {
                out.push(' ');
                i += 1;
            }
            let start = i;
            while i < len && !is_value_delimiter(bytes[i]) {
                i += 1;
            }
            if i > start {
                out.push_str(REDACTED);
            }
            continue;
        }

        // 2. Redact sensitive key=value, "key":"value", or Header: value patterns
        let mut matched_key: Option<usize> = None;
        if i == 0 || !is_ident_byte(bytes[i - 1]) {
            for &key in SENSITIVE_KEYS {
                let klen = key.len();
                if lbytes[i..].starts_with(key.as_bytes()) {
                    let after = i + klen;
                    if after < len && !is_ident_byte(bytes[after]) {
                        matched_key = Some(klen);
                        break;
                    }
                }
            }
        }

        if let Some(klen) = matched_key {
            let mut j = i + klen;
            // Optional closing quote on JSON key
            if j < len && (bytes[j] == b'"' || bytes[j] == b'\'') {
                j += 1;
            }
            while j < len && (bytes[j] == b' ' || bytes[j] == b'\t') {
                j += 1;
            }
            if j < len && (bytes[j] == b'=' || bytes[j] == b':') {
                j += 1;
                while j < len && (bytes[j] == b' ' || bytes[j] == b'\t') {
                    j += 1;
                }
                let quoted = if j < len && (bytes[j] == b'"' || bytes[j] == b'\'') {
                    let q = bytes[j];
                    j += 1;
                    Some(q)
                } else {
                    None
                };
                // Copy key + separator (+ opening quote)
                out.push_str(&input[i..j]);
                let val_start = j;
                if let Some(q) = quoted {
                    while j < len && bytes[j] != q {
                        j += 1;
                    }
                } else if lbytes[i..i + klen] == *b"authorization" {
                    // Authorization header may be "<scheme> <credential>" (e.g., "Bearer <token>")
                    while j < len && !is_value_delimiter(bytes[j]) {
                        j += 1;
                    }
                    if j < len && bytes[j] == b' ' {
                        let after_space = j + 1;
                        if after_space < len && !matches!(bytes[after_space], b'{' | b'[' | b'"') {
                            j = after_space;
                            while j < len && !is_value_delimiter(bytes[j]) {
                                j += 1;
                            }
                        }
                    }
                } else {
                    while j < len && !is_value_delimiter(bytes[j]) {
                        j += 1;
                    }
                }
                if j > val_start {
                    out.push_str(REDACTED);
                }
                if quoted.is_some() && j < len {
                    out.push(bytes[j] as char);
                    j += 1;
                }
                i = j;
                continue;
            }
        }

        // Advance one UTF-8 char
        let ch = input[i..].chars().next().unwrap_or(' ');
        out.push(ch);
        i += ch.len_utf8();
    }

    out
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
        let sanitized = redact_secrets(&msg.replace(['\r', '\n'], " "));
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

    #[test]
    fn redacts_tokens_secrets_auth_headers_and_oauth_urls() {
        let mut store = LogStore::new(MAX_RING_LINES, MAX_LOG_FILE_BYTES);
        store.push(
            LOG_LEVEL_WARN,
            "OAuth callback http://127.0.0.1:4123/callback?code=4/0A-SECRET-CODE&state=ok \
             Authorization: Bearer ya29.super-secret-access-token \
             {\"access_token\":\"acc123\",\"refresh_token\":\"ref456\",\"raToken\":\"ra789\",\"client_secret\":\"GOCSPX-xyz\"}",
        );

        let logged = store.recent_text();
        assert!(!logged.contains("4/0A-SECRET-CODE"));
        assert!(!logged.contains("ya29.super-secret-access-token"));
        assert!(!logged.contains("acc123"));
        assert!(!logged.contains("ref456"));
        assert!(!logged.contains("ra789"));
        assert!(!logged.contains("GOCSPX-xyz"));
        assert!(logged.contains("code=[REDACTED]"));
        assert!(logged.contains("\"access_token\":\"[REDACTED]\""));
        assert!(logged.contains("\"refresh_token\":\"[REDACTED]\""));
        assert!(logged.contains("\"raToken\":\"[REDACTED]\""));
        assert!(logged.contains("\"client_secret\":\"[REDACTED]\""));
        assert!(logged.contains("state=ok"));
    }
}
