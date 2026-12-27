//! Preparação de ROMs (extração `.zip` com cache), normalização de headers,
//! detecção de cores (Dolphin, BIOS, rewind) e carregamento de bibliotecas dinâmicas.

use std::path::{Path, PathBuf};
use std::sync::Arc;
#[cfg(target_os = "windows")]
use std::sync::Mutex;

use libloading::Library;

use super::HostError;

// This exact Pac-Man Collection 40th Anniversary dump sets the unsupported
// high mapper bit 0x0800. ProSystem then treats a banked cart as linear.
// Retain SuperGame (0x02) and never edit the user's file or other carts.
pub(super) fn normalize_prosystem_header(core: &Path, bytes: &mut [u8]) {
    use sha1::{Digest, Sha1};
    if core
        .file_stem()
        .is_some_and(|s| s.eq_ignore_ascii_case("prosystem_libretro"))
        && bytes.len() == 128 + 131072
        && bytes[53..55] == [8, 2]
        && format!("{:x}", Sha1::digest(&*bytes)) == "3830154cd50c0355e55a13611377377fa6442972"
    {
        bytes[53] = 0;
    }
}

pub(super) fn is_dolphin_core(path: &Path) -> bool {
    path.file_stem()
        .and_then(|name| name.to_str())
        .is_some_and(|name| {
            name.eq_ignore_ascii_case("dolphin_libretro")
                || name.eq_ignore_ascii_case("dolphin_libretro_android")
        })
}

pub(super) fn dolphin_needs_nunchuk(rom_path: &Path) -> bool {
    use std::io::Read;

    let mut header = [0; 28];
    std::fs::File::open(rom_path)
        .and_then(|mut file| file.read_exact(&mut header))
        .is_ok()
        && header.starts_with(b"RMG")
        && header[0x18..] == [0x5d, 0x1c, 0x9e, 0xa3]
}

pub(super) unsafe fn load_core_library(path: &Path) -> Result<Arc<Library>, libloading::Error> {
    #[cfg(target_os = "windows")]
    if is_dolphin_core(path) {
        use std::collections::HashMap;
        use std::sync::OnceLock;

        // Some Dolphin builds finish libretro teardown but hang in FreeLibrary.
        // Keep one reference per DLL and reuse its code across sessions.
        static DOLPHIN_LIBRARIES: OnceLock<Mutex<HashMap<PathBuf, Arc<Library>>>> = OnceLock::new();
        let mut libraries = DOLPHIN_LIBRARIES
            .get_or_init(Mutex::default)
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner());
        let key = path.canonicalize().unwrap_or_else(|_| path.to_owned());
        if let Some(library) = libraries.get(&key) {
            return Ok(Arc::clone(library));
        }
        let library = Arc::new(Library::new(path)?);
        libraries.insert(key, Arc::clone(&library));
        return Ok(library);
    }

    Library::new(path).map(Arc::new)
}

/// Retorna `true` apenas para cores que realmente exigem BIOS/firmware obrigatória.
pub fn core_requires_mandatory_bios(core_id: &str) -> bool {
    let norm = core_id.trim().to_ascii_lowercase();
    let stem = norm
        .strip_prefix("lib")
        .unwrap_or(&norm)
        .strip_suffix("_libretro_android")
        .or_else(|| {
            norm.strip_prefix("lib")
                .unwrap_or(&norm)
                .strip_suffix("_libretro")
        })
        .unwrap_or(norm.strip_prefix("lib").unwrap_or(&norm));
    matches!(
        stem,
        "mednafen_saturn"
            | "pcsx2"
            | "lrps2"
            | "ue_ps3"
            | "rpcs3"
            | "ue_vita"
            | "vita3k"
            | "ue_switch"
            | "ryujinx"
            | "ue_wiiu"
            | "cemu"
    )
}

/// Retorna `true` apenas para cores 2D leves (8-bit/16-bit) cujo estado pode ser
/// serializado periodicamente em tempo real sem causar engasgos no frame loop.
pub fn core_supports_realtime_rewind(core_id: &str) -> bool {
    let lower = core_id.trim().to_ascii_lowercase();
    let without_ext = lower
        .strip_suffix(".so")
        .or_else(|| lower.strip_suffix(".dll"))
        .or_else(|| lower.strip_suffix(".dylib"))
        .unwrap_or(&lower);
    let sanitized = crate::callbacks::sanitize_core_id(without_ext);
    let normalized = sanitized.strip_prefix("lib").unwrap_or(&sanitized);
    matches!(
        normalized,
        "fceumm"
            | "snes9x"
            | "gambatte"
            | "mgba"
            | "genesis_plus_gx"
            | "picodrive"
            | "stella"
            | "prosystem"
            | "mednafen_ngp"
            | "mednafen_vb"
    )
}

