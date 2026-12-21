//! Leitura universal de controles no Windows em thread dedicada (sem conflito COM STA):
//! combina XInput (`xinput1_4.dll`/`xinput9_1_0.dll`), `gilrs` e WinMM (`joyGetPosEx`).

#![allow(non_snake_case, dead_code)]

use std::sync::{OnceLock, RwLock};
#[cfg(target_os = "windows")]
use std::time::Duration;

#[cfg(target_os = "windows")]
use crate::ffi_types::*;

#[derive(Debug, Default, Clone, Copy)]
pub struct PadSnapshot {
    pub connected: bool,
    pub bitmask: u16,
    pub lx: f32,
    pub ly: f32,
    pub rx: f32,
    pub ry: f32,
}

static PAD_STATE: OnceLock<RwLock<[PadSnapshot; 4]>> = OnceLock::new();
static PAD_NAMES: OnceLock<RwLock<[String; 4]>> = OnceLock::new();
static PLAYER_ASSIGNMENTS: OnceLock<RwLock<[Option<String>; 4]>> = OnceLock::new();

fn pad_names_lock() -> &'static RwLock<[String; 4]> {
    PAD_NAMES.get_or_init(|| RwLock::new([String::new(), String::new(), String::new(), String::new()]))
}

fn assignments_file_path() -> Option<std::path::PathBuf> {
    let base = std::env::var_os("LOCALAPPDATA")
        .or_else(|| std::env::var_os("XDG_CONFIG_HOME"))
        .or_else(|| std::env::var_os("HOME"))?;
    Some(
        std::path::PathBuf::from(base)
            .join("UniversalEmu")
            .join("player_controllers.json"),
    )
}

fn load_assignments_from_disk() -> [Option<String>; 4] {
    let mut out: [Option<String>; 4] = [None, None, None, None];
    let Some(path) = assignments_file_path() else {
        return out;
    };
    let Ok(raw) = std::fs::read_to_string(&path) else {
        return out;
    };
    let Ok(val) = serde_json::from_str::<serde_json::Value>(&raw) else {
        return out;
    };
    if let Some(obj) = val.as_object() {
        for (port, slot) in out.iter_mut().enumerate() {
            if let Some(name) = obj.get(&port.to_string()).and_then(|v| v.as_str()) {
                let trimmed = name.trim();
                if !trimmed.is_empty() {
                    *slot = Some(trimmed.to_string());
                }
            }
        }
    }
    out
}

fn save_assignments_to_disk(assignments: &[Option<String>; 4]) -> Result<(), String> {
    let Some(path) = assignments_file_path() else {
        return Err("LOCALAPPDATA unavailable".to_string());
    };
    if let Some(parent) = path.parent() {
        std::fs::create_dir_all(parent).map_err(|e| e.to_string())?;
    }
    let mut map = serde_json::Map::new();
    for (port, name) in assignments.iter().enumerate() {
        map.insert(
            port.to_string(),
            serde_json::Value::String(name.clone().unwrap_or_default()),
        );
    }
    let json = serde_json::to_string_pretty(&serde_json::Value::Object(map))
        .map_err(|e| e.to_string())?;
    std::fs::write(&path, json).map_err(|e| e.to_string())
}

fn assignments_lock() -> &'static RwLock<[Option<String>; 4]> {
    PLAYER_ASSIGNMENTS.get_or_init(|| RwLock::new(load_assignments_from_disk()))
}

pub fn get_player_assignments() -> [Option<String>; 4] {
    assignments_lock()
        .read()
        .map(|g| g.clone())
        .unwrap_or([None, None, None, None])
}

pub fn set_player_assignment(port: u32, device_name: Option<&str>) -> Result<(), String> {
    if port >= 4 {
        return Err("Invalid port".to_string());
    }
    let normalized = device_name
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(String::from);
    let snapshot = {
        let mut guard = assignments_lock()
            .write()
            .map_err(|_| "Assignment lock poisoned".to_string())?;
        guard[port as usize] = normalized;
        guard.clone()
    };
    save_assignments_to_disk(&snapshot)
}

