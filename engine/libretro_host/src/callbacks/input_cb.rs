//! Callbacks de entrada (joypad, analógicos, stylus/pointer lock-free), rumble e sensores.

use std::ffi::c_uint;
use std::sync::atomic::{AtomicBool, AtomicI16, AtomicU16, Ordering};

use crate::ffi_types::*;

use super::{ACTIVE_CTX, PROBE_PAD};

// Estado contínuo de Stylus / Pointer (`RETRO_DEVICE_POINTER`) em atômicos lock-free
// para atualização imediata a partir da UI sem latência de fila.
pub(super) static POINTER_PRESSED: AtomicBool = AtomicBool::new(false);
static POINTER_X: AtomicI16 = AtomicI16::new(0);
static POINTER_Y: AtomicI16 = AtomicI16::new(0);

/// Atualiza o estado contínuo da Stylus / Pointer (`x, y` em `-32767..=32767`).
pub fn set_pointer(pressed: bool, x: i16, y: i16) {
    POINTER_X.store(x, Ordering::Relaxed);
    POINTER_Y.store(y, Ordering::Relaxed);
    POINTER_PRESSED.store(pressed, Ordering::Release);
}

/// Reseta o estado contínuo da Stylus / Pointer.
pub fn clear_pointer() {
    POINTER_PRESSED.store(false, Ordering::Release);
    POINTER_X.store(0, Ordering::Relaxed);
    POINTER_Y.store(0, Ordering::Relaxed);
}

// Intensidade de vibração (rumble) por porta (0..4) em atomics lock-free.
static RUMBLE_STRONG: [AtomicU16; 4] = [
    AtomicU16::new(0),
    AtomicU16::new(0),
    AtomicU16::new(0),
    AtomicU16::new(0),
];
static RUMBLE_WEAK: [AtomicU16; 4] = [
    AtomicU16::new(0),
    AtomicU16::new(0),
    AtomicU16::new(0),
    AtomicU16::new(0),
];

/// Retorna a intensidade atual `(strong, weak)` de vibração da porta (`0..4`).
pub fn poll_rumble(port: usize) -> (u16, u16) {
    if port >= 4 {
        return (0, 0);
    }
    (
        RUMBLE_STRONG[port].load(Ordering::Relaxed),
        RUMBLE_WEAK[port].load(Ordering::Relaxed),
    )
}

/// Zera a intensidade de vibração (strong e weak) em todas as 4 portas.
pub fn clear_all_rumble() {
    for port in 0..4 {
        RUMBLE_STRONG[port].store(0, Ordering::Relaxed);
        RUMBLE_WEAK[port].store(0, Ordering::Relaxed);
    }
}

/// Callback libretro de controle de vibração (`retro_set_rumble_state_t`).
///
/// # Safety
/// Chamado pelo core libretro para ajustar os motores strong/weak da porta informada.
pub unsafe extern "C" fn rumble_set_state(
    port: c_uint,
    effect: c_uint,
    strength: u16,
) -> bool {
    if port >= 4 {
        return false;
    }
    match effect {
        RETRO_RUMBLE_STRONG => {
            RUMBLE_STRONG[port as usize].store(strength, Ordering::Relaxed);
            true
        }
        RETRO_RUMBLE_WEAK => {
            RUMBLE_WEAK[port as usize].store(strength, Ordering::Relaxed);
            true
        }
        _ => false,
    }
}

#[repr(C)]
pub(super) struct RetroSensorInterface {
    pub(super) set_sensor_state: unsafe extern "C" fn(c_uint, c_uint, c_uint) -> bool,
    pub(super) get_sensor_input: unsafe extern "C" fn(c_uint, c_uint) -> f32,
}

pub(super) unsafe extern "C" fn sensor_set_state(
    _port: c_uint,
    _action: c_uint,
    _rate: c_uint,
) -> bool {
    true
}

