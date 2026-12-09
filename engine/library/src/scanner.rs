//! Scanner inteligente de ROMs com filtragem estrita e agrupamento multi-disco.

use std::collections::{BTreeMap, HashSet};
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};

use crate::LibraryError;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DiscEntry {
    pub disc_number: u32,
    pub path: PathBuf,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ScannedGame {
    pub base_title: String,
    pub discs: Vec<DiscEntry>,
}

fn is_ignored_bios_or_aux(file_name_lower: &str) -> bool {
    file_name_lower.starts_with("scph")
        || file_name_lower.contains("bios")
        || file_name_lower.starts_with("ps3updat")
        || file_name_lower.starts_with("psp2updat")
        || file_name_lower.starts_with("psvupdat")
        || file_name_lower == "keys.txt"
        || file_name_lower == "prod.keys"
        || file_name_lower == "title.keys"
        || file_name_lower.ends_with(".srm")
        || file_name_lower.ends_with(".sav")
        || file_name_lower.ends_with(".state")
}

/// Extrai o título base e o número do disco se houver padrão `(Disc N)`, `(CD N)` ou `(Disk N)`.
pub fn parse_disc_info(stem: &str) -> (String, u32) {
    let lower = stem.to_lowercase();
    for tag in ["(disc ", "(cd ", "(disk "] {
        if let Some(start) = lower.find(tag) {
            let after = &stem[start + tag.len()..];
            if let Some(end) = after.find(')') {
                if let Ok(num) = after[..end].trim().parse::<u32>() {
                    let base = format!("{}{}", &stem[..start], &after[end + 1..]);
                    return (base.split_whitespace().collect::<Vec<_>>().join(" "), num);
                }
            }
        }
    }
    (stem.trim().to_string(), 1)
}

/// Escaneia uma pasta filtrando estritamente pelas extensões permitidas e agrupando discos.
pub fn scan_and_group(
    dir: &Path,
    allowed_extensions: &[String],
) -> Result<Vec<ScannedGame>, LibraryError> {
    if !dir.exists() {
        return Ok(Vec::new());
    }

    let mut all_files = Vec::new();
    let mut cue_stems = HashSet::new();

    for entry in std::fs::read_dir(dir)? {
        let path = entry?.path();
        if !path.is_file() {
            continue;
        }
        let Some(fname) = path.file_name().and_then(|f| f.to_str()) else {
            continue;
        };
        let fname_lower = fname.to_lowercase();
        if is_ignored_bios_or_aux(&fname_lower) {
            continue;
        }
        if let Some(ext) = path.extension().and_then(|e| e.to_str()) {
            let ext_lower = ext.to_lowercase();
            if ext_lower == "cue" {
                if let Some(stem) = path.file_stem().and_then(|s| s.to_str()) {
                    cue_stems.insert(stem.to_lowercase());
                }
            }
            if allowed_extensions.iter().any(|a| a == &ext_lower) {
                all_files.push(path);
            }
        }
    }

    let mut groups: BTreeMap<String, Vec<DiscEntry>> = BTreeMap::new();

    for path in all_files {
        let ext_lower = path
            .extension()
            .and_then(|e| e.to_str())
            .map(|s| s.to_lowercase())
            .unwrap_or_default();

        let stem = path
            .file_stem()
            .and_then(|s| s.to_str())
            .unwrap_or("Unknown");

        // Ignora .bin quando existe .cue correspondente para evitar duplicatas
        if ext_lower == "bin" && cue_stems.contains(&stem.to_lowercase()) {
            continue;
        }

        let (base_title, disc_number) = parse_disc_info(stem);
        groups
            .entry(base_title)
            .or_default()
            .push(DiscEntry { disc_number, path });
    }

    let mut result = Vec::with_capacity(groups.len());
    for (base_title, mut discs) in groups {
        discs.sort_by_key(|d| d.disc_number);
        result.push(ScannedGame { base_title, discs });
    }

    Ok(result)
}