pub fn route_devices_for_assignments(
    detected: &[(String, PadSnapshot)],
    assignments: &[Option<String>; 4],
) -> ([PadSnapshot; 4], [String; 4]) {
    let mut routed = [PadSnapshot::default(); 4];
    let mut routed_names = [String::new(), String::new(), String::new(), String::new()];
    let mut used = vec![false; detected.len()];

    // Pass 1: honor explicit saved device names per port.
    for port in 0..4 {
        let Some(ref target) = assignments[port] else {
            continue;
        };
        if let Some((idx, (name, snap))) = detected
            .iter()
            .enumerate()
            .find(|(i, (n, s))| !used[*i] && s.connected && n.eq_ignore_ascii_case(target))
        {
            used[idx] = true;
            routed[port] = *snap;
            routed_names[port] = name.clone();
        }
    }

    // Pass 2: fill remaining free ports with any unassigned connected devices.
    for port in 0..4 {
        if routed[port].connected {
            continue;
        }
        if let Some((idx, (name, snap))) = detected
            .iter()
            .enumerate()
            .find(|(i, (_, s))| !used[*i] && s.connected)
        {
            used[idx] = true;
            routed[port] = *snap;
            routed_names[port] = name.clone();
        }
    }

    (routed, routed_names)
}

pub fn list_connected_devices() -> Vec<(usize, String)> {
    let ports = poll_all_ports();
    let names = pad_names_lock()
        .read()
        .map(|g| g.clone())
        .unwrap_or_else(|_| [String::new(), String::new(), String::new(), String::new()]);
    let mut out = Vec::new();
    for i in 0..4 {
        if ports[i].connected {
            let label = if names[i].is_empty() {
                format!("Controller ({})", i)
            } else {
                names[i].clone()
            };
            out.push((i, label));
        }
    }
    out
}

fn ensure_poller_started() -> &'static RwLock<[PadSnapshot; 4]> {
    PAD_STATE.get_or_init(|| {
        let lock = RwLock::new([PadSnapshot::default(); 4]);
        #[cfg(target_os = "windows")]
        std::thread::Builder::new()
            .name("universal-emu-input".to_string())
            .spawn(run_input_thread)
            .ok();
        lock
    })
}

pub fn poll_all_ports() -> [PadSnapshot; 4] {
    let lock = ensure_poller_started();
    lock.read().map(|g| *g).unwrap_or([PadSnapshot::default(); 4])
}

pub fn poll_winmm_pad(joy_id: u32) -> PadSnapshot {
    let ports = poll_all_ports();
    ports.get(joy_id as usize).copied().unwrap_or_default()
}

/// Zera imediatamente a vibração física em todos os controles XInput no Windows.
#[cfg(target_os = "windows")]
pub fn stop_all_rumble() {
    if let Some(set_state) = xinput::cached_xinput_set_state() {
        for idx in 0..4u32 {
            xinput::set_xinput_vibration(set_state, idx, 0, 0);
        }
    }
}

/// Zera imediatamente a vibração física (no-op fora do Windows).
#[cfg(not(target_os = "windows"))]
pub fn stop_all_rumble() {}

