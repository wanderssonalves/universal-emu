//! Leitura nativa de controles DirectInput / HID / PS4 / PS5 / USB genéricos no Windows
//! via `winmm.dll` (`joyGetPosEx`), complementando o XInput (`gilrs`).

#![allow(non_snake_case, dead_code)]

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
        ((raw as f32 / 32767.5) - 1.0).clamp(-1.0, 1.0)
    }

    /// Lê o controle no slot `joy_id` (0..=3) via WinMM (funciona com PS4, PS5, Switch, Xbox e USB genéricos).
    pub fn poll_winmm_pad(joy_id: u32) -> PadSnapshot {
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
        // Mapeamento padrão DirectInput / PS4 DualShock 4 / genérico USB
        if (b & (1 << 0)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_Y; }      // Quadrado / Btn 1
        if (b & (1 << 1)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_B; }      // Cruz / Btn 2
        if (b & (1 << 2)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_A; }      // Círculo / Btn 3
        if (b & (1 << 3)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_X; }      // Triângulo / Btn 4
        if (b & (1 << 4)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_L; }      // L1
        if (b & (1 << 5)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_R; }      // R1
        if (b & (1 << 6)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_L2; }     // L2
        if (b & (1 << 7)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_R2; }     // R2
        if (b & (1 << 8)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_SELECT; } // Share / Select
        if (b & (1 << 9)) != 0 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_START; }  // Options / Start

        // POV Hat (D-Pad em centésimos de grau: 0=Up, 9000=Right, 18000=Down, 27000=Left)
        if info.dwPOV < 36000 {
            let deg = info.dwPOV;
            if deg <= 4500 || deg >= 31500 { m |= 1 << RETRO_DEVICE_ID_JOYPAD_UP; }
            if (4500..=13500).contains(&deg) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_RIGHT; }
            if (13500..=22500).contains(&deg) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_DOWN; }
            if (22500..=31500).contains(&deg) { m |= 1 << RETRO_DEVICE_ID_JOYPAD_LEFT; }
        }

        // Analógico esquerdo também direciona o D-Pad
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

#[cfg(target_os = "windows")]
pub use winmm::poll_winmm_pad;

#[cfg(not(target_os = "windows"))]
pub fn poll_winmm_pad(_joy_id: u32) -> PadSnapshot {
    PadSnapshot::default()
}
