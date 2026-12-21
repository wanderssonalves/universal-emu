//! Motor host da API C-ABI do libretro para o Universal Emu.

pub mod audio;
pub mod callbacks;
pub mod ffi_types;
#[cfg(target_os = "windows")]
pub mod hid_pad;
pub mod hw_render;
pub mod rewind;
pub mod session;
pub mod state_io;
pub mod video;
pub mod winmm_pad;

pub use rewind::RewindBuffer;
pub use session::{CoreSession, EmuCommand, HostError, SessionConfig};
pub use state_io::{StateOpResult, StateOpStatus};
pub use video::{FrameBuffer, PixelFormat};

/// Optional headless sink. Only installed in a single-session QA subprocess.
pub trait Probe: Sync {
    fn video(&self, frame: &FrameBuffer, fps: f64, sample_rate: f64);
    fn pcm(&self, stereo: &[i16], rate: f64);
    fn input(&self, mask: u16);
    fn deinitialized(&self);
}

pub static PROBE: std::sync::OnceLock<&'static dyn Probe> = std::sync::OnceLock::new();

/// Consulta ou instala o firmware do Nintendo Switch usando `ue_switch_libretro.dll`.
pub fn switch_firmware_op(
    cores_dir: &std::path::Path,
    system_dir: &std::path::Path,
    source_path: Option<&str>,
) -> Result<String, String> {
    use std::ffi::{c_char, c_int, CStr, CString};

    let dll = cores_dir.join("ue_switch_libretro.dll");
    if !dll.exists() {
        return Err("ue_switch_libretro.dll nao encontrada.".to_string());
    }
    let sys_c = CString::new(system_dir.to_string_lossy().as_ref())
        .map_err(|_| "Caminho system_dir invalido.".to_string())?;
    let mut out = vec![0u8; 256];

    unsafe {
        let lib = libloading::Library::new(&dll)
            .map_err(|e| format!("Falha ao carregar ue_switch_libretro.dll: {e}"))?;
        let rc: c_int = if let Some(src) = source_path {
            let src_c = CString::new(src).map_err(|_| "Caminho de origem invalido.".to_string())?;
            let f: libloading::Symbol<
                unsafe extern "C" fn(*const c_char, *const c_char, *mut c_char, c_int) -> c_int,
            > = lib
                .get(b"ue_switch_install_firmware\0")
                .map_err(|e| format!("Simbolo ue_switch_install_firmware ausente: {e}"))?;
            f(sys_c.as_ptr(), src_c.as_ptr(), out.as_mut_ptr() as *mut c_char, out.len() as c_int)
        } else {
            let f: libloading::Symbol<
                unsafe extern "C" fn(*const c_char, *mut c_char, c_int) -> c_int,
            > = lib
                .get(b"ue_switch_get_firmware_version\0")
                .map_err(|e| format!("Simbolo ue_switch_get_firmware_version ausente: {e}"))?;
            f(sys_c.as_ptr(), out.as_mut_ptr() as *mut c_char, out.len() as c_int)
        };
        if rc < 0 {
            return Err(format!("Operacao de firmware falhou (codigo {rc})."));
        }
        let ver = CStr::from_ptr(out.as_ptr() as *const c_char)
            .to_string_lossy()
            .into_owned();
        // Mantém ue_switch_libretro.dll residente no processo após inicializar o runtime .NET (hostfxr).
        std::mem::forget(lib);
        Ok(ver)
    }
}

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
