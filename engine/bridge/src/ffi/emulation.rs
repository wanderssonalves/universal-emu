//! Exports C-ABI do ciclo de vida da emulação, entrada, áudio, save states e framebuffer.

use std::ffi::c_char;
use std::slice;

use super::{cstr_to_string, ffi_catch, write_c_message};

/// Inicia uma sessão de emulação libretro.
///
/// # Safety
/// Os ponteiros `core_path`, `rom_path`, `system_dir` e `save_dir` devem ser nulos
/// ou strings C terminadas em NUL válidas durante a chamada.
#[no_mangle]
pub unsafe extern "C" fn emu_start(
    core_path: *const c_char,
    rom_path: *const c_char,
    system_dir: *const c_char,
    save_dir: *const c_char,
) -> i32 {
    ffi_catch(-3, || {
        emu_start_with_error(
            core_path,
            rom_path,
            system_dir,
            save_dir,
            std::ptr::null_mut(),
            0,
        )
    })
}

/// Inicia uma sessão de emulação libretro gravando eventual mensagem de erro em `out_msg`.
///
/// # Safety
/// Os ponteiros de entrada devem ser nulos ou strings C terminadas em NUL válidas.
/// Se `out_msg` não for nulo e `out_cap > 0`, `out_msg` deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_start_with_error(
    core_path: *const c_char,
    rom_path: *const c_char,
    system_dir: *const c_char,
    save_dir: *const c_char,
    out_msg: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        write_c_message(out_msg, out_cap, "");
        let (Some(c), Some(r), Some(sys), Some(sav)) = (
            cstr_to_string(core_path),
            cstr_to_string(rom_path),
            cstr_to_string(system_dir),
            cstr_to_string(save_dir),
        ) else {
            return -1;
        };

        let core_id = std::path::Path::new(&c)
            .file_stem()
            .and_then(|stem| stem.to_str())
            .map(|stem| stem.trim_end_matches("_libretro").to_ascii_lowercase());
        match crate::start_emulation(c, r, sys.clone(), sav) {
            Ok(()) => 0,
            Err(error) => {
                if !out_msg.is_null() && out_cap > 0 {
                    if core_id.as_deref() == Some("mednafen_saturn")
                        && !["mpr-17933.bin", "sega_101.bin"]
                            .iter()
                            .any(|file| std::path::Path::new(&sys).join(file).is_file())
                    {
                        write_c_message(
                            out_msg,
                            out_cap,
                            &format!(
                                "BIOS do Saturn ausente em '{sys}'. Use mpr-17933.bin para EUA/Europa ou sega_101.bin para Japão."
                            ),
                        );
                        return -2;
                    }
                    if let Some(id @ ("pcsx2" | "lrps2")) = core_id.as_deref() {
                        let diagnostic = crate::diagnose_core_firmware(id.to_string(), sys);
                        if !diagnostic.ready {
                            write_c_message(out_msg, out_cap, &diagnostic.message);
                            return -2;
                        }
                    }
                    write_c_message(out_msg, out_cap, &error);
                }
                -2
            }
        }
    })
}

#[no_mangle]
pub extern "C" fn emu_stop() {
    ffi_catch((), crate::stop_emulation);
}

#[no_mangle]
pub extern "C" fn emu_pause() {
    ffi_catch((), crate::pause_emulation);
}

#[no_mangle]
pub extern "C" fn emu_resume() {
    ffi_catch((), crate::resume_emulation);
}

#[no_mangle]
pub extern "C" fn emu_reset() {
    ffi_catch((), crate::reset_emulation);
}

#[no_mangle]
pub extern "C" fn emu_send_input(port: u32, bitmask: u16) {
    ffi_catch((), || crate::send_input(port as usize, bitmask));
}

fn clamp_analog_axis(v: f32) -> i16 {
    if v.is_nan() {
        return 0;
    }
    (v.clamp(-1.0, 1.0) * 32767.0).round() as i16
}

