//! Proteção de segredos via Windows DPAPI (`CryptProtectData` / `CryptUnprotectData`).
//! Em alvos não-Windows (ex.: Android), retorna erro para que o app utilize o Android Keystore.

#[cfg(any(target_os = "windows", test))]
const B64_TABLE: &[u8; 64] =
    b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

#[cfg(any(target_os = "windows", test))]
fn base64_encode(input: &[u8]) -> String {
    if input.is_empty() {
        return String::new();
    }
    let mut out = String::with_capacity(input.len().div_ceil(3) * 4);
    let (chunks, rem) = input.as_chunks::<3>();
    for chunk in chunks {
        let n = ((chunk[0] as u32) << 16) | ((chunk[1] as u32) << 8) | (chunk[2] as u32);
        out.push(B64_TABLE[((n >> 18) & 0x3F) as usize] as char);
        out.push(B64_TABLE[((n >> 12) & 0x3F) as usize] as char);
        out.push(B64_TABLE[((n >> 6) & 0x3F) as usize] as char);
        out.push(B64_TABLE[(n & 0x3F) as usize] as char);
    }
    match rem.len() {
        1 => {
            let n = (rem[0] as u32) << 16;
            out.push(B64_TABLE[((n >> 18) & 0x3F) as usize] as char);
            out.push(B64_TABLE[((n >> 12) & 0x3F) as usize] as char);
            out.push('=');
            out.push('=');
        }
        2 => {
            let n = ((rem[0] as u32) << 16) | ((rem[1] as u32) << 8);
            out.push(B64_TABLE[((n >> 18) & 0x3F) as usize] as char);
            out.push(B64_TABLE[((n >> 12) & 0x3F) as usize] as char);
            out.push(B64_TABLE[((n >> 6) & 0x3F) as usize] as char);
            out.push('=');
        }
        _ => {}
    }
    out
}

#[cfg(any(target_os = "windows", test))]
fn b64_val(b: u8) -> Option<u8> {
    match b {
        b'A'..=b'Z' => Some(b - b'A'),
        b'a'..=b'z' => Some(b - b'a' + 26),
        b'0'..=b'9' => Some(b - b'0' + 52),
        b'+' => Some(62),
        b'/' => Some(63),
        _ => None,
    }
}

#[cfg(any(target_os = "windows", test))]
fn base64_decode(input: &str) -> Result<Vec<u8>, String> {
    let bytes = input.as_bytes();
    if bytes.is_empty() {
        return Ok(Vec::new());
    }
    if !bytes.len().is_multiple_of(4) {
        return Err("Invalid Base64 length".to_string());
    }
    let mut out = Vec::with_capacity((bytes.len() / 4) * 3);
    let (chunks, _) = bytes.as_chunks::<4>();
    let num_chunks = chunks.len();
    for (idx, chunk) in chunks.iter().enumerate() {
        let is_last = idx + 1 == num_chunks;
        let a = b64_val(chunk[0]).ok_or_else(|| "Invalid Base64 character".to_string())?;
        let b = b64_val(chunk[1]).ok_or_else(|| "Invalid Base64 character".to_string())?;
        if chunk[2] == b'=' {
            if !is_last || chunk[3] != b'=' {
                return Err("Invalid Base64 padding".to_string());
            }
            out.push((a << 2) | (b >> 4));
        } else if chunk[3] == b'=' {
            if !is_last {
                return Err("Invalid Base64 padding".to_string());
            }
            let c = b64_val(chunk[2]).ok_or_else(|| "Invalid Base64 character".to_string())?;
            out.push((a << 2) | (b >> 4));
            out.push((b << 4) | (c >> 2));
        } else {
            let c = b64_val(chunk[2]).ok_or_else(|| "Invalid Base64 character".to_string())?;
            let d = b64_val(chunk[3]).ok_or_else(|| "Invalid Base64 character".to_string())?;
            out.push((a << 2) | (b >> 4));
            out.push((b << 4) | (c >> 2));
            out.push((c << 6) | d);
        }
    }
    Ok(out)
}