#[cfg(target_os = "windows")]
fn run_input_thread() {
    let xinput_fn = xinput::load_xinput_get_state();
    let xinput_set_fn = xinput::cached_xinput_set_state();
    let mut gilrs = gilrs::Gilrs::new().ok();
    let mut last_rumble = [(0u16, 0u16); 4];

    loop {
        let mut next = [PadSnapshot::default(); 4];
        let mut next_names = [String::new(), String::new(), String::new(), String::new()];

        // 1. XInput (Xbox 360 / One / Series / DS4Windows / 8BitDo X-mode)
        if let Some(get_state) = xinput_fn {
            for idx in 0..4u32 {
                if let Some(snap) = xinput::poll_xinput(get_state, idx) {
                    next[idx as usize] = snap;
                    next_names[idx as usize] = format!("Xbox Controller ({})", idx);
                }
            }
        }

        // 2. gilrs (em thread dedicada, sem conflito STA com Flutter)
        if let Some(ref mut g) = gilrs {
            while g.next_event().is_some() {}
            for (_id, gp) in g.gamepads().filter(|(_, gp)| gp.is_connected()) {
                let raw_name = gp.name().trim();
                let lower = raw_name.to_lowercase();
                // Evita duplicar controle Xbox já lido pelo XInput
                if lower.contains("xbox") && next.iter().any(|p| p.connected) {
                    continue;
                }
                let Some(slot) = next.iter().position(|p| !p.connected) else { break };
                use gilrs::{Axis, Button};
                let mut m = 0u16;
                if gp.is_pressed(Button::South) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_B; }
                if gp.is_pressed(Button::East) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_A; }
                if gp.is_pressed(Button::West) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_Y; }
                if gp.is_pressed(Button::North) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_X; }
                if gp.is_pressed(Button::LeftThumb) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_L3; }
                if gp.is_pressed(Button::RightThumb) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_R3; }
                if gp.is_pressed(Button::Select) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_SELECT; }
                if gp.is_pressed(Button::Start) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_START; }
                if gp.is_pressed(Button::DPadUp) || gp.value(Axis::LeftStickY) > 0.45 {
                    m |= 1 << RETRO_DEVICE_ID_JOYPAD_UP;
                }
                if gp.is_pressed(Button::DPadDown) || gp.value(Axis::LeftStickY) < -0.45 {
                    m |= 1 << RETRO_DEVICE_ID_JOYPAD_DOWN;
                }
                if gp.is_pressed(Button::DPadLeft) || gp.value(Axis::LeftStickX) < -0.45 {
                    m |= 1 << RETRO_DEVICE_ID_JOYPAD_LEFT;
                }
                if gp.is_pressed(Button::DPadRight) || gp.value(Axis::LeftStickX) > 0.45 {
                    m |= 1 << RETRO_DEVICE_ID_JOYPAD_RIGHT;
                }
                if gp.is_pressed(Button::LeftTrigger) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_L; }
                if gp.is_pressed(Button::RightTrigger) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_R; }
                if gp.is_pressed(Button::LeftTrigger2) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_L2; }
                if gp.is_pressed(Button::RightTrigger2) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_R2; }

                next[slot] = PadSnapshot {
                    connected: true,
                    bitmask: m,
                    lx: gp.value(Axis::LeftStickX),
                    ly: -gp.value(Axis::LeftStickY),
                    rx: gp.value(Axis::RightStickX),
                    ry: -gp.value(Axis::RightStickY),
                };
                next_names[slot] = if raw_name.is_empty() {
                    format!("Controller ({})", slot)
                } else {
                    format!("{} ({})", raw_name, slot)
                };
            }
        }

        // 3. HID cru (DualShock 4 via Bluetooth/USB) — cada DS4 ganha seu próprio slot!
        let mut ds4_idx = 0usize;
        for hid in crate::hid_pad::poll() {
            if !hid.connected {
                continue;
            }
            let Some(slot) = next.iter().position(|pad| !pad.connected) else { break };
            next[slot] = hid;
            next_names[slot] = format!("PS4 Controller ({})", ds4_idx);
            ds4_idx += 1;
        }

        // 4. WinMM fallback apenas se nenhum outro backend detectou controles
        if !next.iter().any(|p| p.connected) {
            for joy_id in 0..16u32 {
                let wm = winmm::poll_slot(joy_id);
                if !wm.connected {
                    continue;
                }
                let Some(slot) = next.iter().position(|pad| !pad.connected) else { break };
                next[slot] = wm;
                next_names[slot] = format!("USB Controller ({})", slot);
            }
        }

        let detected: Vec<(String, PadSnapshot)> = next_names
            .into_iter()
            .zip(next)
            .filter(|(_, snap)| snap.connected)
            .collect();
        let assignments = get_player_assignments();
        let (routed, routed_names) = route_devices_for_assignments(&detected, &assignments);

        if let Some(lock) = PAD_STATE.get() {
            if let Ok(mut guard) = lock.write() {
                *guard = routed;
            }
        }
        if let Ok(mut nguard) = pad_names_lock().write() {
            *nguard = routed_names;
        }

        // Aplica rumble físico via XInputSetState sempre que a intensidade mudar.
        if let Some(set_state) = xinput_set_fn {
            for (port, prev) in last_rumble.iter_mut().enumerate() {
                let current = crate::callbacks::poll_rumble(port);
                if current != *prev {
                    xinput::set_xinput_vibration(set_state, port as u32, current.0, current.1);
                    *prev = current;
                }
            }
        }

        std::thread::sleep(Duration::from_millis(8));
    }
}

#[cfg(target_os = "windows")]
mod xinput {
    use super::*;
    use std::ffi::{c_char, c_void};

    #[repr(C)]
    #[derive(Clone, Copy, Default)]
    pub struct XInputGamepad {
        pub wButtons: u16,
        pub bLeftTrigger: u8,
        pub bRightTrigger: u8,
        pub sThumbLX: i16,
        pub sThumbLY: i16,
        pub sThumbRX: i16,
        pub sThumbRY: i16,
    }

