//! Leitura direta de controles HID no Windows (DualShock 4 por Bluetooth/USB).
//!
//! Motivo: o DualShock 4 conectado por Bluetooth NÃO é exposto ao XInput
//! (`XInputGetState` retorna 1167), não é servido por `joyGetPosEx` no WinMM
//! (`JOYERR_PARMS`) e, em muitos drivers, também não aparece no
//! Windows.Gaming.Input (`RawGameControllers`/`Gamepads` = 0). O único caminho
//! confiável é abrir a coleção HID "Game Pad" (Usage Page 0x01, Usage 0x05) e
//! ler os input reports diretamente.
//!
//! Um thread gerencia a enumeração/reconexão e um thread por controle lê os
//! relatórios (leitura bloqueante, sem busy-wait). O polling apenas copia o
//! último snapshot.

#![cfg(target_os = "windows")]

use std::ffi::c_void;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, OnceLock};
use std::thread;
use std::time::Duration;

use crate::ffi_types::*;
use crate::winmm_pad::PadSnapshot;

type Handle = *mut c_void;
type HDevInfo = isize;
const INVALID_HANDLE_VALUE: Handle = -1isize as Handle;

const GENERIC_READ: u32 = 0x8000_0000;
const FILE_SHARE_READ: u32 = 0x0000_0001;
const FILE_SHARE_WRITE: u32 = 0x0000_0002;
const OPEN_EXISTING: u32 = 3;
const DIGCF_PRESENT: u32 = 0x0000_0002;
const DIGCF_DEVICEINTERFACE: u32 = 0x0000_0010;
const HIDP_STATUS_SUCCESS: i32 = 0x0011_0000;

const SONY_VENDOR_ID: u16 = 0x054C;
const DS4_PIDS: [u16; 2] = [0x05C4, 0x09CC];

#[repr(C)]
#[derive(Clone, Copy, Default)]
struct Guid {
    data1: u32,
    data2: u16,
    data3: u16,
    data4: [u8; 8],
}

#[repr(C)]
struct SpDeviceInterfaceData {
    cb_size: u32,
    interface_class_guid: Guid,
    flags: u32,
    reserved: usize,
}

#[repr(C)]
struct SpDeviceInterfaceDetail {
    cb_size: u32,
    device_path: [u16; 1],
}

#[repr(C)]
struct HidAttributes {
    size: u32,
    vendor_id: u16,
    product_id: u16,
    version_number: u16,
}

#[repr(C)]
#[derive(Clone, Copy)]
struct HidpCaps {
    usage: u16,
    usage_page: u16,
    input_report_byte_length: u16,
    output_report_byte_length: u16,
    feature_report_byte_length: u16,
    reserved: [u16; 17],
    number_link_collection_nodes: u16,
    number_input_button_caps: u16,
    number_input_value_caps: u16,
    number_input_data_indices: u16,
    number_output_button_caps: u16,
    number_output_value_caps: u16,
    number_output_data_indices: u16,
    number_feature_button_caps: u16,
    number_feature_value_caps: u16,
    number_feature_data_indices: u16,
}

impl Default for HidpCaps {
    fn default() -> Self {
        // SAFETY: HIDP_CAPS é composto apenas por inteiros.
        unsafe { std::mem::zeroed() }
    }
}

#[link(name = "hid")]
extern "system" {
    fn HidD_GetHidGuid(guid: *mut Guid);
    fn HidD_GetAttributes(handle: Handle, attributes: *mut HidAttributes) -> i32;
    fn HidD_GetPreparsedData(handle: Handle, data: *mut *mut c_void) -> i32;
    fn HidD_FreePreparsedData(data: *mut c_void) -> i32;
    fn HidP_GetCaps(data: *mut c_void, caps: *mut HidpCaps) -> i32;
}

