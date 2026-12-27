//! Exports C-ABI para saves ZIP, proteção DPAPI, RetroAchievements, Core Options, Cheats e Logs.

use std::ffi::c_char;

use super::{cstr_to_string, ffi_catch, write_bytes_to_buf};

/// Define o sistema da próxima sessão para identificação no RetroAchievements.
///
/// # Safety
/// `system` deve ser nulo ou uma string C terminada em NUL válida.
#[no_mangle]
pub unsafe extern "C" fn emu_ra_set_next_system(system: *const c_char) {
    ffi_catch((), || {
        if let Some(sys) = cstr_to_string(system) {
            crate::set_next_system(sys);
        }
    });
}

/// Realiza login no RetroAchievements com usuário e senha.
///
/// # Safety
/// `username` e `password` devem ser nulos ou strings C válidas.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_ra_login_password(
    username: *const c_char,
    password: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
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
    })
}

/// Realiza login no RetroAchievements com usuário e token.
///
/// # Safety
/// `username` e `token` devem ser nulos ou strings C válidas.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_ra_login_token(
    username: *const c_char,
    token: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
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
    })
}

#[no_mangle]
pub extern "C" fn emu_ra_logout() {
    ffi_catch((), crate::ra_logout);
}

/// Obtém os dados do usuário autenticado no RetroAchievements em JSON.
///
/// # Safety
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_ra_user_info(out_buf: *mut u8, out_cap: usize) -> i32 {
    ffi_catch(-1, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        match crate::ra_get_user_info() {
            Some(json) => write_bytes_to_buf(out_buf, out_cap, json.as_bytes()),
            None => 0,
        }
    })
}

#[no_mangle]
pub extern "C" fn emu_ra_set_hardcore(enabled: i32) {
    ffi_catch((), || crate::ra_set_hardcore(enabled != 0));
}

/// Obtém o resumo do jogo atual no RetroAchievements em JSON.
///
/// # Safety
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_ra_game_summary(out_buf: *mut u8, out_cap: usize) -> i32 {
    ffi_catch(-1, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        match crate::ra_get_game_summary() {
            Some(json) => write_bytes_to_buf(out_buf, out_cap, json.as_bytes()),
            None => 0,
        }
    })
}

/// Coleta eventos pendentes do RetroAchievements em JSON.
///
/// # Safety
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_ra_poll_events(out_buf: *mut u8, out_cap: usize) -> i32 {
    ffi_catch(-1, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let json = crate::ra_poll_events();
        write_bytes_to_buf(out_buf, out_cap, json.as_bytes())
    })
}

/// Pré-visualiza as conquistas de uma ROM no RetroAchievements.
///
/// # Safety
/// `system` e `rom_path` devem ser nulos ou strings C válidas.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_ra_preview_game(
    system: *const c_char,
    rom_path: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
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
    })
}

/// Compacta todos os saves de `save_dir` em um arquivo ZIP em `dest_zip_path`.
/// Retorna a quantidade de arquivos exportados (>= 0), `-1` para ponteiros inválidos, ou `-2` em erro de I/O.
///
/// # Safety
/// `save_dir` e `dest_zip_path` devem ser nulos ou strings C terminadas em NUL válidas.
#[no_mangle]
pub unsafe extern "C" fn emu_export_saves_zip(
    save_dir: *const c_char,
    dest_zip_path: *const c_char,
) -> i32 {
    ffi_catch(-3, || {
        let (Some(src), Some(dst)) = (cstr_to_string(save_dir), cstr_to_string(dest_zip_path))
        else {
            return -1;
        };
        match crate::export_saves_zip(src, dst) {
            Ok(count) => count as i32,
            Err(_) => -2,
        }
    })
}

/// Restaura saves de um arquivo ZIP em `zip_path` para `save_dir` (com proteção contra Zip Slip e backup prévio).
/// Retorna a quantidade de arquivos importados (>= 0), `-1` para ponteiros inválidos, ou `-2` em erro.
///
/// # Safety
/// `save_dir` e `zip_path` devem ser nulos ou strings C terminadas em NUL válidas.
#[no_mangle]
pub unsafe extern "C" fn emu_import_saves_zip(
    save_dir: *const c_char,
    zip_path: *const c_char,
) -> i32 {
    ffi_catch(-3, || {
        let (Some(dir), Some(zip)) = (cstr_to_string(save_dir), cstr_to_string(zip_path)) else {
            return -1;
        };
        match crate::import_saves_zip(std::path::Path::new(&dir), std::path::Path::new(&zip)) {
            Ok(count) => count as i32,
            Err(_) => -2,
        }
    })
}

