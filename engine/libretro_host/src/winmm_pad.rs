//! Leitura universal de controles no Windows em thread dedicada (sem conflito COM STA):
//! combina XInput (`xinput1_4.dll`/`xinput9_1_0.dll`), `gilrs` e WinMM (`joyGetPosEx`).

#![allow(non_snake_case, dead_code)]

use std::sync::{OnceLock, RwLock};
use std::time::Duration;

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

fn ensure_poller_started() -> &'static RwLock<[PadSnapshot; 4]> {
    PAD_STATE.get_or_init(|| {
        let lock = RwLock::new([PadSnapshot::default(); 4]);
        #[cfg(target_os = "windows")]
        std::thread::Builder::new()
            .name("universal-emu-input".to_string())
            .spawn(|| run_input_thread())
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

#[cfg(target_os = "windows")]
fn run_input_thread() {
    let xinput_fn = xinput::load_xinput_get_state();
    let mut gilrs = gilrs::Gilrs::new().ok();

    let mut hid_owns_slot0 = false;

    loop {
        let mut next = [PadSnapshot::default(); 4];

        // 1. XInput (Xbox 360 / One / Series / DS4Windows / 8BitDo X-mode)
        if let Some(get_state) = xinput_fn {
            for idx in 0..4u32 {
                if let Some(snap) = xinput::poll_xinput(get_state, idx) {
                    next[idx as usize] = snap;
                }
            }
        }

        // 2. gilrs (em thread dedicada, sem conflito STA com Flutter)
        if let Some(ref mut g) = gilrs {
            while g.next_event().is_some() {}
            for (idx, (_id, gp)) in g
                .gamepads()
                .filter(|(_, gp)| gp.is_connected())
                .enumerate()
                .take(4)
            {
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

                next[idx].connected = true;
                next[idx].bitmask |= m;
                let lx = gp.value(Axis::LeftStickX);
                let ly = -gp.value(Axis::LeftStickY);
                let rx = gp.value(Axis::RightStickX);
                let ry = -gp.value(Axis::RightStickY);
                if lx.abs() > next[idx].lx.abs() { next[idx].lx = lx; }
                if ly.abs() > next[idx].ly.abs() { next[idx].ly = ly; }
                if rx.abs() > next[idx].rx.abs() { next[idx].rx = rx; }
                if ry.abs() > next[idx].ry.abs() { next[idx].ry = ry; }
            }
        }

        // 3. WinMM DirectInput/HID (PS4 DualShock 4, PS5 DualSense, Switch Pro, USB genérico)
        //
        //    Não sobrescreve um slot já ocupado por XInput/gilrs: se o mesmo
        //    controle já aparece em outra porta, os dados são combinados; se for
        //    um controle distinto, ele ocupa uma porta livre. O laço antigo
        //    compactava tudo a partir do slot 0 e podia mascarar o controle real.
        for joy_id in 0..16u32 {
            let wm = winmm::poll_slot(joy_id);
            if !wm.connected {
                continue;
            }
            let same = next.iter().position(|pad| {
                pad.connected
                    && pad.bitmask == wm.bitmask
                    && (pad.lx - wm.lx).abs() < 0.35
                    && (pad.ly - wm.ly).abs() < 0.35
                    && (pad.rx - wm.rx).abs() < 0.35
                    && (pad.ry - wm.ry).abs() < 0.35
            });
            let slot = same.or_else(|| next.iter().position(|pad| !pad.connected));
            let Some(slot) = slot else { break };
            next[slot].connected = true;
            next[slot].bitmask |= wm.bitmask;
            if wm.lx.abs() > next[slot].lx.abs() { next[slot].lx = wm.lx; }
            if wm.ly.abs() > next[slot].ly.abs() { next[slot].ly = wm.ly; }
            if wm.rx.abs() > next[slot].rx.abs() { next[slot].rx = wm.rx; }
            if wm.ry.abs() > next[slot].ry.abs() { next[slot].ry = wm.ry; }
        }

        // 4. HID cru (DualShock 4 via Bluetooth/USB). XInput, gilrs/WGI e WinMM
        //    não enxergam o DS4 Bluetooth neste driver; a leitura HID direta é
        //    o único caminho confiável.
        //
        //    Deduplica apenas contra pads que já refletem o mesmo controle.
        //    Um pad "fantasma" ocioso (conectado, sem botões/eixos) não pode
        //    suprimir o HID: quando o jogador aperta um botão, o HID fica ativo
        //    e assume a porta — inclusive substituindo um slot ocioso se todas
        //    as quatro portas estiverem ocupadas por dispositivos fantasmas.
        for hid in crate::hid_pad::poll() {
            if !hid.connected {
                continue;
            }
            let hid_active = hid.bitmask != 0
                || hid.lx.abs() > 0.05
                || hid.ly.abs() > 0.05
                || hid.rx.abs() > 0.05
                || hid.ry.abs() > 0.05;
            let duplicate = next.iter().any(|pad| {
                pad.connected
                    && pad.bitmask == hid.bitmask
                    && (pad.lx - hid.lx).abs() < 0.35
                    && (pad.ly - hid.ly).abs() < 0.35
                    && (pad.rx - hid.rx).abs() < 0.35
                    && (pad.ry - hid.ry).abs() < 0.35
            });
            if duplicate {
                continue;
            }
            let slot0_idle = next[0].connected
                && next[0].bitmask == 0
                && next[0].lx.abs() < 0.05
                && next[0].ly.abs() < 0.05
                && next[0].rx.abs() < 0.05
                && next[0].ry.abs() < 0.05;
            if hid_active && slot0_idle {
                hid_owns_slot0 = true;
            }
            if next[0].connected && !slot0_idle {
                hid_owns_slot0 = false;
            }

            let free = next.iter().position(|pad| !pad.connected);
            if hid_owns_slot0 && slot0_idle {
                if let Some(f) = free {
                    next[f] = next[0];
                }
                next[0] = hid;
                continue;
            }
            let idle_slot = if hid_active {
                next.iter().position(|pad| {
                    pad.connected
                        && pad.bitmask == 0
                        && pad.lx.abs() < 0.05
                        && pad.ly.abs() < 0.05
                        && pad.rx.abs() < 0.05
                        && pad.ry.abs() < 0.05
                })
            } else {
                None
            };
            if let Some(slot) = free.or(idle_slot) {
                next[slot] = hid;
            }
        }

        if let Some(lock) = PAD_STATE.get() {
            if let Ok(mut guard) = lock.write() {
                *guard = next;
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

    pub type XInputGetStateFn = unsafe extern "system" fn(u32, *mut XInputState) -> u32;

    #[link(name = "kernel32")]
    extern "system" {
        fn LoadLibraryA(lpLibFileName: *const c_char) -> *mut c_void;
        fn GetProcAddress(hModule: *mut c_void, lpProcName: *const c_char) -> *const c_void;
    }

    pub fn load_xinput_get_state() -> Option<XInputGetStateFn> {
        unsafe {
            for dll in [
                b"xinput1_4.dll\0".as_ptr(),
                b"xinput9_1_0.dll\0".as_ptr(),
                b"xinput1_3.dll\0".as_ptr(),
            ] {
                let mod_h = LoadLibraryA(dll as *const c_char);
                if !mod_h.is_null() {
                    let sym = GetProcAddress(mod_h, b"XInputGetState\0".as_ptr() as *const c_char);
                    if !sym.is_null() {
                        return Some(std::mem::transmute(sym));
                    }
                }
            }
            None
        }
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