#[link(name = "setupapi")]
extern "system" {
    fn SetupDiGetClassDevsW(
        class_guid: *const Guid,
        enumerator: *const u16,
        hwnd_parent: isize,
        flags: u32,
    ) -> HDevInfo;
    fn SetupDiEnumDeviceInterfaces(
        dev_info: HDevInfo,
        dev_info_data: *const c_void,
        class_guid: *const Guid,
        member_index: u32,
        interface_data: *mut SpDeviceInterfaceData,
    ) -> i32;
    fn SetupDiGetDeviceInterfaceDetailW(
        dev_info: HDevInfo,
        interface_data: *const SpDeviceInterfaceData,
        detail: *mut c_void,
        detail_size: u32,
        required_size: *mut u32,
        dev_info_data: *mut c_void,
    ) -> i32;
    fn SetupDiDestroyDeviceInfoList(dev_info: HDevInfo) -> i32;
}

#[link(name = "kernel32")]
extern "system" {
    fn CreateFileW(
        file_name: *const u16,
        desired_access: u32,
        share_mode: u32,
        security_attributes: *const c_void,
        creation_disposition: u32,
        flags_and_attributes: u32,
        template_file: Handle,
    ) -> Handle;
    fn ReadFile(
        handle: Handle,
        buffer: *mut u8,
        bytes_to_read: u32,
        bytes_read: *mut u32,
        overlapped: *mut c_void,
    ) -> i32;
    fn CloseHandle(handle: Handle) -> i32;
}

struct HidPadEntry {
    path: String,
    state: Arc<Mutex<PadSnapshot>>,
    alive: Arc<AtomicBool>,
}

static PADS: OnceLock<Mutex<Vec<HidPadEntry>>> = OnceLock::new();
static STARTED: OnceLock<()> = OnceLock::new();

/// Retorna o último snapshot de cada controle HID Sony (DS4) conectado.
pub fn poll() -> Vec<PadSnapshot> {
    ensure_started();
    let Some(pads) = PADS.get() else {
        return Vec::new();
    };
    let Ok(guard) = pads.lock() else {
        return Vec::new();
    };
    guard
        .iter()
        .filter_map(|entry| entry.state.lock().ok().map(|state| *state))
        .filter(|snapshot| snapshot.connected)
        .collect()
}

fn ensure_started() {
    STARTED.get_or_init(|| {
        PADS.get_or_init(|| Mutex::new(Vec::new()));
        let _ = thread::Builder::new()
            .name("ue-hid-manager".to_string())
            .spawn(manager_loop);
    });
}

fn manager_loop() {
    loop {
        let paths = enumerate_sony_gamepad_paths();
        if let Some(pads) = PADS.get() {
            if let Ok(mut guard) = pads.lock() {
                // Remove entradas cujo thread morreu (controle desconectado).
                guard.retain(|entry| entry.alive.load(Ordering::SeqCst));

                for path in paths {
                    if guard.iter().any(|entry| entry.path == path) {
                        continue;
                    }
                    let state = Arc::new(Mutex::new(PadSnapshot::default()));
                    let alive = Arc::new(AtomicBool::new(true));
                    guard.push(HidPadEntry {
                        path: path.clone(),
                        state: state.clone(),
                        alive: alive.clone(),
                    });
                    spawn_reader(path, state, alive);
                }
            }
        }
        thread::sleep(Duration::from_millis(1500));
    }
}

