//! Exports C-ABI (`extern "C"`) para chamada direta via `dart:ffi` no Flutter (Windows e Android).

use std::ffi::{c_char, CStr};
use std::slice;

unsafe fn cstr_to_string(ptr: *const c_char) -> Option<String> {
    if ptr.is_null() {
        return None;
    }
    CStr::from_ptr(ptr).to_str().ok().map(String::from)
}

#[no_mangle]
pub unsafe extern "C" fn emu_start(
    core_path: *const c_char,
    rom_path: *const c_char,
    system_dir: *const c_char,
    save_dir: *const c_char,
) -> i32 {
    let (Some(c), Some(r), Some(sys), Some(sav)) = (
        cstr_to_string(core_path),
        cstr_to_string(rom_path),
        cstr_to_string(system_dir),
        cstr_to_string(save_dir),
    ) else {
        return -1;
    };

    match crate::start_emulation(c, r, sys, sav) {
        Ok(()) => 0,
        Err(_) => -2,
    }
}

#[no_mangle]
pub extern "C" fn emu_stop() {
    crate::stop_emulation();
}

#[no_mangle]
pub extern "C" fn emu_pause() {
    crate::pause_emulation();
}

#[no_mangle]
pub extern "C" fn emu_resume() {
    crate::resume_emulation();
}

#[no_mangle]
pub extern "C" fn emu_reset() {
    crate::reset_emulation();
}

#[no_mangle]
pub extern "C" fn emu_send_input(port: u32, bitmask: u16) {
    crate::send_input(port as usize, bitmask);
}

#[no_mangle]
pub extern "C" fn emu_set_volume(volume: f32) {
    crate::set_volume(volume);
}

#[no_mangle]
pub extern "C" fn emu_set_fast_forward(multiplier: f32) {
    crate::set_fast_forward(multiplier);
}

#[no_mangle]
pub extern "C" fn emu_swap_disc(disc_index: u32) {
    crate::swap_disc(disc_index);
}

#[no_mangle]
pub unsafe extern "C" fn emu_save_state(path: *const c_char) {
    if let Some(p) = cstr_to_string(path) {
        crate::save_state(p);
    }
}

#[no_mangle]
pub unsafe extern "C" fn emu_load_state(path: *const c_char) {
    if let Some(p) = cstr_to_string(path) {
        crate::load_state(p);
    }
}

/// Copia o último framebuffer RGBA8888 para `out_buf` se `frame_id != last_frame_id`.
/// Retorna o novo `frame_id` (> 0) em caso de atualização, ou `0` se não houver frame novo.
#[no_mangle]
pub unsafe extern "C" fn emu_copy_frame(
    last_frame_id: u64,
    out_buf: *mut u8,
    out_cap: usize,
    out_width: *mut u32,
    out_height: *mut u32,
) -> u64 {
    if out_buf.is_null() || out_width.is_null() || out_height.is_null() {
        return 0;
    }
    let Some(fb) = crate::latest_frame() else {
        return 0;
    };
    if fb.frame_id == 0 || fb.frame_id == last_frame_id {
        return 0;
    }
    // O Flutter usa as dimensões para ampliar o buffer e tentar de novo.
    if fb.pixels_rgba.len() > out_cap {
        *out_width = fb.width;
        *out_height = fb.height;
        return 0;
    }

    let dst = slice::from_raw_parts_mut(out_buf, fb.pixels_rgba.len());
    dst.copy_from_slice(&fb.pixels_rgba);
    *out_width = fb.width;
    *out_height = fb.height;
    fb.frame_id
}

#[no_mangle]
pub unsafe extern "C" fn emu_is_core_installed(
    cores_dir: *const c_char,
    core_id: *const c_char,
) -> i32 {
    let (Some(dir), Some(id)) = (cstr_to_string(cores_dir), cstr_to_string(core_id)) else {
        return 0;
    };
    if crate::is_core_installed(dir, id) { 1 } else { 0 }
}

#[no_mangle]
pub unsafe extern "C" fn emu_install_core(
    cores_dir: *const c_char,
    catalog_json: *const c_char,
    core_id: *const c_char,
) -> i32 {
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
}

#[no_mangle]
pub unsafe extern "C" fn emu_remove_core(
    cores_dir: *const c_char,
    core_id: *const c_char,
) -> i32 {
    let (Some(dir), Some(id)) = (cstr_to_string(cores_dir), cstr_to_string(core_id)) else {
        return -1;
    };
    match crate::remove_core(dir, id) {
        Ok(()) => 0,
        Err(_) => -2,
    }
}