pub(super) unsafe extern "C" fn sensor_get_input(port: c_uint, id: c_uint) -> f32 {
    if port != 0 {
        return 0.0;
    }
    ACTIVE_CTX.with(|cell| {
        let borrow = cell.borrow();
        let Some(ctx) = borrow.as_ref() else {
            return 0.0;
        };
        let rem = ctx.shake_frames_remaining;
        if rem == 0 {
            // Gravidade padrão em repouso (eixo Y = -1.0 G)
            return if id == 1 { -1.0 } else { 0.0 };
        }
        let phase = (rem as f32) * 1.1;
        let wave = phase.sin();
        match id {
            0 /* ACCEL_X */ => wave * 3.5,
            1 /* ACCEL_Y */ => -1.0 + wave.cos() * 2.5,
            2 /* ACCEL_Z */ => wave * 2.0,
            3 /* GYRO_X */ => wave * 8.0,
            4 /* GYRO_Y */ => wave.cos() * 6.0,
            5 /* GYRO_Z */ => wave * 4.0,
            _ => 0.0,
        }
    })
}

/// Callback de polling de entrada libretro.
///
/// # Safety
/// Deve ser chamado apenas na thread de execução do core libretro.
pub unsafe extern "C" fn input_poll_callback() {
    // Input é atualizado assincronamente via EmuCommand::UpdateInput.
}

/// Callback de leitura de estado de entrada libretro.
///
/// # Safety
/// Deve ser chamado apenas na thread de execução do core libretro.
pub unsafe extern "C" fn input_state_callback(
    port: c_uint,
    device: c_uint,
    index: c_uint,
    id: c_uint,
) -> i16 {
    if port >= 4 {
        return 0;
    }
    if port == 0 && device & 0xff == RETRO_DEVICE_JOYPAD {
        if let Some(probe) = crate::PROBE.get() {
            let pad = PROBE_PAD.load(Ordering::Relaxed);
            if id == 256 {
                probe.input(pad);
                return pad as i16;
            }
            let pressed = pad & 1u16.checked_shl(id).unwrap_or(0);
            probe.input(pressed);
            return i16::from(pressed != 0);
        }
    }
    ACTIVE_CTX.with(|cell| {
        let borrow = cell.borrow();
        let Some(ctx) = borrow.as_ref() else {
            return 0;
        };
        match device & 0xFF {
            RETRO_DEVICE_JOYPAD => {
                if id == 256 {
                    // RETRO_DEVICE_ID_JOYPAD_MASK
                    return ctx.input_bitmasks[port as usize] as i16;
                }
                if id < 16 && (ctx.input_bitmasks[port as usize] & (1 << id)) != 0 {
                    1
                } else {
                    0
                }
            }
            5 /* RETRO_DEVICE_ANALOG */ => {
                if index < 2 && id < 2 {
                    let value =
                        ctx.analog_axes[port as usize][(index as usize) * 2 + (id as usize)];
                    // The host mirrors D-pad right onto the left stick.
                    if port == 0 && index == 0 && id == 0 && value > 0 {
                        if let Some(probe) = crate::PROBE.get() {
                            probe.input(
                                ctx.input_bitmasks[0] & (1 << RETRO_DEVICE_ID_JOYPAD_RIGHT),
                            );
                        }
                    }
                    value
                } else if index == 2 && id < 16 {
                    // RETRO_DEVICE_INDEX_ANALOG_BUTTON (ex.: gatilhos analógicos L2/R2)
                    if (ctx.input_bitmasks[port as usize] & (1 << id)) != 0 {
                        32767
                    } else {
                        0
                    }
                } else {
                    0
                }
            }
            6 /* RETRO_DEVICE_POINTER */ => {
                let live_pressed = POINTER_PRESSED.load(Ordering::Acquire);
                let pulse_pressed = ctx.touch_frames_remaining > 0;
                match id {
                    0 /* RETRO_DEVICE_ID_POINTER_X */ => {
                        if live_pressed {
                            POINTER_X.load(Ordering::Relaxed)
                        } else {
                            ctx.touch_x
                        }
                    }
                    1 /* RETRO_DEVICE_ID_POINTER_Y */ => {
                        if live_pressed {
                            POINTER_Y.load(Ordering::Relaxed)
                        } else {
                            ctx.touch_y
                        }
                    }
                    2 /* RETRO_DEVICE_ID_POINTER_PRESSED */ => {
                        i16::from(live_pressed || pulse_pressed)
                    }
                    3 /* RETRO_DEVICE_ID_POINTER_COUNT */ => {
                        i16::from(live_pressed || pulse_pressed)
                    }
                    _ => 0,
                }
            }
            _ => 0,
        }
    })
}
