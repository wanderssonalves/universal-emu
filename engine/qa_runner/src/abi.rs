use serde::{Deserialize, Serialize};
use std::{
    fs::File,
    io::{Read, Seek, SeekFrom},
    path::Path,
};

#[derive(Default, Serialize, Deserialize)]
pub struct Abi {
    pub exists: bool,
    pub x64: bool,
    pub loaded: bool,
    pub api: Option<u32>,
    pub missing: Vec<String>,
    pub error: Option<String>,
}
fn pe_x64(path: &Path, require_dll: bool) -> std::io::Result<bool> {
    let mut f = File::open(path)?;
    let mut dos = [0; 64];
    f.read_exact(&mut dos)?;
    if &dos[..2] != b"MZ" {
        return Ok(false);
    }
    f.seek(SeekFrom::Start(
        u32::from_le_bytes(dos[60..].try_into().unwrap()) as u64,
    ))?;
    let mut header = [0; 26];
    f.read_exact(&mut header)?;
    let is_pe_x64 = &header[..6] == b"PE\0\0\x64\x86" && header[24..] == [0x0b, 2];
    if require_dll {
        Ok(is_pe_x64 && header[23] & 0x20 != 0)
    } else {
        Ok(is_pe_x64 && header[22] & 0x02 != 0)
    }
}
fn x64(path: &Path) -> std::io::Result<bool> {
    pe_x64(path, true)
}
pub fn check_standalone(path: &Path) -> Abi {
    let mut a = Abi {
        exists: path.is_file(),
        ..Default::default()
    };
    a.x64 = pe_x64(path, false).unwrap_or(false);
    if !a.exists {
        a.error = Some("executável standalone ausente".into());
    } else if !a.x64 {
        a.error = Some("executável standalone inválido ou não x64".into());
    } else {
        a.loaded = true;
    }
    a
}
const REQUIRED:&str="retro_api_version retro_init retro_deinit retro_get_system_info retro_get_system_av_info retro_set_environment retro_set_video_refresh retro_set_audio_sample retro_set_audio_sample_batch retro_set_input_poll retro_set_input_state retro_set_controller_port_device retro_reset retro_run retro_serialize_size retro_serialize retro_unserialize retro_cheat_reset retro_cheat_set retro_load_game retro_load_game_special retro_unload_game retro_get_region retro_get_memory_data retro_get_memory_size";
pub fn check(path: &Path) -> Abi {
    let mut a = Abi {
        exists: path.is_file(),
        ..Default::default()
    };
    a.x64 = x64(path).unwrap_or(false);
    if !a.exists {
        a.error = Some("DLL ausente".into());
    } else if !a.x64 {
        a.error = Some("DLL inválida ou não x64".into());
    } else {
        unsafe {
            let lib = match libloading::Library::new(path) {
                Ok(lib) => lib,
                Err(_) => {
                    a.error = Some(format!(
                        "carga da DLL recusada (SO {})",
                        std::io::Error::last_os_error()
                            .raw_os_error()
                            .unwrap_or_default()
                    ));
                    return a;
                }
            };
            a.loaded = true;
            for name in REQUIRED.split_whitespace() {
                if lib.get::<*const ()>(name.as_bytes()).is_err() {
                    a.missing.push(name.into());
                }
            }
            a.api = lib
                .get::<unsafe extern "C" fn() -> u32>(b"retro_api_version")
                .ok()
                .map(|f| f());
            if !a.missing.is_empty() {
                a.error = Some(format!("símbolos ausentes: {}", a.missing.join(", ")))
            } else if a.api != Some(1) {
                a.error = Some("API incompatível".into())
            }
        }
    }
    a
}
