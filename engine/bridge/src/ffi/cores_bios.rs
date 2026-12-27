//! Exports C-ABI para gerenciamento de cores, capas, validação de BIOS/firmware e emuladores standalone.

use std::ffi::c_char;
use std::slice;

use super::{cstr_to_string, ffi_catch, write_bytes_to_buf};

/// Verifica se um core está instalado em `cores_dir`.
///
/// # Safety
/// `cores_dir` e `core_id` devem ser nulos ou strings C terminadas em NUL válidas.
#[no_mangle]
pub unsafe extern "C" fn emu_is_core_installed(
    cores_dir: *const c_char,
    core_id: *const c_char,
) -> i32 {
    ffi_catch(0, || {
        let (Some(dir), Some(id)) = (cstr_to_string(cores_dir), cstr_to_string(core_id)) else {
            return 0;
        };
        if crate::is_core_installed(dir, id) {
            1
        } else {
            0
        }
    })
}

/// Instala um core a partir do JSON do catálogo.
///
/// # Safety
/// `cores_dir`, `catalog_json` e `core_id` devem ser nulos ou strings C terminadas em NUL válidas.
#[no_mangle]
pub unsafe extern "C" fn emu_install_core(
    cores_dir: *const c_char,
    catalog_json: *const c_char,
    core_id: *const c_char,
) -> i32 {
    ffi_catch(-3, || {
        let (Some(dir), Some(cat), Some(id)) = (
            cstr_to_string(cores_dir),
            cstr_to_string(catalog_json),
            cstr_to_string(core_id),
        ) else {
            return -1;
        };
        match crate::install_core(dir, cat, id) {
            Ok(_) => 0,
            Err(_) => -2,
        }
    })
}

/// Remove um core instalado de `cores_dir`.
///
/// # Safety
/// `cores_dir` e `core_id` devem ser nulos ou strings C terminadas em NUL válidas.
#[no_mangle]
pub unsafe extern "C" fn emu_remove_core(
    cores_dir: *const c_char,
    core_id: *const c_char,
) -> i32 {
    ffi_catch(-3, || {
        let (Some(dir), Some(id)) = (cstr_to_string(cores_dir), cstr_to_string(core_id)) else {
            return -1;
        };
        match crate::remove_core(dir, id) {
            Ok(()) => 0,
            Err(_) => -2,
        }
    })
}

/// Baixa/retorna o caminho local da capa (`libretro-thumbnails`) gravando UTF-8 em `out_buf`.
/// Retorna o tamanho em bytes (>0) em caso de sucesso, ou 0 se não encontrada.
///
/// # Safety
/// Os ponteiros de entrada devem ser nulos ou strings C válidas.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_fetch_cover(
    cache_root: *const c_char,
    system: *const c_char,
    title: *const c_char,
    crc32: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> usize {
    ffi_catch(0, || {
        if out_buf.is_null() || out_cap == 0 {
            return 0;
        }
        let (Some(root), Some(sys), Some(t), Some(crc)) = (
            cstr_to_string(cache_root),
            cstr_to_string(system),
            cstr_to_string(title),
            cstr_to_string(crc32),
        ) else {
            return 0;
        };
        let Ok(path) = crate::fetch_cover(root, sys, t, crc) else {
            return 0;
        };
        let bytes = path.as_bytes();
        if bytes.len() >= out_cap {
            return 0;
        }
        if !bytes.is_empty() {
            let dst = slice::from_raw_parts_mut(out_buf, bytes.len());
            dst.copy_from_slice(bytes);
        }
        *out_buf.add(bytes.len()) = 0;
        bytes.len()
    })
}

/// Valida um arquivo de BIOS contra o hash MD5 esperado.
/// Retorna `1` se válido, `0` se inválido, `-1` se erro de leitura.
///
/// # Safety
/// `path` e `expected_md5` devem ser nulos ou strings C terminadas em NUL válidas.
#[no_mangle]
pub unsafe extern "C" fn emu_validate_bios(
    path: *const c_char,
    expected_md5: *const c_char,
) -> i32 {
    ffi_catch(-1, || {
        let (Some(p), Some(md5)) = (cstr_to_string(path), cstr_to_string(expected_md5)) else {
            return -1;
        };
        match crate::validate_bios(p, md5) {
            Ok(res) => {
                if res.valid {
                    1
                } else {
                    0
                }
            }
            Err(_) => -1,
        }
    })
}

