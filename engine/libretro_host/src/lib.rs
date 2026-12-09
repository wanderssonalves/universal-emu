//! Motor host da API C-ABI do libretro para o Universal Emu.

pub mod audio;
pub mod callbacks;
pub mod ffi_types;
pub mod hw_render;
pub mod session;
pub mod video;
pub mod winmm_pad;

pub use session::{CoreSession, EmuCommand, HostError, SessionConfig};
pub use video::{FrameBuffer, PixelFormat};

#[cfg(test)]
mod diag_tests {
    use super::*;
    use std::path::PathBuf;
    use std::time::Duration;

    #[test]
    #[ignore]
    fn diag_all_cores_load() {
        let cores_dir = PathBuf::from(r"C:\Users\wande\Desktop\Universal Emu\cores");
        for entry in std::fs::read_dir(&cores_dir).unwrap().flatten() {
            let p = entry.path();
            if p.extension().and_then(|e| e.to_str()) == Some("dll") {
                unsafe {
                    match libloading::Library::new(&p) {
                        Ok(lib) => {
                            let ver: Result<libloading::Symbol<unsafe extern "C" fn() -> u32>, _> =
                                lib.get(b"retro_api_version\0");
                            let v = ver.map(|f| f()).unwrap_or(0);
                            println!("CORE OK: {:?} (api_ver={})", p.file_name().unwrap(), v);
                        }
                        Err(e) => {
                            println!("CORE LOAD FAIL: {:?} => {}", p.file_name().unwrap(), e);
                        }
                    }
                }
            }
        }
    }

    #[test]
    #[ignore]
    fn diag_melonds_session() {
        let core = PathBuf::from(r"C:\Users\wande\Desktop\Universal Emu\cores\melonds_libretro.dll");
        let rom = PathBuf::from(r"C:\Users\wande\Downloads\Pokemon_Emulacao\02_Jogos\02_DS\Pokemon - HeartGold Version (USA).nds");
        let sys = PathBuf::from(r"C:\Users\wande\AppData\Local\UniversalEmu\bios");
        let sav = PathBuf::from(r"C:\Users\wande\AppData\Local\UniversalEmu\saves");
        let sess = CoreSession::start(SessionConfig {
            core_path: core,
            rom_path: rom,
            system_dir: sys,
            save_dir: sav,
            console_id: 18,
        }).expect("melonds start");
        std::thread::sleep(Duration::from_millis(4000));
        let fb = sess.framebuffer();
        let r = fb.read().unwrap();
        let non_zero = r.pixels_rgba.iter().filter(|&&b| b != 0 && b != 255).count();
        println!("MELONDS FB: {}x{} frame_id={} len={} non_zero={} sample={:?}", r.width, r.height, r.frame_id, r.pixels_rgba.len(), non_zero, &r.pixels_rgba[..16.min(r.pixels_rgba.len())]);
        sess.stop();
    }

    #[test]
    #[ignore]
    fn diag_citra_session() {
        let core = PathBuf::from(r"C:\Users\wande\Desktop\Universal Emu\cores\citra_libretro.dll");
        let rom = PathBuf::from(r"C:\Users\wande\Downloads\Pokemon_Emulacao\02_Jogos\03_3DS\Pokemon Y (USA).3ds");
        let sys = PathBuf::from(r"C:\Users\wande\AppData\Local\UniversalEmu\bios");
        let sav = PathBuf::from(r"C:\Users\wande\AppData\Local\UniversalEmu\saves");
        let sess = CoreSession::start(SessionConfig {
            core_path: core,
            rom_path: rom,
            system_dir: sys,
            save_dir: sav,
            console_id: 62,
        });
        match sess {
            Ok(s) => {
                std::thread::sleep(Duration::from_millis(1500));
                let fb = s.framebuffer();
                let r = fb.read().unwrap();
                println!("CITRA FB: {}x{} frame_id={} len={}", r.width, r.height, r.frame_id, r.pixels_rgba.len());
                s.stop();
            }
            Err(e) => println!("CITRA ERR: {}", e),
        }
    }
}