/// Atualiza os eixos analógicos (`lx, ly, rx, ry` em `-1.0..=1.0`) da porta especificada (`0..4`).
/// Retorna `0` em sucesso ou `-1` se a porta for inválida.
#[no_mangle]
pub extern "C" fn emu_send_analog(port: u32, lx: f32, ly: f32, rx: f32, ry: f32) -> i32 {
    ffi_catch(-1, || {
        if port >= 4 {
            return -1;
        }
        crate::send_analog(
            port as usize,
            clamp_analog_axis(lx),
            clamp_analog_axis(ly),
            clamp_analog_axis(rx),
            clamp_analog_axis(ry),
        );
        0
    })
}

/// Lê a intensidade atual de vibração (`strong` e `weak`, `0..=65535`) da porta (`0..4`).
/// Retorna `0` em sucesso ou `-1` se a porta for inválida ou algum ponteiro for nulo.
///
/// # Safety
/// `out_strong` e `out_weak` devem ser nulos (caso em que retorna `-1`) ou apontar para
/// posições `u16` válidas e graváveis durante a chamada.
#[no_mangle]
pub unsafe extern "C" fn emu_poll_rumble(
    port: u32,
    out_strong: *mut u16,
    out_weak: *mut u16,
) -> i32 {
    ffi_catch(-1, || {
        if port >= 4 || out_strong.is_null() || out_weak.is_null() {
            return -1;
        }
        let (strong, weak) = crate::poll_rumble(port as usize);
        *out_strong = strong;
        *out_weak = weak;
        0
    })
}

#[no_mangle]
pub extern "C" fn emu_set_volume(volume: f32) {
    ffi_catch((), || crate::set_volume(volume));
}

#[no_mangle]
pub extern "C" fn emu_set_fast_forward(multiplier: f32) {
    ffi_catch((), || crate::set_fast_forward(multiplier));
}

/// Executa um passo de Rewind (retorna `0` em sucesso, `-1` se indisponível/hardcore/vazio).
#[no_mangle]
pub extern "C" fn emu_rewind_step() -> i32 {
    ffi_catch(-1, || if crate::rewind_step() { 0 } else { -1 })
}

/// Habilita (`enabled != 0`) ou desabilita (`enabled == 0`) a captura de snapshots para Rewind.
/// Retorna `0` em sucesso ou `-1` em erro interno.
#[no_mangle]
pub extern "C" fn emu_set_rewind_enabled(enabled: i32) -> i32 {
    ffi_catch(-1, || {
        crate::set_rewind_enabled(enabled != 0);
        0
    })
}

#[no_mangle]
pub extern "C" fn emu_swap_disc(disc_index: u32) {
    ffi_catch((), || crate::swap_disc(disc_index));
}

#[no_mangle]
pub extern "C" fn emu_set_switch_mode(docked: i32, controller_profile: u32) {
    ffi_catch((), || {
        crate::set_switch_mode(docked != 0, controller_profile);
    });
}

#[no_mangle]
pub extern "C" fn emu_trigger_shake_or_touch(shake: i32, touch: i32) {
    ffi_catch((), || {
        crate::trigger_shake_or_touch(shake != 0, touch != 0);
    });
}

/// Atualiza o estado contínuo da Stylus / Touchscreen (`x, y` em `-32767..=32767`).
#[no_mangle]
pub extern "C" fn emu_set_pointer(pressed: i32, x: i16, y: i16) {
    ffi_catch((), || {
        crate::set_pointer(pressed != 0, x, y);
    });
}

#[no_mangle]
pub extern "C" fn emu_set_hw_accel(enabled: i32) {
    ffi_catch((), || {
        libretro_host::callbacks::set_hw_accel_n64_psp(enabled != 0);
    });
}