    #[repr(C)]
    #[derive(Clone, Copy, Default)]
    pub struct XInputState {
        pub dwPacketNumber: u32,
        pub Gamepad: XInputGamepad,
    }

    #[repr(C)]
    #[derive(Clone, Copy, Default)]
    pub struct XInputVibration {
        pub wLeftMotorSpeed: u16,
        pub wRightMotorSpeed: u16,
    }

    pub type XInputGetStateFn = unsafe extern "system" fn(u32, *mut XInputState) -> u32;
    pub type XInputSetStateFn = unsafe extern "system" fn(u32, *mut XInputVibration) -> u32;

    static XINPUT_SET_STATE: OnceLock<Option<XInputSetStateFn>> = OnceLock::new();

    #[link(name = "kernel32")]
    extern "system" {
        fn LoadLibraryA(lpLibFileName: *const c_char) -> *mut c_void;
        fn GetProcAddress(hModule: *mut c_void, lpProcName: *const c_char) -> *const c_void;
    }

    pub fn load_xinput_get_state() -> Option<XInputGetStateFn> {
        unsafe {
            for dll in [
                c"xinput1_4.dll".as_ptr(),
                c"xinput9_1_0.dll".as_ptr(),
                c"xinput1_3.dll".as_ptr(),
            ] {
                let mod_h = LoadLibraryA(dll);
                if !mod_h.is_null() {
                    let sym = GetProcAddress(mod_h, c"XInputGetState".as_ptr());
                    if !sym.is_null() {
                        return Some(std::mem::transmute::<*const c_void, XInputGetStateFn>(sym));
                    }
                }
            }
            None
        }
    }

    pub fn cached_xinput_set_state() -> Option<XInputSetStateFn> {
        *XINPUT_SET_STATE.get_or_init(|| unsafe {
            for dll in [
                c"xinput1_4.dll".as_ptr(),
                c"xinput9_1_0.dll".as_ptr(),
                c"xinput1_3.dll".as_ptr(),
            ] {
                let mod_h = LoadLibraryA(dll);
                if !mod_h.is_null() {
                    let sym = GetProcAddress(mod_h, c"XInputSetState".as_ptr());
                    if !sym.is_null() {
                        return Some(std::mem::transmute::<*const c_void, XInputSetStateFn>(sym));
                    }
                }
            }
            None
        })
    }

    pub fn set_xinput_vibration(
        set_state: XInputSetStateFn,
        user_index: u32,
        strong: u16,
        weak: u16,
    ) {
        let mut vib = XInputVibration {
            wLeftMotorSpeed: strong,
            wRightMotorSpeed: weak,
        };
        let _ = unsafe { set_state(user_index, &mut vib) };
    }

    #[inline]
    fn norm_thumb(v: i16) -> f32 {
        let f = if v >= 0 {
            v as f32 / 32767.0
        } else {
            v as f32 / 32768.0
        };
        if f.abs() < 0.16 { 0.0 } else { f.clamp(-1.0, 1.0) }
    }

    pub fn poll_xinput(get_state: XInputGetStateFn, user_index: u32) -> Option<PadSnapshot> {
        let mut state = XInputState::default();
        let res = unsafe { get_state(user_index, &mut state) };
        if res != 0 {
            return None;
        }
        let g = state.Gamepad;
        let wb = g.wButtons;
        let lx = norm_thumb(g.sThumbLX);
        let ly = -norm_thumb(g.sThumbLY);
        let rx = norm_thumb(g.sThumbRX);
        let ry = -norm_thumb(g.sThumbRY);

        let mut m = 0u16;
        if (wb & 0x0001) != 0 || ly < -0.45 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_UP; }
        if (wb & 0x0002) != 0 || ly > 0.45 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_DOWN; }
        if (wb & 0x0004) != 0 || lx < -0.45 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_LEFT; }
        if (wb & 0x0008) != 0 || lx > 0.45 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_RIGHT; }
        if (wb & 0x0010) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_START; }
        if (wb & 0x0020) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_SELECT; }
        if (wb & 0x0040) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_L3; }
        if (wb & 0x0080) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_R3; }
        if (wb & 0x0100) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_L; }
        if (wb & 0x0200) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_R; }
        if g.bLeftTrigger > 64 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_L2; }
        if g.bRightTrigger > 64 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_R2; }
        if (wb & 0x1000) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_B; } // Xbox A (South)
        if (wb & 0x2000) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_A; } // Xbox B (East)
        if (wb & 0x4000) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_Y; } // Xbox X (West)
        if (wb & 0x8000) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_X; } // Xbox Y (North)

        Some(PadSnapshot {
            connected: true,
            bitmask: m,
            lx,
            ly,
            rx,
            ry,
        })
    }
}

