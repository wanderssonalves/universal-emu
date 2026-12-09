use std::fs;
use std::io;
use std::path::PathBuf;
use thiserror::Error;

const LIBRETRO_THUMBNAILS_RAW: &str = "https://raw.githubusercontent.com/libretro-thumbnails";
const LIBRETRO_THUMBNAILS_API: &str = "https://api.github.com/repos/libretro-thumbnails";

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

/// Mapeia o nome amigável do sistema para o nome do repositório oficial no GitHub `libretro-thumbnails`.
pub fn libretro_repo_name(system: &str) -> &str {
    match system {
        "NES" | "Nintendo Entertainment System" => "Nintendo_-_Nintendo_Entertainment_System",
        "SNES" | "Super Nintendo" => "Nintendo_-_Super_Nintendo_Entertainment_System",
        "GBA" | "Game Boy Advance" => "Nintendo_-_Game_Boy_Advance",
        "GBC" | "Game Boy Color" | "Game Boy / Color" => "Nintendo_-_Game_Boy_Color",
        "GB" | "Game Boy" => "Nintendo_-_Game_Boy",
        "Virtual Boy" => "Nintendo_-_Virtual_Boy",
        "N64" | "Nintendo 64" => "Nintendo_-_Nintendo_64",
        "NDS" | "Nintendo DS" => "Nintendo_-_Nintendo_DS",
        "3DS" | "Nintendo 3DS" => "Nintendo_-_Nintendo_3DS",
        "GameCube / Wii" | "GameCube" => "Nintendo_-_GameCube",
        "Wii U" => "Nintendo_-_Wii_U",
        "Nintendo Switch" => "Nintendo_-_Nintendo_Switch",
        "Mega Drive" | "Mega Drive / Master System" | "Mega Drive / Master System / Sega CD" | "Genesis" | "Sega Genesis" => "Sega_-_Mega_Drive_-_Genesis",
        "Sega 32X" => "Sega_-_32X",
        "Sega Saturn" => "Sega_-_Saturn",
        "Sega Dreamcast" => "Sega_-_Dreamcast",
        "PS1" | "PlayStation" | "PlayStation 1" => "Sony_-_PlayStation",
        "PS2" | "PlayStation 2" => "Sony_-_PlayStation_2",
        "PSP" | "PlayStation Portable" | "PlayStation Portable (PSP)" => "Sony_-_PlayStation_Portable",
        "PS3" | "PlayStation 3" => "Sony_-_PlayStation_3",
        "PS Vita" | "PlayStation Vita" => "Sony_-_PlayStation_Vita",
        "Atari 2600" => "Atari_-_2600",
        "Atari 7800" => "Atari_-_7800",
        "Atari Lynx" => "Atari_-_Lynx",
        "PC Engine / TurboGrafx-16" => "NEC_-_PC_Engine_-_TurboGrafx_16",
        "Neo Geo Pocket / Color" => "SNK_-_Neo_Geo_Pocket_Color",
        "WonderSwan / Color" => "Bandai_-_WonderSwan_Color",
        "Arcade / Neo Geo" => "FBNeo_-_Arcade_Games",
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

/// Monta a URL oficial de boxart no repositório GitHub `libretro-thumbnails`.
pub fn build_cover_url(system: &str, title: &str) -> String {
    let repo = libretro_repo_name(system);
    let normalized = normalize_thumbnail_name(title);
    format!(
        "{}/{}/master/Named_Boxarts/{}.png",
        LIBRETRO_THUMBNAILS_RAW,
        repo,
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

    /// Retorna o caminho da capa em cache local ou baixa sob demanda do `libretro-thumbnails` (GitHub),
    /// testando variações de região e busca fuzzy em índice cacheado por console.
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
            .user_agent("UniversalEmu/1.0")
            .timeout(std::time::Duration::from_secs(10))
            .build()?;

        // Nintendo Switch: consultar catálogo público Nintendo Europe primeiro (libretro-thumbnails não possui Switch)
        if system.eq_ignore_ascii_case("Nintendo Switch") {
            if let Some(path) = self.fetch_switch_nintendo_cover(&client, system, base, crc32) {
                return Ok(path);
            }
        }

        for cand in candidates {
            let url = build_cover_url(system, &cand);
            let Ok(response) = client.get(&url).send() else {
                continue;
            };
            if response.status().is_success() {
                if let Ok(bytes) = response.bytes() {
                    if !bytes.is_empty() {
                        return self.save_cover(system, crc32, &bytes);
                    }
                }
            }
        }

        // Camada 2: busca fuzzy usando índice cacheado da árvore Named_Boxarts do GitHub
        if let Some(matched_name) = self.fuzzy_find_cover_name(&client, system, base) {
            let repo = libretro_repo_name(system);
            let url = format!(
                "{}/{}/master/Named_Boxarts/{}",
                LIBRETRO_THUMBNAILS_RAW,
                repo,
                percent_encode_segment(&matched_name),
            );
            if let Ok(response) = client.get(&url).send() {
                if response.status().is_success() {
                    if let Ok(bytes) = response.bytes() {
                        if !bytes.is_empty() {
                            return self.save_cover(system, crc32, &bytes);
                        }
                    }
                }
            }
        }

        Err(CoverError::NotFound(title.to_string()))
    }

    fn fetch_switch_nintendo_cover(
        &self,
        client: &reqwest::blocking::Client,
        system: &str,
        base_title: &str,
        crc32: &str,
    ) -> Option<PathBuf> {
        let query = percent_encode_segment(base_title);
        let search_url = format!(
            "https://searching.nintendo-europe.com/en/select?q={query}&fq=type:GAME&rows=6&wt=json"
        );
        let resp = client.get(&search_url).send().ok()?;
        if !resp.status().is_success() {
            return None;
        }
        let json: serde_json::Value = serde_json::from_str(&resp.text().ok()?).ok()?;
        let docs = json.get("response")?.get("docs")?.as_array()?;

        let mut best_url: Option<String> = None;
        for doc in docs {
            let is_switch = doc
                .get("system_names_txt")
                .and_then(|v| v.as_array())
                .map(|arr| {
                    arr.iter()
                        .any(|s| s.as_str().unwrap_or("").contains("Switch"))
                })
                .unwrap_or(false);
            let img = doc
                .get("image_url")
                .or_else(|| doc.get("image_url_sq_s"))
                .and_then(|v| v.as_str())
                .filter(|s| !s.is_empty());
            if let Some(u) = img {
                if is_switch || u.contains("nintendo_switch") {
                    best_url = Some(u.to_string());
                    break;
                }
                if best_url.is_none() {
                    best_url = Some(u.to_string());
                }
            }
        }

        let img_url = best_url?;
        let img_resp = client.get(&img_url).send().ok()?;
        if !img_resp.status().is_success() {
            return None;
        }
        let bytes = img_resp.bytes().ok()?;
        if bytes.is_empty() {
            return None;
        }
        self.save_cover(system, crc32, &bytes).ok()
    }

    fn save_cover(&self, system: &str, crc32: &str, bytes: &[u8]) -> Result<PathBuf, CoverError> {
        let target = self.cover_path(system, crc32);
        if let Some(parent) = target.parent() {
            fs::create_dir_all(parent)?;
        }
        fs::write(&target, bytes)?;
        Ok(target)
    }

    fn load_or_fetch_boxart_index(
        &self,
        client: &reqwest::blocking::Client,
        system: &str,
    ) -> Option<Vec<String>> {
        let repo = libretro_repo_name(system);
        let index_path = self.cache_root.join(format!("{repo}_index.txt"));
        if index_path.is_file() {
            if let Ok(raw) = fs::read_to_string(&index_path) {
                let lines: Vec<String> = raw
                    .lines()
                    .map(|l| l.trim().to_string())
                    .filter(|l| !l.is_empty())
                    .collect();
                if !lines.is_empty() {
                    return Some(lines);
                }
            }
        }

        let api_url = format!("{LIBRETRO_THUMBNAILS_API}/{repo}/git/trees/master?recursive=1");
        let resp = client.get(&api_url).send().ok()?;
        if !resp.status().is_success() {
            return None;
        }
        let raw_text = resp.text().ok()?;
        let val: serde_json::Value = serde_json::from_str(&raw_text).ok()?;
        let tree = val.get("tree")?.as_array()?;
        let mut names = Vec::new();
        for item in tree {
            if let Some(path) = item.get("path").and_then(|p| p.as_str()) {
                if let Some(name) = path.strip_prefix("Named_Boxarts/") {
                    if name.ends_with(".png") {
                        names.push(name.to_string());
                    }
                }
            }
        }
        if !names.is_empty() {
            let _ = fs::create_dir_all(&self.cache_root);
            let _ = fs::write(&index_path, names.join("\n"));
            Some(names)
        } else {
            None
        }
    }

    fn fuzzy_find_cover_name(
        &self,
        client: &reqwest::blocking::Client,
        system: &str,
        query_title: &str,
    ) -> Option<String> {
        let query_tokens = expand_abbreviations(tokenize(query_title));
        if query_tokens.is_empty() {
            return None;
        }
        let names = self.load_or_fetch_boxart_index(client, system)?;

        let mut best_name: Option<String> = None;
        let mut best_score: i32 = i32::MIN;

        for name in names {
            let cand_tokens = tokenize(&name);
            if cand_tokens.is_empty() {
                continue;
            }
            let mut matches = 0i32;
            for qt in &query_tokens {
                if cand_tokens.iter().any(|ct| {
                    ct == qt || (ct.len() >= 4 && qt.len() >= 4 && ct.starts_with(qt.as_str()))
                }) {
                    matches += 1;
                }
            }
            if matches == 0 {
                continue;
            }
            let all_matched = matches as usize == query_tokens.len();
            if !all_matched && (matches as usize) * 2 < query_tokens.len() {
                continue;
            }
            let usa_bonus = if name.contains("(USA") { 5 } else { 0 };
            let exact_bonus = if all_matched { 100 } else { 0 };
            let extra_penalty = (cand_tokens.len() as i32 - matches).max(0);
            let score = exact_bonus + matches * 20 + usa_bonus - extra_penalty;
            if score > best_score {
                best_score = score;
                best_name = Some(name);
            }
        }

        best_name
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

fn tokenize(s: &str) -> Vec<String> {
    s.to_lowercase()
        .split(|c: char| !c.is_alphanumeric())
        .filter(|t| {
            t.len() >= 2
                && *t != "png"
                && *t != "usa"
                && *t != "europe"
                && *t != "japan"
                && *t != "version"
        })
        .map(String::from)
        .collect()
}

fn expand_abbreviations(tokens: Vec<String>) -> Vec<String> {
    tokens
        .into_iter()
        .map(|t| match t.as_str() {
            "pk" | "pkm" | "pkmn" => "pokemon".to_string(),
            "emr" | "emer" => "emerald".to_string(),
            "fr" => "firered".to_string(),
            "lg" => "leafgreen".to_string(),
            "rs" => "ruby".to_string(),
            "smw" => "super mario world".to_string(),
            "smb" => "super mario bros".to_string(),
            _ => t,
        })
        .collect()
}