#[cfg(target_os = "windows")]
mod imp {
    use std::ffi::c_void;
    use std::ptr;
    use std::slice;

    use super::{base64_decode, base64_encode};

    const CRYPTPROTECT_UI_FORBIDDEN: u32 = 0x1;

    #[repr(C)]
    struct DataBlob {
        cb_data: u32,
        pb_data: *mut u8,
    }

    #[link(name = "crypt32")]
    extern "system" {
        fn CryptProtectData(
            p_data_in: *const DataBlob,
            sz_data_descr: *const u16,
            p_optional_entropy: *const DataBlob,
            pv_reserved: *mut c_void,
            p_prompt_struct: *mut c_void,
            dw_flags: u32,
            p_data_out: *mut DataBlob,
        ) -> i32;

        fn CryptUnprotectData(
            p_data_in: *const DataBlob,
            ppsz_data_descr: *mut *mut u16,
            p_optional_entropy: *const DataBlob,
            pv_reserved: *mut c_void,
            p_prompt_struct: *mut c_void,
            dw_flags: u32,
            p_data_out: *mut DataBlob,
        ) -> i32;
    }

    #[link(name = "kernel32")]
    extern "system" {
        fn LocalFree(h_mem: *mut c_void) -> *mut c_void;
    }

    struct LocalAllocGuard {
        ptr: *mut u8,
        len: usize,
        zero_on_drop: bool,
    }

    impl Drop for LocalAllocGuard {
        fn drop(&mut self) {
            if !self.ptr.is_null() {
                unsafe {
                    if self.zero_on_drop && self.len > 0 {
                        ptr::write_bytes(self.ptr, 0, self.len);
                    }
                    LocalFree(self.ptr as *mut c_void);
                }
            }
        }
    }

    pub fn protect_secret(plain: &str) -> Result<String, String> {
        let plain_bytes = plain.as_bytes();
        let cb_data = u32::try_from(plain_bytes.len())
            .map_err(|_| "Secret exceeds DPAPI maximum size".to_string())?;
        let mut empty_sentinel: u8 = 0;
        let in_blob = DataBlob {
            cb_data,
            pb_data: if plain_bytes.is_empty() {
                &mut empty_sentinel as *mut u8
            } else {
                plain_bytes.as_ptr() as *mut u8
            },
        };
        let mut out_blob = DataBlob {
            cb_data: 0,
            pb_data: ptr::null_mut(),
        };

        let ok = unsafe {
            CryptProtectData(
                &in_blob,
                ptr::null(),
                ptr::null(),
                ptr::null_mut(),
                ptr::null_mut(),
                CRYPTPROTECT_UI_FORBIDDEN,
                &mut out_blob,
            )
        };
        if ok == 0 {
            return Err(format!(
                "CryptProtectData failed: {}",
                std::io::Error::last_os_error()
            ));
        }

        let _guard = LocalAllocGuard {
            ptr: out_blob.pb_data,
            len: out_blob.cb_data as usize,
            zero_on_drop: false,
        };
        if out_blob.pb_data.is_null() || out_blob.cb_data == 0 {
            return Err("CryptProtectData returned empty buffer".to_string());
        }
        let cipher_bytes =
            unsafe { slice::from_raw_parts(out_blob.pb_data, out_blob.cb_data as usize) };
        Ok(base64_encode(cipher_bytes))
    }