/// Define a escala de resolução interna para um core específico.
///
/// # Safety
/// `core_id` deve ser nulo ou uma string C terminada em NUL válida.
#[no_mangle]
pub unsafe extern "C" fn emu_set_core_resolution(core_id: *const c_char, scale: u32) -> i32 {
    ffi_catch(-1, || {
        let Some(id) = cstr_to_string(core_id) else {
            return -1;
        };
        libretro_host::callbacks::set_core_resolution(&id, scale);
        0
    })
}

/// Define o modo de Smart Readback / Auto-Frameskip (`0=off`, `1=smart`, `2=aggressive`).
#[no_mangle]
pub extern "C" fn emu_set_auto_frameskip(mode: u32) -> i32 {
    ffi_catch(-1, || {
        libretro_host::session::set_auto_frameskip_mode(mode);
        0
    })
}

/// Define o alvo dinâmico do buffer de áudio em ms (`32..=180`).
#[no_mangle]
pub extern "C" fn emu_set_audio_buffer_ms(ms: u32) -> i32 {
    ffi_catch(-1, || {
        libretro_host::audio::set_audio_buffer_ms(ms);
        0
    })
}

/// Lê contadores numéricos lock-free de desempenho do motor (sem JSON nem alocações).
///
/// # Safety
/// Ponteiros não nulos devem apontar para locais válidos e graváveis.
#[no_mangle]
pub unsafe extern "C" fn emu_get_perf_counters(
    out_underruns: *mut u64,
    out_readback_skips: *mut u64,
    out_frame_us: *mut u64,
    out_target_fps_milli: *mut u32,
) -> i32 {
    ffi_catch(-1, || {
        if !out_underruns.is_null() {
            *out_underruns = libretro_host::audio::audio_underruns();
        }
        if !out_readback_skips.is_null() {
            *out_readback_skips = libretro_host::session::readback_skip_total();
        }
        if !out_frame_us.is_null() {
            *out_frame_us = libretro_host::session::last_frame_time_us();
        }
        if !out_target_fps_milli.is_null() {
            let fps = libretro_host::callbacks::current_fps();
            *out_target_fps_milli = (fps * 1000.0).round().clamp(1000.0, 240000.0) as u32;
        }
        0
    })
}

/// Retorna as atribuições de controles por porta em JSON.
///
/// # Safety
/// Se `out_json` não for nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_get_player_assignments(out_json: *mut u8, out_cap: usize) -> i32 {
    ffi_catch(-1, || {
        if out_json.is_null() || out_cap == 0 {
            return -1;
        }
        let assignments = libretro_host::winmm_pad::get_player_assignments();
        let mut map = serde_json::Map::new();
        for (port, name) in assignments.iter().enumerate() {
            map.insert(
                port.to_string(),
                serde_json::Value::String(name.clone().unwrap_or_default()),
            );
        }
        let json = serde_json::Value::Object(map).to_string();
        write_c_message(out_json, out_cap, &json);
        json.len().min(out_cap.saturating_sub(1)) as i32
    })
}

/// Atribui um dispositivo de entrada a uma porta de jogador (`0..4`).
///
/// # Safety
/// `device_name` deve ser nulo ou uma string C terminada em NUL válida.
#[no_mangle]
pub unsafe extern "C" fn emu_set_player_assignment(port: u32, device_name: *const c_char) -> i32 {
    ffi_catch(-1, || {
        if port >= 4 {
            return -1;
        }
        let name = if device_name.is_null() {
            None
        } else {
            cstr_to_string(device_name)
        };
        match libretro_host::winmm_pad::set_player_assignment(port, name.as_deref()) {
            Ok(()) => 0,
            Err(_) => -2,
        }
    })
}

/// Lista os dispositivos de entrada conectados em formato JSON.
///
/// # Safety
/// Se `out_json` não for nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_list_input_devices(out_json: *mut u8, out_cap: usize) -> i32 {
    ffi_catch(-1, || {
        if out_json.is_null() || out_cap == 0 {
            return -1;
        }
        let devs = libretro_host::winmm_pad::list_connected_devices();
        let items: Vec<serde_json::Value> = devs
            .into_iter()
            .map(|(port, name)| serde_json::json!({ "port": port, "name": name }))
            .collect();
        let json = serde_json::to_string(&items).unwrap_or_else(|_| "[]".to_string());
        write_c_message(out_json, out_cap, &json);
        items.len() as i32
    })
}