fn spawn_reader(path: String, state: Arc<Mutex<PadSnapshot>>, alive: Arc<AtomicBool>) {
    let _ = thread::Builder::new()
        .name("ue-hid-pad".to_string())
        .spawn(move || {
            let wide: Vec<u16> = path.encode_utf16().chain(std::iter::once(0)).collect();
            let Some((handle, report_len)) = open_sony_gamepad(&wide) else {
                alive.store(false, Ordering::SeqCst);
                return;
            };

            log::info!(
                "[input] DualShock 4 HID conectado ({} bytes por relatório)",
                report_len
            );

            let mut buffer = vec![0u8; report_len.max(64) as usize];
            loop {
                let mut read = 0u32;
                // Leitura bloqueante: retorna quando chega um input report ou
                // quando o dispositivo é removido (erro).
                let ok = unsafe {
                    ReadFile(
                        handle,
                        buffer.as_mut_ptr(),
                        buffer.len() as u32,
                        &mut read,
                        std::ptr::null_mut(),
                    )
                };
                if ok == 0 || read == 0 {
                    break;
                }
                if let Some(snapshot) = parse_ds4_report(&buffer[..read as usize]) {
                    if let Ok(mut guard) = state.lock() {
                        *guard = snapshot;
                    }
                }
            }

            unsafe {
                CloseHandle(handle);
            }
            if let Ok(mut guard) = state.lock() {
                guard.connected = false;
            }
            alive.store(false, Ordering::SeqCst);
            log::info!("[input] DualShock 4 HID desconectado");
        });
}

fn enumerate_sony_gamepad_paths() -> Vec<String> {
    let mut paths = Vec::new();

    unsafe {
        let mut hid_guid = Guid::default();
        HidD_GetHidGuid(&mut hid_guid);

        let dev_info = SetupDiGetClassDevsW(
            &hid_guid,
            std::ptr::null(),
            0,
            DIGCF_PRESENT | DIGCF_DEVICEINTERFACE,
        );
        if dev_info == -1 {
            return paths;
        }

        let mut index = 0u32;
        loop {
            let mut interface = SpDeviceInterfaceData {
                cb_size: std::mem::size_of::<SpDeviceInterfaceData>() as u32,
                interface_class_guid: Guid::default(),
                flags: 0,
                reserved: 0,
            };
            if SetupDiEnumDeviceInterfaces(
                dev_info,
                std::ptr::null(),
                &hid_guid,
                index,
                &mut interface,
            ) == 0
            {
                break;
            }
            index += 1;

            let mut required = 0u32;
            SetupDiGetDeviceInterfaceDetailW(
                dev_info,
                &interface,
                std::ptr::null_mut(),
                0,
                &mut required,
                std::ptr::null_mut(),
            );
            if required == 0 {
                continue;
            }

            let mut detail = vec![0u8; required as usize];
            // No x64 o campo cbSize vale sizeof(SP_DEVICE_INTERFACE_DETAIL_DATA_W) == 8;
            // o caminho continua começando no offset 4.
            let cb_size = std::mem::size_of::<SpDeviceInterfaceDetail>() as u32;
            std::ptr::write_unaligned(detail.as_mut_ptr() as *mut u32, cb_size);
            let ok = SetupDiGetDeviceInterfaceDetailW(
                dev_info,
                &interface,
                detail.as_mut_ptr() as *mut c_void,
                required,
                &mut required,
                std::ptr::null_mut(),
            );
            if ok == 0 {
                continue;
            }

            let path_ptr = detail.as_ptr().add(4) as *const u16;
            let mut len = 0usize;
            while *path_ptr.add(len) != 0 {
                len += 1;
                if len > 2048 {
                    break;
                }
            }
            let path = String::from_utf16_lossy(std::slice::from_raw_parts(path_ptr, len));

            let wide: Vec<u16> = path.encode_utf16().chain(std::iter::once(0)).collect();
            if is_sony_gamepad(&wide) {
                paths.push(path);
            }
        }

        SetupDiDestroyDeviceInfoList(dev_info);
    }

    paths
}