    pub fn unprotect_secret(cipher_b64: &str) -> Result<String, String> {
        let trimmed = cipher_b64.trim();
        if trimmed.is_empty() {
            return Err("Empty ciphertext".to_string());
        }
        let cipher_bytes = base64_decode(trimmed)?;
        if cipher_bytes.is_empty() {
            return Err("Empty decoded ciphertext".to_string());
        }
        let cb_data = u32::try_from(cipher_bytes.len())
            .map_err(|_| "Ciphertext exceeds DPAPI maximum size".to_string())?;
        let in_blob = DataBlob {
            cb_data,
            pb_data: cipher_bytes.as_ptr() as *mut u8,
        };
        let mut out_blob = DataBlob {
            cb_data: 0,
            pb_data: ptr::null_mut(),
        };

        let ok = unsafe {
            CryptUnprotectData(
                &in_blob,
                ptr::null_mut(),
                ptr::null(),
                ptr::null_mut(),
                ptr::null_mut(),
                CRYPTPROTECT_UI_FORBIDDEN,
                &mut out_blob,
            )
        };
        if ok == 0 {
            return Err(format!(
                "CryptUnprotectData failed: {}",
                std::io::Error::last_os_error()
            ));
        }

        let _guard = LocalAllocGuard {
            ptr: out_blob.pb_data,
            len: out_blob.cb_data as usize,
            zero_on_drop: true,
        };
        if out_blob.cb_data == 0 {
            return Ok(String::new());
        }
        if out_blob.pb_data.is_null() {
            return Err("CryptUnprotectData returned null buffer".to_string());
        }
        let plain_bytes =
            unsafe { slice::from_raw_parts(out_blob.pb_data, out_blob.cb_data as usize) };
        String::from_utf8(plain_bytes.to_vec())
            .map_err(|e| format!("Decrypted secret is not valid UTF-8: {e}"))
    }
}

#[cfg(not(target_os = "windows"))]
mod imp {
    pub fn protect_secret(_plain: &str) -> Result<String, String> {
        Err("DPAPI unavailable on this platform".to_string())
    }

    pub fn unprotect_secret(_cipher_b64: &str) -> Result<String, String> {
        Err("DPAPI unavailable on this platform".to_string())
    }
}

pub use imp::{protect_secret, unprotect_secret};

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn base64_roundtrip_and_invalid_input() {
        for sample in [
            b"".as_slice(),
            b"a",
            b"ab",
            b"abc",
            b"abcd",
            b"UniversalEmu::DPAPI::Test::1234567890",
        ] {
            let encoded = base64_encode(sample);
            let decoded = base64_decode(&encoded).unwrap();
            assert_eq!(decoded, sample);
        }
        assert!(base64_decode("abc").is_err());
        assert!(base64_decode("!!!!").is_err());
        assert!(base64_decode("ab=a").is_err());
        assert!(base64_decode("a===aaaa").is_err());
    }

    #[cfg(target_os = "windows")]
    #[test]
    fn dpapi_roundtrip_encrypts_and_decrypts_utf8_secrets() {
        let samples = [
            "",
            "ra-token-abc-123",
            r#"{"username":"retro_player","token":"s3cr3t-t0k3n-!@#$%^&*()_+"}"#,
            "UTF-8 acentuação e emoji 🎮",
        ];
        for plain in samples {
            let cipher = protect_secret(plain).expect("protect_secret should succeed");
            assert!(!cipher.is_empty());
            if !plain.is_empty() {
                assert!(!cipher.contains(plain));
            }
            let restored = unprotect_secret(&cipher).expect("unprotect_secret should succeed");
            assert_eq!(restored, plain);
        }
    }

    #[cfg(target_os = "windows")]
    #[test]
    fn dpapi_rejects_invalid_and_corrupted_inputs() {
        assert!(unprotect_secret("").is_err());
        assert!(unprotect_secret("   ").is_err());
        assert!(unprotect_secret("not-valid-base64!!!").is_err());
        assert!(unprotect_secret("YWJjZA==").is_err());

        let valid = protect_secret("secret-value").unwrap();
        let mut raw = base64_decode(&valid).unwrap();
        let last = raw.len() - 1;
        raw[last] ^= 0xFF;
        let tampered = base64_encode(&raw);
        assert!(unprotect_secret(&tampered).is_err());
    }
}