#[no_mangle]
pub extern "C" fn emu_poll_port_gamepad(port: u32) -> u32 {
    ffi_catch(0, || {
        let p = libretro_host::winmm_pad::poll_winmm_pad(port);
        if p.connected {
            0x1_0000u32 | (p.bitmask as u32)
        } else {
            0
        }
    })
}

/// Faz polling dos eixos analógicos da porta especificada (`[lx, ly, rx, ry]`).
///
/// # Safety
/// Se `out_xy` não for nulo, deve apontar para um array gravável de ao menos 4 `f32`.
#[no_mangle]
pub unsafe extern "C" fn emu_poll_port_sticks(port: u32, out_xy: *mut f32) -> i32 {
    ffi_catch(0, || {
        if out_xy.is_null() {
            return 0;
        }
        let p = libretro_host::winmm_pad::poll_winmm_pad(port);
        let out = slice::from_raw_parts_mut(out_xy, 4);
        if p.connected {
            out[0] = p.lx;
            out[1] = p.ly;
            out[2] = p.rx;
            out[3] = p.ry;
            1
        } else {
            out.fill(0.0);
            0
        }
    })
}

/// Faz polling do primeiro gamepad físico conectado para navegação de UI.
/// Bit 31 indica se há ao menos 1 gamepad conectado.
/// Bits 0..11 representam os botões pressionados:
/// 0=B(South), 1=Y(West), 2=Select, 3=Start, 4=Up, 5=Down, 6=Left, 7=Right,
/// 8=A(East), 9=X(North), 10=L1(LeftTrigger), 11=R1(RightTrigger).
#[no_mangle]
pub extern "C" fn emu_poll_ui_gamepad() -> u32 {
    ffi_catch(0, || {
        // Combina TODAS as portas conectadas. Um backend pode expor um controle
        // "fantasma" ocioso em uma porta (XInput/gilrs/WinMM) enquanto o controle
        // real aparece em outra (HID). Ler apenas a primeira porta faria a UI
        // ignorar os botões do controle ativo.
        let ports = libretro_host::winmm_pad::poll_all_ports();
        let mut mask = 0u32;
        let mut connected = false;
        for pad in ports.iter().filter(|pad| pad.connected) {
            connected = true;
            mask |= pad.bitmask as u32;
        }
        if connected {
            (1 << 31) | mask
        } else {
            0
        }
    })
}

/// Retorna a posição atual dos analógicos (`lx, ly, rx, ry` em -1.0..1.0) para visualização ao vivo.
///
/// # Safety
/// `out_lx`, `out_ly`, `out_rx` e `out_ry`, quando não nulos, devem apontar para `f32` graváveis.
#[no_mangle]
pub unsafe extern "C" fn emu_poll_ui_sticks(
    out_lx: *mut f32,
    out_ly: *mut f32,
    out_rx: *mut f32,
    out_ry: *mut f32,
) -> i32 {
    ffi_catch(0, || {
        if out_lx.is_null() || out_ly.is_null() || out_rx.is_null() || out_ry.is_null() {
            return 0;
        }
        let ports = libretro_host::winmm_pad::poll_all_ports();
        // Escolhe a porta com maior deflexão para o preview refletir o controle
        // que o jogador está realmente usando, mesmo que exista um pad ocioso
        // enumerado antes dele.
        let mut best: Option<&libretro_host::winmm_pad::PadSnapshot> = None;
        let mut best_mag = -1.0f32;
        for pad in ports.iter().filter(|pad| pad.connected) {
            let mag = pad
                .lx
                .abs()
                .max(pad.ly.abs())
                .max(pad.rx.abs())
                .max(pad.ry.abs());
            if mag > best_mag {
                best_mag = mag;
                best = Some(pad);
            }
        }
        if let Some(pad) = best {
            *out_lx = pad.lx;
            *out_ly = pad.ly;
            *out_rx = pad.rx;
            *out_ry = pad.ry;
            return 1;
        }
        *out_lx = 0.0;
        *out_ly = 0.0;
        *out_rx = 0.0;
        *out_ry = 0.0;
        0
    })
}