/// Abre o caminho HID, confirma que é uma coleção "Game Pad" de um DS4 e
/// devolve o handle + tamanho do input report.
fn open_sony_gamepad(path: &[u16]) -> Option<(Handle, u16)> {
    unsafe {
        let handle = CreateFileW(
            path.as_ptr(),
            GENERIC_READ,
            FILE_SHARE_READ | FILE_SHARE_WRITE,
            std::ptr::null(),
            OPEN_EXISTING,
            0,
            std::ptr::null_mut(),
        );
        if handle == INVALID_HANDLE_VALUE {
            return None;
        }

        let mut attributes = HidAttributes {
            size: std::mem::size_of::<HidAttributes>() as u32,
            vendor_id: 0,
            product_id: 0,
            version_number: 0,
        };
        if HidD_GetAttributes(handle, &mut attributes) == 0
            || attributes.vendor_id != SONY_VENDOR_ID
            || !DS4_PIDS.contains(&attributes.product_id)
        {
            CloseHandle(handle);
            return None;
        }

        let mut preparsed: *mut c_void = std::ptr::null_mut();
        if HidD_GetPreparsedData(handle, &mut preparsed) == 0 || preparsed.is_null() {
            CloseHandle(handle);
            return None;
        }
        let mut caps = HidpCaps::default();
        let caps_ok = HidP_GetCaps(preparsed, &mut caps) == HIDP_STATUS_SUCCESS;
        HidD_FreePreparsedData(preparsed);

        if !caps_ok || !is_gamepad_usage(&caps) {
            CloseHandle(handle);
            return None;
        }

        Some((handle, caps.input_report_byte_length))
    }
}

fn is_sony_gamepad(path: &[u16]) -> bool {
    unsafe {
        let handle = CreateFileW(
            path.as_ptr(),
            GENERIC_READ,
            FILE_SHARE_READ | FILE_SHARE_WRITE,
            std::ptr::null(),
            OPEN_EXISTING,
            0,
            std::ptr::null_mut(),
        );
        if handle == INVALID_HANDLE_VALUE {
            return false;
        }

        let mut attributes = HidAttributes {
            size: std::mem::size_of::<HidAttributes>() as u32,
            vendor_id: 0,
            product_id: 0,
            version_number: 0,
        };
        let mut ok = HidD_GetAttributes(handle, &mut attributes) != 0
            && attributes.vendor_id == SONY_VENDOR_ID
            && DS4_PIDS.contains(&attributes.product_id);

        if ok {
            let mut preparsed: *mut c_void = std::ptr::null_mut();
            if HidD_GetPreparsedData(handle, &mut preparsed) != 0 && !preparsed.is_null() {
                let mut caps = HidpCaps::default();
                ok = HidP_GetCaps(preparsed, &mut caps) == HIDP_STATUS_SUCCESS
                    && is_gamepad_usage(&caps);
                HidD_FreePreparsedData(preparsed);
            } else {
                ok = false;
            }
        }

        CloseHandle(handle);
        ok
    }
}

fn is_gamepad_usage(caps: &HidpCaps) -> bool {
    // Usage Page 0x01 (Generic Desktop) + Usage 0x05 (Game Pad) ou 0x04 (Joystick).
    caps.usage_page == 0x01 && (caps.usage == 0x05 || caps.usage == 0x04)
}