/// Baixa/retorna o caminho local da capa (`libretro-thumbnails`) gravando UTF-8 em `out_buf`.
/// Retorna o tamanho em bytes (>0) em caso de sucesso, ou 0 se não encontrada.
#[no_mangle]
pub unsafe extern "C" fn emu_fetch_cover(
    cache_root: *const c_char,
    system: *const c_char,
    title: *const c_char,
    crc32: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> usize {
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
    let dst = slice::from_raw_parts_mut(out_buf, bytes.len());
    dst.copy_from_slice(bytes);
    *out_buf.add(bytes.len()) = 0;
    bytes.len()
}

/// Valida um arquivo de BIOS contra o hash MD5 esperado.
/// Retorna `1` se válido, `0` se inválido, `-1` se erro de leitura.
#[no_mangle]
pub unsafe extern "C" fn emu_validate_bios(
    path: *const c_char,
    expected_md5: *const c_char,
) -> i32 {
    let (Some(p), Some(md5)) = (cstr_to_string(path), cstr_to_string(expected_md5)) else {
        return -1;
    };
    match crate::validate_bios(p, md5) {
        Ok(res) => {
            if res.valid { 1 } else { 0 }
        }
        Err(_) => -1,
    }
}

/// Abre um emulador standalone externo (ex: RPCS3, Cemu, Ryujinx, Vita3K) passando a ROM.
#[no_mangle]
pub unsafe extern "C" fn emu_launch_standalone(
    exe_path: *const c_char,
    rom_path: *const c_char,
) -> i32 {
    let (Some(exe), Some(rom)) = (cstr_to_string(exe_path), cstr_to_string(rom_path)) else {
        return -1;
    };
    match std::process::Command::new(exe).arg(rom).spawn() {
        Ok(_) => 0,
        Err(_) => -2,
    }
}

/// Faz polling do primeiro gamepad físico conectado para navegação de UI.
/// Bit 31 indica se há ao menos 1 gamepad conectado.
/// Bits 0..11 representam os botões pressionados:
/// 0=B(South), 1=Y(West), 2=Select, 3=Start, 4=Up, 5=Down, 6=Left, 7=Right,
/// 8=A(East), 9=X(North), 10=L1(LeftTrigger), 11=R1(RightTrigger).
#[no_mangle]
pub extern "C" fn emu_poll_ui_gamepad() -> u32 {
    let wm = libretro_host::winmm_pad::poll_winmm_pad(0);
    if !wm.connected {
        return 0;
    }
    (1 << 31) | (wm.bitmask as u32)
}

/// Retorna a posição atual dos analógicos (`lx, ly, rx, ry` em -1.0..1.0) para visualização ao vivo.
#[no_mangle]
pub unsafe extern "C" fn emu_poll_ui_sticks(
    out_lx: *mut f32,
    out_ly: *mut f32,
    out_rx: *mut f32,
    out_ry: *mut f32,
) -> i32 {
    if out_lx.is_null() || out_ly.is_null() || out_rx.is_null() || out_ry.is_null() {
        return 0;
    }
    let wm = libretro_host::winmm_pad::poll_winmm_pad(0);
    if wm.connected {
        *out_lx = wm.lx;
        *out_ly = wm.ly;
        *out_rx = wm.rx;
        *out_ry = wm.ry;
        return 1;
    }
    *out_lx = 0.0;
    *out_ly = 0.0;
    *out_rx = 0.0;
    *out_ry = 0.0;
    0
}

unsafe fn write_bytes_to_buf(out_buf: *mut u8, out_cap: usize, bytes: &[u8]) -> i32 {
    if out_buf.is_null() || out_cap == 0 {
        return -1;
    }
    if bytes.len() > out_cap {
        return -10;
    }
    if !bytes.is_empty() {
        let dst = slice::from_raw_parts_mut(out_buf, bytes.len());
        dst.copy_from_slice(bytes);
    }
    bytes.len() as i32
}

#[no_mangle]
pub unsafe extern "C" fn emu_ra_set_next_system(system: *const c_char) {
    if let Some(sys) = cstr_to_string(system) {
        crate::set_next_system(sys);
    }
}

#[no_mangle]
pub unsafe extern "C" fn emu_ra_login_password(
    username: *const c_char,
    password: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    let (Some(u), Some(p)) = (cstr_to_string(username), cstr_to_string(password)) else {
        return -1;
    };
    match crate::ra_login_with_password(u, p) {
        Ok(json) => write_bytes_to_buf(out_buf, out_cap, json.as_bytes()),
        Err(err) => {
            let _ = write_bytes_to_buf(out_buf, out_cap, err.as_bytes());
            -2
        }
    }
}

#[no_mangle]
pub unsafe extern "C" fn emu_ra_login_token(
    username: *const c_char,
    token: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    let (Some(u), Some(t)) = (cstr_to_string(username), cstr_to_string(token)) else {
        return -1;
    };
    match crate::ra_login_with_token(u, t) {
        Ok(json) => write_bytes_to_buf(out_buf, out_cap, json.as_bytes()),
        Err(err) => {
            let _ = write_bytes_to_buf(out_buf, out_cap, err.as_bytes());
            -2
        }
    }
}

#[no_mangle]
pub extern "C" fn emu_ra_logout() {
    crate::ra_logout();
}

#[no_mangle]
pub unsafe extern "C" fn emu_ra_user_info(out_buf: *mut u8, out_cap: usize) -> i32 {
    match crate::ra_get_user_info() {
        Some(json) => write_bytes_to_buf(out_buf, out_cap, json.as_bytes()),
        None => 0,
    }
}

#[no_mangle]
pub extern "C" fn emu_ra_set_hardcore(enabled: i32) {
    crate::ra_set_hardcore(enabled != 0);
}

#[no_mangle]
pub unsafe extern "C" fn emu_ra_game_summary(out_buf: *mut u8, out_cap: usize) -> i32 {
    match crate::ra_get_game_summary() {
        Some(json) => write_bytes_to_buf(out_buf, out_cap, json.as_bytes()),
        None => 0,
    }
}

#[no_mangle]
pub unsafe extern "C" fn emu_ra_poll_events(out_buf: *mut u8, out_cap: usize) -> i32 {
    let json = crate::ra_poll_events();
    write_bytes_to_buf(out_buf, out_cap, json.as_bytes())
}

#[no_mangle]
pub unsafe extern "C" fn emu_ra_preview_game(
    system: *const c_char,
    rom_path: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    let (Some(sys), Some(rom)) = (cstr_to_string(system), cstr_to_string(rom_path)) else {
        return -1;
    };
    match crate::ra_preview_game(sys, rom) {
        Ok(json) => write_bytes_to_buf(out_buf, out_cap, json.as_bytes()),
        Err(err) => {
            let _ = write_bytes_to_buf(out_buf, out_cap, err.as_bytes());
            -2
        }
    }
}

#[no_mangle]
pub unsafe extern "C" fn emu_switch_get_firmware_version(
    cores_dir: *const c_char,
    system_dir: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    let (Some(cores), Some(sys)) = (cstr_to_string(cores_dir), cstr_to_string(system_dir)) else {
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
}

#[no_mangle]
pub unsafe extern "C" fn emu_switch_install_firmware(
    cores_dir: *const c_char,
    system_dir: *const c_char,
    source_path: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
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
}

/// Diagnostica requisitos de BIOS/firmware para um core (ex: `ue_ps3`, `ue_vita`, `ue_wiiu`)
/// e grava o JSON `CoreFirmwareDiagnostic` em `out_buf`.
#[no_mangle]
pub unsafe extern "C" fn emu_diagnose_core_firmware(
    core_id: *const c_char,
    system_dir: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    let (Some(id), Some(sys)) = (cstr_to_string(core_id), cstr_to_string(system_dir)) else {
        return -1;
    };
    let diag = crate::diagnose_core_firmware(id, sys);
    match serde_json::to_string(&diag) {
        Ok(json) => write_bytes_to_buf(out_buf, out_cap, json.as_bytes()),
        Err(_) => -2,
    }
}

/// Compacta todos os saves de `save_dir` em um arquivo ZIP em `dest_zip_path`.
/// Retorna a quantidade de arquivos exportados (>= 0), `-1` para ponteiros inválidos, ou `-2` em erro de I/O.
#[no_mangle]
pub unsafe extern "C" fn emu_export_saves_zip(
    save_dir: *const c_char,
    dest_zip_path: *const c_char,
) -> i32 {
    let (Some(src), Some(dst)) = (cstr_to_string(save_dir), cstr_to_string(dest_zip_path)) else {
        return -1;
    };
    match crate::export_saves_zip(src, dst) {
        Ok(count) => count as i32,
        Err(_) => -2,
    }
}