/// Protege um segredo UTF-8 usando Windows DPAPI (`CryptProtectData`), gravando o
/// resultado em Base64 UTF-8 em `out_buf`.
/// Retorna a quantidade de bytes gravados (`>= 0`) em sucesso, ou `< 0` em erro
/// (`-1` argumentos inválidos, `-2` falha/indisponível na plataforma, `-3` pânico, `-10` buffer insuficiente).
///
/// # Safety
/// `plain` deve ser nulo ou uma string C terminada em NUL válida.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_protect_secret(
    plain: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let Some(text) = cstr_to_string(plain) else {
            return -1;
        };
        match crate::secret::protect_secret(&text) {
            Ok(cipher_b64) => write_bytes_to_buf(out_buf, out_cap, cipher_b64.as_bytes()),
            Err(_) => -2,
        }
    })
}

/// Desprotege um segredo em Base64 gerado por `emu_protect_secret` usando Windows DPAPI (`CryptUnprotectData`),
/// gravando o texto UTF-8 original em `out_buf`.
/// Retorna a quantidade de bytes gravados (`>= 0`) em sucesso, ou `< 0` em erro
/// (`-1` argumentos inválidos, `-2` falha/indisponível na plataforma, `-3` pânico, `-10` buffer insuficiente).
///
/// # Safety
/// `cipher_b64` deve ser nulo ou uma string C terminada em NUL válida.
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_unprotect_secret(
    cipher_b64: *const c_char,
    out_buf: *mut u8,
    out_cap: usize,
) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let Some(cipher) = cstr_to_string(cipher_b64) else {
            return -1;
        };
        match crate::secret::unprotect_secret(&cipher) {
            Ok(plain) => write_bytes_to_buf(out_buf, out_cap, plain.as_bytes()),
            Err(_) => -2,
        }
    })
}

/// Retorna as opções dinâmicas do core ativo em formato JSON (`CoreOptionEntry[]`), gravando UTF-8 em `out_buf`.
/// Retorna a quantidade de bytes gravados (`>= 0`) em sucesso, `-1` para argumentos inválidos,
/// `-3` em pânico ou `-10` se `out_cap` for insuficiente.
///
/// # Safety
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_get_core_options_json(out_buf: *mut u8, out_cap: usize) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let json = crate::get_core_options_json();
        write_bytes_to_buf(out_buf, out_cap, json.as_bytes())
    })
}

/// Define uma opção dinâmica do core em tempo real e persiste o override em disco.
/// Retorna `0` em sucesso, `-1` se `key` ou `value` for nulo/UTF-8 inválido, `-2` se a chave for vazia, ou `-3` em pânico.
///
/// # Safety
/// `key` e `value` devem ser nulos ou strings C terminadas em NUL válidas.
#[no_mangle]
pub unsafe extern "C" fn emu_set_core_option(key: *const c_char, value: *const c_char) -> i32 {
    ffi_catch(-3, || {
        let (Some(k), Some(v)) = (cstr_to_string(key), cstr_to_string(value)) else {
            return -1;
        };
        if crate::set_core_option(k, v) {
            0
        } else {
            -2
        }
    })
}

/// Reseta todos os cheats ativos na sessão de emulação.
/// Retorna `0` em sucesso, `-2` se não houver sessão ativa, ou `-3` em pânico.
#[no_mangle]
pub extern "C" fn emu_cheat_reset() -> i32 {
    ffi_catch(-3, crate::cheat_reset)
}

/// Aplica (`enabled != 0`) ou desativa (`enabled == 0`) um cheat no índice especificado.
/// Retorna `0` em sucesso, `-1` para ponteiro nulo/UTF-8 inválido, `-2` se não houver sessão ativa,
/// `-3` em pânico, ou `-4` (`HARDCORE_LOCKED`) se RetroAchievements Hardcore estiver ativo e `enabled != 0`.
///
/// # Safety
/// `code` deve ser nulo ou uma string C terminada em NUL válida.
#[no_mangle]
pub unsafe extern "C" fn emu_cheat_set(index: u32, enabled: i32, code: *const c_char) -> i32 {
    ffi_catch(-3, || {
        let Some(code_str) = cstr_to_string(code) else {
            return -1;
        };
        crate::cheat_set(index, enabled != 0, code_str)
    })
}