#[cfg(target_os = "windows")]
mod winmm {
    use super::*;

    const JOY_RETURNALL: u32 = 0x0000_00FF;
    const JOYERR_NOERROR: u32 = 0;

    #[repr(C)]
    #[allow(clippy::upper_case_acronyms)]
    struct JOYINFOEX {
        dwSize: u32,
        dwFlags: u32,
        dwXpos: u32,
        dwYpos: u32,
        dwZpos: u32,
        dwRpos: u32,
        dwUpos: u32,
        dwVpos: u32,
        dwButtons: u32,
        dwButtonNumber: u32,
        dwPOV: u32,
        dwReserved1: u32,
        dwReserved2: u32,
    }

    #[link(name = "winmm")]
    extern "system" {
        fn joyGetPosEx(uJoyID: u32, pji: *mut JOYINFOEX) -> u32;
    }

    #[inline]
    fn norm_axis(raw: u32) -> f32 {
        let f = ((raw as f32 / 32767.5) - 1.0).clamp(-1.0, 1.0);
        if f.abs() < 0.12 { 0.0 } else { f }
    }

    pub fn poll_slot(joy_id: u32) -> PadSnapshot {
        let mut info = JOYINFOEX {
            dwSize: std::mem::size_of::<JOYINFOEX>() as u32,
            dwFlags: JOY_RETURNALL,
            dwXpos: 32768,
            dwYpos: 32768,
            dwZpos: 32768,
            dwRpos: 32768,
            dwUpos: 32768,
            dwVpos: 32768,
            dwButtons: 0,
            dwButtonNumber: 0,
            dwPOV: 0xFFFF,
            dwReserved1: 0,
            dwReserved2: 0,
        };

        let res = unsafe { joyGetPosEx(joy_id, &mut info) };
        if res != JOYERR_NOERROR {
            return PadSnapshot::default();
        }

        let lx = norm_axis(info.dwXpos);
        let ly = norm_axis(info.dwYpos);
        let rx = norm_axis(info.dwZpos);
        let ry = norm_axis(info.dwRpos);
        let b = info.dwButtons;

        let mut m = 0u16;
        // Mapeamento padrão DirectInput / PS4 DualShock 4 / DualSense / genérico USB
        if (b & (1 << 0)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_Y; }      // Quadrado / Btn 1
        if (b & (1 << 1)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_B; }      // Cruz / Btn 2 (South)
        if (b & (1 << 2)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_A; }      // Círculo / Btn 3 (East)
        if (b & (1 << 3)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_X; }      // Triângulo / Btn 4
        if (b & (1 << 4)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_L; }      // L1
        if (b & (1 << 5)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_R; }      // R1
        if (b & (1 << 6)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_L2; }     // L2
        if (b & (1 << 7)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_R2; }     // R2
        if (b & (1 << 8)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_SELECT; } // Share / Select
        if (b & (1 << 9)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_START; }  // Options / Start
        if (b & (1 << 10)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_L3; }    // L3
        if (b & (1 << 11)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_R3; }    // R3

        // POV Hat (D-Pad em centésimos de grau: 0=Up, 9000=Right, 18000=Down, 27000=Left)
        if info.dwPOV < 36000 {
            let deg = info.dwPOV;
            if deg <= 4500 || deg >= 31500 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_UP; }
            if (4500..=13500).contains(&deg) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_RIGHT; }
            if (13500..=22500).contains(&deg) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_DOWN; }
            if (22500..=31500).contains(&deg) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_LEFT; }
        }

        if ly < -0.45 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_UP; }
        if ly > 0.45 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_DOWN; }
        if lx < -0.45 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_LEFT; }
        if lx > 0.45 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_RIGHT; }

        PadSnapshot {
            connected: true,
            bitmask: m,
            lx,
            ly,
            rx,
            ry,
        }
    }
}