/// Enfileira um comando assíncrono de save state.
///
/// # Safety
/// `path` deve ser nulo ou uma string C terminada em NUL válida.
#[no_mangle]
pub unsafe extern "C" fn emu_save_state(path: *const c_char) {
    ffi_catch((), || {
        if let Some(p) = cstr_to_string(path) {
            crate::save_state(p);
        }
    });
}

/// Enfileira um comando assíncrono de load state.
///
/// # Safety
/// `path` deve ser nulo ou uma string C terminada em NUL válida.
#[no_mangle]
pub unsafe extern "C" fn emu_load_state(path: *const c_char) {
    ffi_catch((), || {
        if let Some(p) = cstr_to_string(path) {
            crate::load_state(p);
        }
    });
}

/// Retorna `1` se a sessão ativa suporta Save States (`retro_serialize_size() > 0`), ou `0` caso contrário.
#[no_mangle]
pub extern "C" fn emu_can_save_state() -> i32 {
    ffi_catch(0, || if crate::can_save_state() { 1 } else { 0 })
}

/// Retorna o `session_id` (> 0) da sessão ativa, ou `0` se não houver sessão ativa.
#[no_mangle]
pub extern "C" fn emu_current_session_id() -> u64 {
    ffi_catch(0, crate::current_session_id)
}

/// Salva o estado de forma confirmada (síncrona com timeout) e atômica.
/// Retorno: `0=Ok`, `2=Unsupported`, `3=DiskError`, `4=IncompatibleState`,
/// `5=SessionClosed`, `6=CoreFailed`, `7=Timeout`, `-1=InvalidArgs`.
///
/// # Safety
/// `path` deve ser nulo ou string C válida. `out_op_id`, se não nulo, deve apontar para um `u64` gravável.
/// `out_msg`, se não nulo e `out_msg_cap > 0`, deve apontar para um buffer gravável de ao menos `out_msg_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_save_state_ex(
    path: *const c_char,
    expected_session_id: u64,
    timeout_ms: u32,
    out_op_id: *mut u64,
    out_msg: *mut u8,
    out_msg_cap: usize,
) -> i32 {
    ffi_catch(libretro_host::StateOpStatus::CoreFailed.as_i32(), || {
        let Some(p) = cstr_to_string(path) else {
            write_c_message(out_msg, out_msg_cap, "Caminho de save state inválido.");
            return -1;
        };
        let res = crate::save_state_confirmed(p, expected_session_id, timeout_ms);
        if !out_op_id.is_null() {
            *out_op_id = res.op_id;
        }
        write_c_message(out_msg, out_msg_cap, &res.message);
        res.status.as_i32()
    })
}

/// Carrega o estado de forma confirmada (síncrona com timeout) e validada.
/// Retorno: `0=Ok`, `2=Unsupported`, `3=DiskError`, `4=IncompatibleState`,
/// `5=SessionClosed`, `6=CoreFailed`, `7=Timeout`, `-1=InvalidArgs`.
///
/// # Safety
/// `path` deve ser nulo ou string C válida. `out_op_id`, se não nulo, deve apontar para um `u64` gravável.
/// `out_msg`, se não nulo e `out_msg_cap > 0`, deve apontar para um buffer gravável de ao menos `out_msg_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_load_state_ex(
    path: *const c_char,
    expected_session_id: u64,
    timeout_ms: u32,
    out_op_id: *mut u64,
    out_msg: *mut u8,
    out_msg_cap: usize,
) -> i32 {
    ffi_catch(libretro_host::StateOpStatus::CoreFailed.as_i32(), || {
        let Some(p) = cstr_to_string(path) else {
            write_c_message(out_msg, out_msg_cap, "Caminho de save state inválido.");
            return -1;
        };
        let res = crate::load_state_confirmed(p, expected_session_id, timeout_ms);
        if !out_op_id.is_null() {
            *out_op_id = res.op_id;
        }
        write_c_message(out_msg, out_msg_cap, &res.message);
        res.status.as_i32()
    })
}