/// Copia as últimas linhas do ring buffer de logs (até 500 linhas, separadas por `\n`) em UTF-8 para `out_buf`.
/// Retorna a quantidade de bytes gravados (`>= 0`) em sucesso, `-1` para argumentos inválidos,
/// `-3` em pânico ou `-10` se `out_cap` for insuficiente.
///
/// # Safety
/// `out_buf`, se não nulo e `out_cap > 0`, deve apontar para um buffer gravável de ao menos `out_cap` bytes.
#[no_mangle]
pub unsafe extern "C" fn emu_get_recent_logs(out_buf: *mut u8, out_cap: usize) -> i32 {
    ffi_catch(-3, || {
        if out_buf.is_null() || out_cap == 0 {
            return -1;
        }
        let logs = crate::logger::get_recent_logs();
        write_bytes_to_buf(out_buf, out_cap, logs.as_bytes())
    })
}

/// Registra uma mensagem no logger em memória (ring buffer de 500 linhas) e arquivo rotativo.
/// Níveis: `0=DEBUG`, `1=INFO`, `2=WARN`, `3=ERROR`.
/// Retorna `0` em sucesso, `-1` se `msg` for nulo/UTF-8 inválido, ou `-3` em pânico.
///
/// # Safety
/// `msg` deve ser nulo ou uma string C terminada em NUL válida.
#[no_mangle]
pub unsafe extern "C" fn emu_log_message(level: i32, msg: *const c_char) -> i32 {
    ffi_catch(-3, || {
        let Some(text) = cstr_to_string(msg) else {
            return -1;
        };
        crate::logger::log_message(level, &text);
        0
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::ffi::CString;

    #[test]
    fn ffi_cheat_hardcore_lock_returns_minus_4() {
        use std::sync::atomic::Ordering;

        let code = CString::new("7E0010:99").unwrap();
        crate::CHEAT_HARDCORE_TEST_OVERRIDE.store(true, Ordering::SeqCst);
        unsafe {
            assert_eq!(
                emu_cheat_set(0, 1, code.as_ptr()),
                crate::CHEAT_ERR_HARDCORE_LOCKED
            );
            assert_eq!(emu_cheat_set(0, 1, code.as_ptr()), -4);
            // Desativar cheat (enabled == 0) não é bloqueado por Hardcore Lock (sem sessão retorna -2).
            assert_ne!(emu_cheat_set(0, 0, code.as_ptr()), -4);
        }
        crate::CHEAT_HARDCORE_TEST_OVERRIDE.store(false, Ordering::SeqCst);
    }

    #[test]
    fn ffi_log_message_and_get_recent_logs_roundtrip() {
        unsafe {
            let msg = CString::new("fase_c_ffi_log_probe").unwrap();
            assert_eq!(emu_log_message(1, msg.as_ptr()), 0);

            let mut buf = vec![0u8; 65536];
            let written = emu_get_recent_logs(buf.as_mut_ptr(), buf.len());
            assert!(written > 0);
            let text = std::str::from_utf8(&buf[..written as usize]).unwrap();
            assert!(text.contains("fase_c_ffi_log_probe"));
        }
    }

    #[cfg(target_os = "windows")]
    #[test]
    fn ffi_protect_and_unprotect_secret_roundtrip() {
        unsafe {
            let secret = CString::new("ra_secret_token_ffi_test").unwrap();
            let mut cipher_buf = [0u8; 4096];
            let cipher_len =
                emu_protect_secret(secret.as_ptr(), cipher_buf.as_mut_ptr(), cipher_buf.len());
            assert!(cipher_len > 0);

            let cipher_str = std::str::from_utf8(&cipher_buf[..cipher_len as usize]).unwrap();
            let cipher_cstr = CString::new(cipher_str).unwrap();
            let mut plain_buf = [0u8; 4096];
            let plain_len = emu_unprotect_secret(
                cipher_cstr.as_ptr(),
                plain_buf.as_mut_ptr(),
                plain_buf.len(),
            );
            assert_eq!(plain_len as usize, "ra_secret_token_ffi_test".len());
            assert_eq!(
                std::str::from_utf8(&plain_buf[..plain_len as usize]).unwrap(),
                "ra_secret_token_ffi_test"
            );

            // Buffer too small returns -10
            let mut tiny = [0u8; 4];
            assert_eq!(
                emu_protect_secret(secret.as_ptr(), tiny.as_mut_ptr(), tiny.len()),
                -10
            );
        }
    }
}
