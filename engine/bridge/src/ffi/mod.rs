//! Exports C-ABI (`extern "C"`) para chamada direta via `dart:ffi` no Flutter (Windows e Android).

#[cfg(target_os = "android")]
pub mod android_jni;
pub mod cores_bios;
pub mod emulation;
pub mod saves_secrets_ra;

#[cfg(target_os = "android")]
pub use android_jni::*;
pub use cores_bios::*;
pub use emulation::*;
pub use saves_secrets_ra::*;

use std::ffi::{c_char, CStr};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::slice;

pub(crate) fn ffi_catch<T, F: FnOnce() -> T>(fallback: T, f: F) -> T {
    catch_unwind(AssertUnwindSafe(f)).unwrap_or(fallback)
}

pub(crate) unsafe fn write_c_message(out_msg: *mut u8, out_cap: usize, msg: &str) {
    if out_msg.is_null() || out_cap == 0 {
        return;
    }
    let bytes = msg.as_bytes();
    let copy_len = bytes.len().min(out_cap.saturating_sub(1));
    if copy_len > 0 {
        let dst = slice::from_raw_parts_mut(out_msg, copy_len);
        dst.copy_from_slice(&bytes[..copy_len]);
    }
    *out_msg.add(copy_len) = 0;
}

pub(crate) unsafe fn cstr_to_string(ptr: *const c_char) -> Option<String> {
    if ptr.is_null() {
        return None;
    }
    CStr::from_ptr(ptr).to_str().ok().map(String::from)
}

pub(crate) unsafe fn write_bytes_to_buf(out_buf: *mut u8, out_cap: usize, bytes: &[u8]) -> i32 {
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ffi_catch_prevents_unwind() {
        let val = ffi_catch(-99, || {
            panic!("simulated panic across FFI");
        });
        assert_eq!(val, -99);
    }

    #[test]
    fn ffi_rejects_null_pointers_and_zero_capacity() {
        unsafe {
            let mut buf = [0u8; 16];
            assert_eq!(emu_get_player_assignments(std::ptr::null_mut(), 16), -1);
            assert_eq!(emu_get_player_assignments(buf.as_mut_ptr(), 0), -1);
            assert_eq!(emu_list_input_devices(std::ptr::null_mut(), 16), -1);
            assert_eq!(emu_list_input_devices(buf.as_mut_ptr(), 0), -1);
            assert_eq!(emu_ra_user_info(std::ptr::null_mut(), 16), -1);
            assert_eq!(emu_ra_user_info(buf.as_mut_ptr(), 0), -1);
            assert_eq!(emu_ra_game_summary(std::ptr::null_mut(), 16), -1);
            assert_eq!(emu_ra_game_summary(buf.as_mut_ptr(), 0), -1);
            assert_eq!(emu_ra_poll_events(std::ptr::null_mut(), 16), -1);
            assert_eq!(emu_ra_poll_events(buf.as_mut_ptr(), 0), -1);
            assert_eq!(
                emu_diagnose_core_firmware(
                    std::ptr::null(),
                    std::ptr::null(),
                    buf.as_mut_ptr(),
                    16
                ),
                -1
            );
            assert_eq!(
                emu_diagnose_core_firmware(
                    std::ptr::null(),
                    std::ptr::null(),
                    buf.as_mut_ptr(),
                    0
                ),
                -1
            );
            assert_eq!(
                emu_fetch_cover(
                    std::ptr::null(),
                    std::ptr::null(),
                    std::ptr::null(),
                    std::ptr::null(),
                    std::ptr::null_mut(),
                    0
                ),
                0
            );
            assert_eq!(
                emu_copy_frame(
                    0,
                    std::ptr::null_mut(),
                    0,
                    std::ptr::null_mut(),
                    std::ptr::null_mut()
                ),
                0
            );
            assert_eq!(emu_import_saves_zip(std::ptr::null(), std::ptr::null()), -1);
            assert_eq!(emu_protect_secret(std::ptr::null(), buf.as_mut_ptr(), 16), -1);
            assert_eq!(
                emu_protect_secret(std::ptr::null(), std::ptr::null_mut(), 16),
                -1
            );
            assert_eq!(emu_protect_secret(std::ptr::null(), buf.as_mut_ptr(), 0), -1);
            assert_eq!(
                emu_unprotect_secret(std::ptr::null(), buf.as_mut_ptr(), 16),
                -1
            );
            assert_eq!(
                emu_unprotect_secret(std::ptr::null(), std::ptr::null_mut(), 16),
                -1
            );
            assert_eq!(
                emu_unprotect_secret(std::ptr::null(), buf.as_mut_ptr(), 0),
                -1
            );
            assert_eq!(emu_set_rewind_enabled(1), 0);
            assert_eq!(emu_rewind_step(), -1);
            let mut strong = 0u16;
            let mut weak = 0u16;
            assert_eq!(emu_poll_rumble(0, std::ptr::null_mut(), &mut weak), -1);
            assert_eq!(emu_poll_rumble(0, &mut strong, std::ptr::null_mut()), -1);
            assert_eq!(
                emu_poll_rumble(0, std::ptr::null_mut(), std::ptr::null_mut()),
                -1
            );
            assert_eq!(emu_poll_rumble(4, &mut strong, &mut weak), -1);
            assert_eq!(emu_get_core_options_json(std::ptr::null_mut(), 16), -1);
            assert_eq!(emu_get_core_options_json(buf.as_mut_ptr(), 0), -1);
            assert_eq!(emu_set_core_option(std::ptr::null(), std::ptr::null()), -1);
            assert_eq!(emu_cheat_set(0, 1, std::ptr::null()), -1);
            assert_eq!(emu_get_recent_logs(std::ptr::null_mut(), 16), -1);
            assert_eq!(emu_get_recent_logs(buf.as_mut_ptr(), 0), -1);
            assert_eq!(emu_log_message(1, std::ptr::null()), -1);
        }
    }
}