fn copy_frame_pixels_upright(
    src: &[u8],
    width: u32,
    height: u32,
    bottom_left_origin: bool,
    dst: &mut [u8],
) {
    let row_bytes = (width as usize).saturating_mul(4);
    let h = height as usize;
    let total_bytes = row_bytes.saturating_mul(h);
    if bottom_left_origin
        && row_bytes > 0
        && h > 0
        && src.len() >= total_bytes
        && dst.len() >= total_bytes
    {
        for y in 0..h {
            let src_off = (h - 1 - y) * row_bytes;
            let dst_off = y * row_bytes;
            dst[dst_off..dst_off + row_bytes]
                .copy_from_slice(&src[src_off..src_off + row_bytes]);
        }
    } else {
        let copy_len = src.len().min(dst.len());
        dst[..copy_len].copy_from_slice(&src[..copy_len]);
    }
}

/// Copia o último framebuffer RGBA8888 para `out_buf` se `frame_id != last_frame_id`.
/// Quando `fb.bottom_left_origin` é `true`, inverte as linhas verticalmente em passagem única
/// diretamente para `out_buf`, garantindo imagem sempre orientada `top-left` sem custo extra na thread de emulação.
/// Retorna o novo `frame_id` (> 0) em caso de atualização, ou `0` se não houver frame novo.
///
/// # Safety
/// `out_buf` deve apontar para um buffer gravável de ao menos `out_cap` bytes (quando não nulo).
/// `out_width` e `out_height`, quando não nulos, devem apontar para `u32` graváveis.
#[no_mangle]
pub unsafe extern "C" fn emu_copy_frame(
    last_frame_id: u64,
    out_buf: *mut u8,
    out_cap: usize,
    out_width: *mut u32,
    out_height: *mut u32,
) -> u64 {
    ffi_catch(0, || {
        if out_buf.is_null() || out_width.is_null() || out_height.is_null() {
            return 0;
        }
        crate::with_latest_frame(|fb| {
            if fb.frame_id == 0 || fb.frame_id == last_frame_id {
                return 0;
            }
            // O Flutter usa as dimensões para ampliar o buffer e tentar de novo.
            if out_cap == 0 || fb.pixels_rgba.len() > out_cap {
                *out_width = fb.width;
                *out_height = fb.height;
                return 0;
            }

            if !fb.pixels_rgba.is_empty() {
                let dst = slice::from_raw_parts_mut(out_buf, fb.pixels_rgba.len());
                copy_frame_pixels_upright(
                    &fb.pixels_rgba,
                    fb.width,
                    fb.height,
                    fb.bottom_left_origin,
                    dst,
                );
            }
            *out_width = fb.width;
            *out_height = fb.height;
            fb.frame_id
        })
        .unwrap_or(0)
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::ffi::CString;

    #[test]
    fn ffi_save_and_load_state_ex_handle_closed_session_and_null_path() {
        unsafe {
            assert_eq!(emu_can_save_state(), 0);
            assert_eq!(emu_current_session_id(), 0);

            let mut op_id: u64 = 0;
            let mut msg = [0u8; 256];
            let rc_null = emu_save_state_ex(
                std::ptr::null(),
                0,
                500,
                &mut op_id,
                msg.as_mut_ptr(),
                msg.len(),
            );
            assert_eq!(rc_null, -1);

            let path = CString::new("slot1.state").unwrap();
            let rc_closed = emu_save_state_ex(
                path.as_ptr(),
                0,
                500,
                &mut op_id,
                msg.as_mut_ptr(),
                msg.len(),
            );
            assert_eq!(
                rc_closed,
                libretro_host::StateOpStatus::SessionClosed.as_i32()
            );
            assert!(op_id > 0);
        }
    }

    #[test]
    fn ffi_send_analog_clamping_and_port_validation() {
        assert_eq!(clamp_analog_axis(0.0), 0);
        assert_eq!(clamp_analog_axis(1.0), 32767);
        assert_eq!(clamp_analog_axis(-1.0), -32767);
        assert_eq!(clamp_analog_axis(2.5), 32767);
        assert_eq!(clamp_analog_axis(-99.0), -32767);
        assert_eq!(clamp_analog_axis(f32::INFINITY), 32767);
        assert_eq!(clamp_analog_axis(f32::NEG_INFINITY), -32767);
        assert_eq!(clamp_analog_axis(f32::NAN), 0);
        assert_eq!(clamp_analog_axis(0.5), 16384);
        assert_eq!(clamp_analog_axis(-0.5), -16384);

        assert_eq!(emu_send_analog(0, 1.5, -1.5, 0.25, -0.25), 0);
        assert_eq!(emu_send_analog(3, 0.0, 0.0, 0.0, 0.0), 0);
        assert_eq!(emu_send_analog(4, 0.0, 0.0, 0.0, 0.0), -1);
    }

    #[test]
    fn ffi_poll_rumble_reads_and_clears_port_state() {
        libretro_host::callbacks::clear_all_rumble();
        unsafe {
            assert!(libretro_host::callbacks::rumble_set_state(
                1,
                libretro_host::ffi_types::RETRO_RUMBLE_STRONG,
                50000,
            ));
            assert!(libretro_host::callbacks::rumble_set_state(
                1,
                libretro_host::ffi_types::RETRO_RUMBLE_WEAK,
                25000,
            ));
            let mut strong = 0u16;
            let mut weak = 0u16;
            assert_eq!(emu_poll_rumble(1, &mut strong, &mut weak), 0);
            assert_eq!(strong, 50000);
            assert_eq!(weak, 25000);

            libretro_host::callbacks::clear_all_rumble();
            assert_eq!(emu_poll_rumble(1, &mut strong, &mut weak), 0);
            assert_eq!(strong, 0);
            assert_eq!(weak, 0);
        }
    }

    #[test]
    fn copy_frame_pixels_upright_handles_top_left_and_bottom_left_single_pass() {
        // 2x3 image:
        // row 0: [1,1,1,255, 2,2,2,255]
        // row 1: [3,3,3,255, 4,4,4,255]
        // row 2: [5,5,5,255, 6,6,6,255]
        let src: Vec<u8> = vec![
            1, 1, 1, 255, 2, 2, 2, 255, // row 0
            3, 3, 3, 255, 4, 4, 4, 255, // row 1
            5, 5, 5, 255, 6, 6, 6, 255, // row 2
        ];
        let mut dst_top_left = vec![0u8; src.len()];
        copy_frame_pixels_upright(&src, 2, 3, false, &mut dst_top_left);
        assert_eq!(dst_top_left, src);

        let mut dst_bottom_left = vec![0u8; src.len()];
        copy_frame_pixels_upright(&src, 2, 3, true, &mut dst_bottom_left);
        let expected_flipped: Vec<u8> = vec![
            5, 5, 5, 255, 6, 6, 6, 255, // row 2 -> dst row 0
            3, 3, 3, 255, 4, 4, 4, 255, // row 1 -> dst row 1
            1, 1, 1, 255, 2, 2, 2, 255, // row 0 -> dst row 2
        ];
        assert_eq!(dst_bottom_left, expected_flipped);
    }
}