/// Interpreta os input reports do DualShock 4 (USB report 0x01 / BT report 0x11).
fn parse_ds4_report(report: &[u8]) -> Option<PadSnapshot> {
    // No Bluetooth o relatório 0x11 possui 2 bytes extras após o report id.
    let base = match report.first().copied()? {
        0x01 => 0usize,
        0x11 => 2usize,
        _ => return None,
    };
    if report.len() < base + 10 {
        return None;
    }

    let normalize = |raw: u8| -> f32 {
        let value = (raw as f32 - 128.0) / 127.0;
        if value.abs() < 0.15 {
            0.0
        } else {
            value.clamp(-1.0, 1.0)
        }
    };

    let lx = normalize(report[base + 1]);
    let ly = normalize(report[base + 2]);
    let rx = normalize(report[base + 3]);
    let ry = normalize(report[base + 4]);
    let buttons1 = report[base + 5];
    let buttons2 = report[base + 6];
    let left_trigger = report[base + 8];
    let right_trigger = report[base + 9];

    let mut mask = 0u16;

    // Face buttons (mesmo mapeamento do WinMM em winmm_pad.rs).
    if buttons1 & 0x10 != 0 {
        mask |= 1 << RETRO_DEVICE_ID_JOYPAD_Y; // Quadrado / West
    }
    if buttons1 & 0x20 != 0 {
        mask |= 1 << RETRO_DEVICE_ID_JOYPAD_B; // Cruz / South
    }
    if buttons1 & 0x40 != 0 {
        mask |= 1 << RETRO_DEVICE_ID_JOYPAD_A; // Círculo / East
    }
    if buttons1 & 0x80 != 0 {
        mask |= 1 << RETRO_DEVICE_ID_JOYPAD_X; // Triângulo / North
    }

    if buttons2 & 0x01 != 0 {
        mask |= 1 << RETRO_DEVICE_ID_JOYPAD_L;
    }
    if buttons2 & 0x02 != 0 {
        mask |= 1 << RETRO_DEVICE_ID_JOYPAD_R;
    }
    if buttons2 & 0x04 != 0 || left_trigger > 64 {
        mask |= 1 << RETRO_DEVICE_ID_JOYPAD_L2;
    }
    if buttons2 & 0x08 != 0 || right_trigger > 64 {
        mask |= 1 << RETRO_DEVICE_ID_JOYPAD_R2;
    }
    if buttons2 & 0x10 != 0 {
        mask |= 1 << RETRO_DEVICE_ID_JOYPAD_SELECT; // Share
    }
    if buttons2 & 0x20 != 0 {
        mask |= 1 << RETRO_DEVICE_ID_JOYPAD_START; // Options
    }
    if buttons2 & 0x40 != 0 {
        mask |= 1 << RETRO_DEVICE_ID_JOYPAD_L3;
    }
    if buttons2 & 0x80 != 0 {
        mask |= 1 << RETRO_DEVICE_ID_JOYPAD_R3;
    }

    // D-Pad (nibble baixo de buttons1).
    match buttons1 & 0x0F {
        0 => mask |= 1 << RETRO_DEVICE_ID_JOYPAD_UP,
        1 => {
            mask |= 1 << RETRO_DEVICE_ID_JOYPAD_UP;
            mask |= 1 << RETRO_DEVICE_ID_JOYPAD_RIGHT;
        }
        2 => mask |= 1 << RETRO_DEVICE_ID_JOYPAD_RIGHT,
        3 => {
            mask |= 1 << RETRO_DEVICE_ID_JOYPAD_DOWN;
            mask |= 1 << RETRO_DEVICE_ID_JOYPAD_RIGHT;
        }
        4 => mask |= 1 << RETRO_DEVICE_ID_JOYPAD_DOWN,
        5 => {
            mask |= 1 << RETRO_DEVICE_ID_JOYPAD_DOWN;
            mask |= 1 << RETRO_DEVICE_ID_JOYPAD_LEFT;
        }
        6 => mask |= 1 << RETRO_DEVICE_ID_JOYPAD_LEFT,
        7 => {
            mask |= 1 << RETRO_DEVICE_ID_JOYPAD_UP;
            mask |= 1 << RETRO_DEVICE_ID_JOYPAD_LEFT;
        }
        _ => {}
    }

    // Analógico esquerdo também navega (mesma semântica dos outros backends).
    if ly < -0.45 {
        mask |= 1 << RETRO_DEVICE_ID_JOYPAD_UP;
    }
    if ly > 0.45 {
        mask |= 1 << RETRO_DEVICE_ID_JOYPAD_DOWN;
    }
    if lx < -0.45 {
        mask |= 1 << RETRO_DEVICE_ID_JOYPAD_LEFT;
    }
    if lx > 0.45 {
        mask |= 1 << RETRO_DEVICE_ID_JOYPAD_RIGHT;
    }

    Some(PadSnapshot {
        connected: true,
        bitmask: mask,
        lx,
        ly,
        rx,
        ry,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    // Relatório USB neutro: id 0x01, sticks centrados (0x80), dpad solto (0x08).
    const USB_NEUTRAL: [u8; 12] = [
        0x01, 0x80, 0x80, 0x80, 0x80, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    ];

    fn bit(button: u32) -> u16 {
        1 << button
    }

    #[test]
    fn usb_neutral_has_no_input() {
        let pad = parse_ds4_report(&USB_NEUTRAL).expect("relatório válido");
        assert!(pad.connected);
        assert_eq!(pad.bitmask, 0);
        assert!(pad.lx.abs() < 0.01 && pad.ly.abs() < 0.01);
    }

    #[test]
    fn bt_header_is_skipped() {
        // Mesmo relatório, mas no formato Bluetooth (0x11 + C0 00 antes dos dados).
        let mut bt = [0u8; 14];
        bt[0] = 0x11;
        bt[1] = 0xC0;
        bt[2] = 0x00;
        bt[3..].copy_from_slice(&USB_NEUTRAL[1..]);
        let pad = parse_ds4_report(&bt).expect("relatório BT válido");
        assert!(pad.connected);
        assert_eq!(pad.bitmask, 0);
    }

    #[test]
    fn face_buttons_map_like_winmm() {
        // Cruz (South) -> B, Círculo (East) -> A, Quadrado (West) -> Y, Triângulo (North) -> X.
        let mut cross = USB_NEUTRAL;
        cross[5] = 0x08 | 0x20;
        assert_eq!(
            parse_ds4_report(&cross).unwrap().bitmask,
            bit(RETRO_DEVICE_ID_JOYPAD_B)
        );

        let mut circle = USB_NEUTRAL;
        circle[5] = 0x08 | 0x40;
        assert_eq!(
            parse_ds4_report(&circle).unwrap().bitmask,
            bit(RETRO_DEVICE_ID_JOYPAD_A)
        );

        let mut square = USB_NEUTRAL;
        square[5] = 0x08 | 0x10;
        assert_eq!(
            parse_ds4_report(&square).unwrap().bitmask,
            bit(RETRO_DEVICE_ID_JOYPAD_Y)
        );

        let mut triangle = USB_NEUTRAL;
        triangle[5] = 0x08 | 0x80;
        assert_eq!(
            parse_ds4_report(&triangle).unwrap().bitmask,
            bit(RETRO_DEVICE_ID_JOYPAD_X)
        );
    }

    #[test]
    fn dpad_up_is_reported() {
        let mut report = USB_NEUTRAL;
        report[5] = 0x00; // dpad nibble 0 = cima, sem botões de face
        assert_eq!(
            parse_ds4_report(&report).unwrap().bitmask,
            bit(RETRO_DEVICE_ID_JOYPAD_UP)
        );
    }

    #[test]
    fn left_stick_up_is_reported() {
        let mut report = USB_NEUTRAL;
        report[2] = 0x00; // LY bruto 0 -> -1.0
        let pad = parse_ds4_report(&report).unwrap();
        assert!(pad.ly < -0.9);
        assert_ne!(pad.bitmask & bit(RETRO_DEVICE_ID_JOYPAD_UP), 0);
    }

    #[test]
    fn triggers_set_l2_r2() {
        let mut report = USB_NEUTRAL;
        report[8] = 0xFF; // L2
        report[9] = 0xFF; // R2
        let mask = parse_ds4_report(&report).unwrap().bitmask;
        assert_ne!(mask & bit(RETRO_DEVICE_ID_JOYPAD_L2), 0);
        assert_ne!(mask & bit(RETRO_DEVICE_ID_JOYPAD_R2), 0);
    }

    #[test]
    fn unknown_report_id_is_ignored() {
        let mut report = USB_NEUTRAL;
        report[0] = 0x42;
        assert!(parse_ds4_report(&report).is_none());
    }
}