/// Se a ROM apontar para um arquivo `.zip`, extrai a primeira ROM válida para
/// `<save_dir>/.rom_cache/<hash>/<nome_interno>` (protegido contra Zip-Slip)
/// para que cores libretro no Android e Desktop recebam a ROM descompactada.
pub fn prepare_rom_for_core(
    core_id: &str,
    rom_path: &Path,
    save_dir: &Path,
) -> Result<PathBuf, HostError> {
    let is_zip = rom_path
        .extension()
        .and_then(|e| e.to_str())
        .is_some_and(|e| e.eq_ignore_ascii_case("zip"));
    if !is_zip {
        return Ok(rom_path.to_path_buf());
    }

    let rom_name = rom_path
        .file_name()
        .and_then(|n| n.to_str())
        .unwrap_or("rom.zip")
        .to_string();

    let file = std::fs::File::open(rom_path)?;
    let meta = file.metadata()?;
    let mut archive = zip::ZipArchive::new(file).map_err(|e| HostError::GameLoadFailed {
        core: core_id.to_string(),
        rom: rom_name.clone(),
        requires_bios: false,
        reason: Some(format!("Arquivo .zip inválido ou corrompido ({e}).")),
    })?;

    const IGNORED_EXTS: &[&str] = &[
        "txt", "nfo", "md", "diz", "png", "jpg", "jpeg", "gif", "bmp", "pdf", "xml", "json",
        "html", "htm", "url", "srm", "sav", "state",
    ];
    const PREFERRED_ROM_EXTS: &[&str] = &[
        "gba", "gb", "gbc", "sfc", "smc", "swc", "fig", "nes", "fds", "nds", "dsi", "3ds", "cci",
        "cxi", "cia", "3dsx", "n64", "z64", "v64", "iso", "cso", "chd", "bin", "cue", "md", "gen",
        "smd", "sms", "gg", "a26", "a78", "ngp", "ngc", "vb", "vboy", "pce", "pbp",
    ];

    let mut preferred_idx: Option<(usize, String, u64)> = None;
    let mut fallback_idx: Option<(usize, String, u64)> = None;

    for idx in 0..archive.len() {
        let Ok(entry) = archive.by_index(idx) else {
            continue;
        };
        if entry.is_dir() {
            continue;
        }
        let Some(enclosed) = entry.enclosed_name() else {
            continue;
        };
        if enclosed
            .components()
            .any(|c| c.as_os_str().to_string_lossy().eq_ignore_ascii_case("__MACOSX"))
        {
            continue;
        }
        let Some(fname) = enclosed.file_name().and_then(|n| n.to_str()) else {
            continue;
        };
        if fname.starts_with('.') {
            continue;
        }
        let ext = enclosed
            .extension()
            .and_then(|e| e.to_str())
            .map(|e| e.to_ascii_lowercase())
            .unwrap_or_default();
        if IGNORED_EXTS.contains(&ext.as_str()) {
            continue;
        }
        let size = entry.size();
        if PREFERRED_ROM_EXTS.contains(&ext.as_str()) {
            if preferred_idx.is_none() {
                preferred_idx = Some((idx, fname.to_string(), size));
                break;
            }
        } else if fallback_idx.is_none() {
            fallback_idx = Some((idx, fname.to_string(), size));
        }
    }

    let Some((chosen_idx, inner_name, expected_size)) = preferred_idx.or(fallback_idx) else {
        return Err(HostError::GameLoadFailed {
            core: core_id.to_string(),
            rom: rom_name,
            requires_bios: false,
            reason: Some("O arquivo .zip não contém nenhuma ROM válida.".to_string()),
        });
    };

    // Chave de cache estável baseada no caminho + tamanho do .zip
    let mut hash: u64 = 0xcbf29ce484222325;
    for b in rom_path
        .to_string_lossy()
        .as_bytes()
        .iter()
        .chain(meta.len().to_le_bytes().iter())
    {
        hash ^= *b as u64;
        hash = hash.wrapping_mul(0x100000001b3);
    }

    let cache_dir = save_dir.join(".rom_cache").join(format!("{hash:016x}"));
    std::fs::create_dir_all(&cache_dir)?;
    let out_path = cache_dir.join(&inner_name);

    if let Ok(existing) = std::fs::metadata(&out_path) {
        if existing.is_file() && existing.len() == expected_size && expected_size > 0 {
            return Ok(out_path);
        }
    }

    let mut entry = archive
        .by_index(chosen_idx)
        .map_err(|e| HostError::GameLoadFailed {
            core: core_id.to_string(),
            rom: rom_name.clone(),
            requires_bios: false,
            reason: Some(format!("Falha ao ler ROM dentro do .zip ({e}).")),
        })?;

    let tmp_path = cache_dir.join(format!(".{inner_name}.tmp"));
    {
        let mut out_file = std::fs::File::create(&tmp_path)?;
        std::io::copy(&mut entry, &mut out_file)?;
    }
    let _ = std::fs::remove_file(&out_path);
    std::fs::rename(&tmp_path, &out_path)?;
    Ok(out_path)
}