/// Consulta a versão do firmware de Switch instalado.
///
/// # Safety
/// `cores_dir` e `system_dir` devem ser nulos ou strings C válidas.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_switch_get_firmware_version(
    cores_dir: *const c_char,
    system_dir: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let (Some(cores), Some(sys)) = (cstr_to_string(cores_dir), cstr_to_string(system_dir))
        else {
            return -1;
        };
        match libretro_host::switch_firmware_op(
            std::path::Path::new(&cores),
            std::path::Path::new(&sys),
            None,
        ) {
            Ok(ver) => write_bytes_to_buf(out_buf, out_cap, ver.as_bytes()),
            Err(err) => {
                let _ = write_bytes_to_buf(out_buf, out_cap, err.as_bytes());
                -2
            }
        }
    })
}

/// Instala firmware de Switch a partir de `source_path`.
///
/// # Safety
/// `cores_dir`, `system_dir` e `source_path` devem ser nulos ou strings C válidas.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_switch_install_firmware(
    cores_dir: *const c_char,
    system_dir: *const c_char,
    source_path: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let (Some(cores), Some(sys), Some(src)) = (
            cstr_to_string(cores_dir),
            cstr_to_string(system_dir),
            cstr_to_string(source_path),
        ) else {
            return -1;
        };
        match libretro_host::switch_firmware_op(
            std::path::Path::new(&cores),
            std::path::Path::new(&sys),
            Some(&src),
        ) {
            Ok(ver) => write_bytes_to_buf(out_buf, out_cap, ver.as_bytes()),
            Err(err) => {
                let _ = write_bytes_to_buf(out_buf, out_cap, err.as_bytes());
                -2
            }
        }
    })
}

/// Diagnostica requisitos de BIOS/firmware para um core (ex: `ue_ps3`, `ue_vita`, `ue_wiiu`)
/// e grava o JSON `CoreFirmwareDiagnostic` em `out_buf`.
///
/// # Safety
/// `core_id` e `system_dir` devem ser nulos ou strings C válidas.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_diagnose_core_firmware(
    core_id: *const c_char,
    system_dir: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let (Some(id), Some(sys)) = (cstr_to_string(core_id), cstr_to_string(system_dir)) else {
            return -1;
        };
        let diag = crate::diagnose_core_firmware(id, sys);
        match serde_json::to_string(&diag) {
            Ok(json) => write_bytes_to_buf(out_buf, out_cap, json.as_bytes()),
            Err(_) => -2,
        }
    })
}

/// Abre um emulador standalone externo (ex: RPCS3, Cemu, Ryujinx, Vita3K) passando a ROM.
struct StandaloneSession {
    child: std::process::Child,
    started_at: std::time::Instant,
    stop_watcher: std::sync::Arc<std::sync::atomic::AtomicBool>,
}

static LAST_STANDALONE: std::sync::Mutex<Option<StandaloneSession>> =
    std::sync::Mutex::new(None);

#[cfg(target_os = "windows")]
fn send_wm_close_to_pid(target_pid: u32) {
    use std::ffi::c_void;

    const WM_CLOSE: u32 = 0x0010;
    type EnumWindowsProc = unsafe extern "system" fn(hwnd: *mut c_void, lparam: isize) -> i32;

    #[link(name = "user32")]
    extern "system" {
        fn EnumWindows(lpEnumFunc: EnumWindowsProc, lParam: isize) -> i32;
        fn GetWindowThreadProcessId(hWnd: *mut c_void, lpdwProcessId: *mut u32) -> u32;
        fn PostMessageW(hWnd: *mut c_void, Msg: u32, wParam: usize, lParam: isize) -> i32;
    }

    unsafe extern "system" fn enum_cb(hwnd: *mut c_void, lparam: isize) -> i32 {
        let target = lparam as u32;
        let mut pid: u32 = 0;
        GetWindowThreadProcessId(hwnd, &mut pid);
        if pid == target {
            PostMessageW(hwnd, WM_CLOSE, 0, 0);
        }
        1
    }

    unsafe {
        EnumWindows(enum_cb, target_pid as isize);
    }
}

#[cfg(not(target_os = "windows"))]
fn send_wm_close_to_pid(_target_pid: u32) {}

