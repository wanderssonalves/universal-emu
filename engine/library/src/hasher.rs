//! Cálculo de hash No-Intro / Redump em streaming (chunks de 64 KB).

use std::fs::File;
use std::io::{self, Read, Seek, SeekFrom};
use std::path::Path;

use crc32fast::Hasher as Crc32Hasher;
use sha1::{Digest, Sha1};

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RomHashes {
    pub crc32: String,
    pub sha1: String,
}

/// Calcula CRC32 e SHA-1 de uma ROM respeitando cabeçalhos iNES (.nes) e copier (.smc/.sfc).
pub fn hash_rom(path: &Path) -> io::Result<RomHashes> {
    let mut file = File::open(path)?;
    let file_len = file.metadata()?.len();
    let ext = path
        .extension()
        .and_then(|e| e.to_str())
        .map(|s| s.to_lowercase())
        .unwrap_or_default();

    let skip_bytes = match ext.as_str() {
        "nes" => {
            let mut magic = [0u8; 4];
            if file.read_exact(&mut magic).is_ok() && &magic == b"NES\x1a" {
                16
            } else {
                0
            }
        }
        "smc" | "sfc" if file_len % 1024 == 512 => 512,
        _ => 0,
    };

    file.seek(SeekFrom::Start(skip_bytes))?;

    let mut crc = Crc32Hasher::new();
    let mut sha1 = Sha1::new();
    let mut buf = [0u8; 64 * 1024];

    loop {
        let n = file.read(&mut buf)?;
        if n == 0 {
            break;
        }
        crc.update(&buf[..n]);
        sha1.update(&buf[..n]);
    }

    Ok(RomHashes {
        crc32: format!("{:08X}", crc.finalize()),
        sha1: hex::encode_upper(sha1.finalize()),
    })
}

/// Normaliza nome de jogo para URL do repositório `libretro-thumbnails`.
pub fn normalize_thumbnail_name(name: &str) -> String {
    name.chars()
        .map(|c| match c {
            '&' | '*' | '/' | ':' | '<' | '>' | '?' | '\\' | '|' => '_',
            _ => c,
        })
        .collect()
}
