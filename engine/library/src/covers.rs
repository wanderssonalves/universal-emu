use std::fs;
use std::io;
use std::path::PathBuf;
use thiserror::Error;

const LIBRETRO_THUMBNAILS_BASE: &str = "https://thumbnails.libretro.com";

#[derive(Debug, Error)]
pub enum CoverError {
    #[error("Erro de I/O ao manipular cache de capas: {0}")]
    Io(#[from] io::Error),
    #[error("Erro HTTP ao baixar capa: {0}")]
    Http(#[from] reqwest::Error),
    #[error("Capa não encontrada para '{0}'")]
    NotFound(String),
}

/// Normaliza o título do jogo segundo a convenção do `libretro-thumbnails`:
/// substitui `&`, `*`, `/`, `:`, `<`, `>`, `?`, `\`, `|` por `_`.
pub fn normalize_thumbnail_name(title: &str) -> String {
    title
        .chars()
        .map(|c| match c {
            '&' | '*' | '/' | ':' | '<' | '>' | '?' | '\\' | '|' => '_',
            _ => c,
        })
        .collect()
}

/// Mapeia o nome amigável do sistema para o nome oficial do diretório no `libretro-thumbnails`.
pub fn libretro_system_name(system: &str) -> &str {
    match system {
        "NES" | "Nintendo Entertainment System" => "Nintendo - Nintendo Entertainment System",
        "SNES" | "Super Nintendo" => "Nintendo - Super Nintendo Entertainment System",
        "GBA" | "Game Boy Advance" => "Nintendo - Game Boy Advance",
        "GBC" | "Game Boy Color" => "Nintendo - Game Boy Color",
        "GB" | "Game Boy" => "Nintendo - Game Boy",
        "Mega Drive" | "Genesis" | "Sega Genesis" => "Sega - Mega Drive - Genesis",
        "PS1" | "PlayStation" => "Sony - PlayStation",
        "N64" | "Nintendo 64" => "Nintendo - Nintendo 64",
        "PSP" | "PlayStation Portable" => "Sony - PlayStation Portable",
        other => other,
    }
}

fn percent_encode_segment(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    for byte in input.bytes() {
        match byte {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' => {
                out.push(byte as char);
            }
            _ => {
                out.push_str(&format!("%{:02X}", byte));
            }
        }
    }
    out
}

/// Monta a URL oficial de boxart no repositório `libretro-thumbnails`.
pub fn build_cover_url(system: &str, title: &str) -> String {
    let repo_system = libretro_system_name(system);
    let normalized = normalize_thumbnail_name(title);
    format!(
        "{}/{}/Named_Boxarts/{}.png",
        LIBRETRO_THUMBNAILS_BASE,
        percent_encode_segment(repo_system),
        percent_encode_segment(&normalized),
    )
}

/// Gerencia o cache local de capas em `<cache_root>/{system}/{crc32}.png`.
pub struct CoverCache {
    cache_root: PathBuf,
}

impl CoverCache {
    pub fn new(cache_root: PathBuf) -> Self {
        Self { cache_root }
    }

    pub fn cover_path(&self, system: &str, crc32: &str) -> PathBuf {
        let safe_system = normalize_thumbnail_name(system);
        let safe_crc = normalize_thumbnail_name(crc32);
        self.cache_root
            .join(safe_system)
            .join(format!("{safe_crc}.png"))
    }

    pub fn get_cached(&self, system: &str, crc32: &str) -> Option<PathBuf> {
        let path = self.cover_path(system, crc32);
        if path.is_file() {
            Some(path)
        } else {
            None
        }
    }

    /// Retorna o caminho da capa em cache local ou baixa sob demanda do `libretro-thumbnails`,
    /// testando variações de região No-Intro (`(USA)`, `(USA, Europe)`, `(Europe)`, `(World)`, `(Japan)`).
    pub fn fetch_or_cached(
        &self,
        system: &str,
        title: &str,
        crc32: &str,
    ) -> Result<PathBuf, CoverError> {
        if let Some(existing) = self.get_cached(system, crc32) {
            return Ok(existing);
        }

        let cleaned = strip_tags(title);
        let mut candidates = vec![title.trim().to_string()];
        if !cleaned.is_empty() && cleaned != title.trim() {
            candidates.push(cleaned.clone());
        }
        let base = if cleaned.is_empty() {
            title.trim()
        } else {
            cleaned.as_str()
        };
        for suffix in ["(USA)", "(USA, Europe)", "(Europe)", "(World)", "(Japan)"] {
            let cand = format!("{base} {suffix}");
            if !candidates.contains(&cand) {
                candidates.push(cand);
            }
        }

        let client = reqwest::blocking::Client::builder()
            .timeout(std::time::Duration::from_secs(6))
            .build()?;

        for cand in candidates {
            let url = build_cover_url(system, &cand);
            let Ok(response) = client.get(&url).send() else {
                continue;
            };
            if response.status().is_success() {
                if let Ok(bytes) = response.bytes() {
                    if !bytes.is_empty() {
                        let target = self.cover_path(system, crc32);
                        if let Some(parent) = target.parent() {
                            fs::create_dir_all(parent)?;
                        }
                        fs::write(&target, &bytes)?;
                        return Ok(target);
                    }
                }
            }
        }

        Err(CoverError::NotFound(title.to_string()))
    }
}

fn strip_tags(title: &str) -> String {
    let mut out = String::with_capacity(title.len());
    let mut depth_paren = 0usize;
    let mut depth_brack = 0usize;
    for ch in title.chars() {
        match ch {
            '(' => depth_paren += 1,
            ')' => depth_paren = depth_paren.saturating_sub(1),
            '[' => depth_brack += 1,
            ']' => depth_brack = depth_brack.saturating_sub(1),
            _ if depth_paren == 0 && depth_brack == 0 => out.push(ch),
            _ => {}
        }
    }
    out.split_whitespace().collect::<Vec<_>>().join(" ")
}