fn spawn_standalone_exit_watcher(
    pid: u32,
    stop: std::sync::Arc<std::sync::atomic::AtomicBool>,
) {
    use std::sync::atomic::Ordering;
    use std::time::{Duration, Instant};

    // Select (bit 2) + Start (bit 3)
    const EXIT_COMBO: u16 = (1 << 2) | (1 << 3);

    let _ = std::thread::Builder::new()
        .name("standalone-exit-watcher".to_string())
        .spawn(move || {
            let mut hold_start: Option<Instant> = None;
            let mut idle_ticks: u32 = 0;

            while !stop.load(Ordering::Relaxed) {
                std::thread::sleep(Duration::from_millis(50));
                if stop.load(Ordering::Relaxed) {
                    break;
                }

                // Periodically check if the process already exited on its own.
                idle_ticks = idle_ticks.wrapping_add(1);
                if idle_ticks.is_multiple_of(20) {
                    let still_running = LAST_STANDALONE
                        .lock()
                        .ok()
                        .and_then(|mut guard| {
                            guard.as_mut().map(|s| {
                                s.child.id() == pid && s.child.try_wait().ok().flatten().is_none()
                            })
                        })
                        .unwrap_or(false);
                    if !still_running {
                        break;
                    }
                }

                let ports = libretro_host::winmm_pad::poll_all_ports();
                let combo_held = ports
                    .iter()
                    .any(|pad| pad.connected && (pad.bitmask & EXIT_COMBO) == EXIT_COMBO);

                if combo_held {
                    let started = *hold_start.get_or_insert_with(Instant::now);
                    if started.elapsed() >= Duration::from_secs(2) {
                        send_wm_close_to_pid(pid);
                        // Wait up to 2s for graceful exit, then fallback to kill().
                        let deadline = Instant::now() + Duration::from_secs(2);
                        while Instant::now() < deadline && !stop.load(Ordering::Relaxed) {
                            let exited = LAST_STANDALONE
                                .lock()
                                .ok()
                                .map(|mut guard| match guard.as_mut() {
                                    Some(s) if s.child.id() == pid => {
                                        s.child.try_wait().ok().flatten().is_some()
                                    }
                                    _ => true,
                                })
                                .unwrap_or(true);
                            if exited {
                                return;
                            }
                            std::thread::sleep(Duration::from_millis(100));
                        }
                        if let Ok(mut guard) = LAST_STANDALONE.lock() {
                            if let Some(s) = guard.as_mut() {
                                if s.child.id() == pid && s.child.try_wait().ok().flatten().is_none()
                                {
                                    let _ = s.child.kill();
                                }
                            }
                        }
                        break;
                    }
                } else {
                    hold_start = None;
                }
            }
        });
}

fn resolve_rpcs3_target(rom: &str) -> String {
    let p = std::path::Path::new(rom);
    if p.is_dir() {
        let eboot_ps3 = p.join("PS3_GAME").join("USRDIR").join("EBOOT.BIN");
        if eboot_ps3.is_file() {
            return eboot_ps3.to_string_lossy().into_owned();
        }
        let eboot_usr = p.join("USRDIR").join("EBOOT.BIN");
        if eboot_usr.is_file() {
            return eboot_usr.to_string_lossy().into_owned();
        }
    }
    rom.to_string()
}

/// Consulta o status da sessão standalone atual.
/// Retorna `1` enquanto o processo está rodando, `0` quando encerrou (gravando segundos decorridos
/// em `out_elapsed_secs`), ou `-1` se não houver sessão ativa.
///
/// # Safety
/// `out_elapsed_secs`, se não nulo, deve apontar para um `u32` gravável.
#[no_mangle]
pub unsafe extern "C" fn emu_poll_standalone_session(out_elapsed_secs: *mut u32) -> i32 {
    ffi_catch(-1, || {
        let Ok(mut guard) = LAST_STANDALONE.lock() else {
            return -1;
        };
        let Some(session) = guard.as_mut() else {
            return -1;
        };
        let elapsed = session.started_at.elapsed().as_secs().min(u32::MAX as u64) as u32;
        match session.child.try_wait() {
            Ok(Some(_status)) => {
                session
                    .stop_watcher
                    .store(true, std::sync::atomic::Ordering::Relaxed);
                if !out_elapsed_secs.is_null() {
                    *out_elapsed_secs = elapsed;
                }
                *guard = None;
                0
            }
            Ok(None) => {
                if !out_elapsed_secs.is_null() {
                    *out_elapsed_secs = elapsed;
                }
                1
            }
            Err(_) => {
                session
                    .stop_watcher
                    .store(true, std::sync::atomic::Ordering::Relaxed);
                if !out_elapsed_secs.is_null() {
                    *out_elapsed_secs = elapsed;
                }
                *guard = None;
                0
            }
        }
    })
}

/// Inicia um emulador standalone externo passando a ROM informada.
///
/// # Safety
/// `exe_path` e `rom_path` devem ser nulos ou strings C terminadas em NUL válidas.
#[no_mangle]
pub unsafe extern "C" fn emu_launch_standalone(
    exe_path: *const c_char,
    rom_path: *const c_char,
) -> i32 {
    ffi_catch(-3, || {
        let (Some(exe), Some(rom)) = (cstr_to_string(exe_path), cstr_to_string(rom_path)) else {
            return -1;
        };
        // Encerra qualquer instância anterior travada em segundo plano para evitar lock de saves/NAND.
        if let Ok(mut guard) = LAST_STANDALONE.lock() {
            if let Some(mut prev) = guard.take() {
                prev.stop_watcher
                    .store(true, std::sync::atomic::Ordering::Relaxed);
                if prev.child.try_wait().ok().flatten().is_none() {
                    let _ = prev.child.kill();
                    let _ = prev.child.wait();
                }
            }
        }
        let exe_lower = std::path::Path::new(&exe)
            .file_name()
            .and_then(|n| n.to_str())
            .unwrap_or("")
            .to_lowercase();
        let mut cmd = std::process::Command::new(&exe);
        #[cfg(target_os = "windows")]
        {
            use std::os::windows::process::CommandExt;
            // CREATE_NO_WINDOW: oculta completamente janelas de console (ex.: Ryujinx Console).
            cmd.creation_flags(0x0800_0000);
        }
        if let Some(parent) = std::path::Path::new(&exe).parent() {
            cmd.current_dir(parent);
            if exe_lower.contains("ryujinx") || exe_lower.contains("eden") {
                let cfg_path = parent.join("portable").join("Config.json");
                if let Ok(raw) = std::fs::read_to_string(&cfg_path) {
                    let updated = raw
                        .replace("\"show_console\": true", "\"show_console\": false")
                        .replace("\"show_confirm_exit\": true", "\"show_confirm_exit\": false")
                        .replace(
                            "\"check_updates_on_start\": true",
                            "\"check_updates_on_start\": false",
                        );
                    if updated != raw {
                        let _ = std::fs::write(&cfg_path, updated);
                    }
                }
            }
            if exe_lower.contains("rpcs3") {
                let gui_dir = parent.join("GuiConfigs");
                let qss_path = gui_dir.join("UniversalEmu.qss");
                if !qss_path.exists() {
                    let _ = std::fs::create_dir_all(&gui_dir);
                    let _ = std::fs::write(
                        &qss_path,
                        include_str!("../../../../app/assets/themes/UniversalEmu.qss"),
                    );
                }
            }
        }
        if exe_lower.contains("ryujinx") || exe_lower.contains("eden") || exe_lower.contains("yuzu")
        {
            cmd.arg("--fullscreen").arg(&rom);
        } else if exe_lower.contains("cemu") {
            cmd.arg("-f").arg("-g").arg(&rom);
        } else if exe_lower.contains("rpcs3") {
            let target = resolve_rpcs3_target(&rom);
            cmd.arg("--no-gui").arg(&target);
        } else if exe_lower.contains("vita3k") {
            // Vita3K takes a content path as a positional argument. Its -r
            // option takes an already installed title ID.
            cmd.arg("--fullscreen").arg(&rom);
        } else {
            cmd.arg(&rom);
        }
        match cmd.spawn() {
            Ok(child) => {
                let pid = child.id();
                let stop = std::sync::Arc::new(std::sync::atomic::AtomicBool::new(false));
                if let Ok(mut guard) = LAST_STANDALONE.lock() {
                    *guard = Some(StandaloneSession {
                        child,
                        started_at: std::time::Instant::now(),
                        stop_watcher: std::sync::Arc::clone(&stop),
                    });
                }
                spawn_standalone_exit_watcher(pid, stop);
                0
            }
            Err(_) => -2,
        }
    })
}
