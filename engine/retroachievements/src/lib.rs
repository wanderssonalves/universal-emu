//! Integração real com RetroAchievements usando a biblioteca oficial `rcheevos` (`rc_client` + `rc_libretro`).

use std::ffi::{c_char, c_int, c_void, CStr, CString};
use std::ptr;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Condvar, Mutex, MutexGuard, OnceLock};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use serde::Serialize;

pub const RC_OK: c_int = 0;

// Eventos de rc_client
const RC_CLIENT_EVENT_ACHIEVEMENT_TRIGGERED: u32 = 1;
const RC_CLIENT_EVENT_ACHIEVEMENT_PROGRESS_INDICATOR_SHOW: u32 = 7;
const RC_CLIENT_EVENT_ACHIEVEMENT_PROGRESS_INDICATOR_HIDE: u32 = 8;
const RC_CLIENT_EVENT_ACHIEVEMENT_PROGRESS_INDICATOR_UPDATE: u32 = 9;
const RC_CLIENT_EVENT_RESET: u32 = 14;
const RC_CLIENT_EVENT_GAME_COMPLETED: u32 = 15;
const RC_CLIENT_EVENT_SERVER_ERROR: u32 = 16;
const RC_CLIENT_EVENT_DISCONNECTED: u32 = 17;
const RC_CLIENT_EVENT_RECONNECTED: u32 = 18;

const RC_CLIENT_ACHIEVEMENT_CATEGORY_PROMOTED_AND_UNPROMOTED: c_int = 3;
const RC_CLIENT_ACHIEVEMENT_LIST_GROUPING_LOCK_STATE: c_int = 0;
const RC_CLIENT_ACHIEVEMENT_STATE_UNLOCKED: u8 = 2;
const RC_CLIENT_ACHIEVEMENT_UNLOCKED_CASUAL: u8 = 1;
const RC_CLIENT_ACHIEVEMENT_UNLOCKED_HARDCORE: u8 = 2;

#[repr(C)]
struct rc_client_t {
    _private: [u8; 0],
}

#[repr(C)]
struct rc_client_async_handle_t {
    _private: [u8; 0],
}

#[repr(C)]
struct rc_api_request_t {
    url: *const c_char,
    post_data: *const c_char,
    content_type: *const c_char,
}

#[repr(C)]
struct rc_api_server_response_t {
    body: *const c_char,
    body_length: usize,
    http_status_code: c_int,
}

#[repr(C)]
struct rc_client_user_t {
    display_name: *const c_char,
    username: *const c_char,
    token: *const c_char,
    score: u32,
    score_casual: u32,
    num_unread_messages: u32,
    avatar_url: *const c_char,
    avatar_last_updated: i64,
}

#[repr(C)]
struct rc_client_game_t {
    id: u32,
    console_id: u32,
    title: *const c_char,
    hash: *const c_char,
    badge_name: *const c_char,
    badge_url: *const c_char,
}

#[repr(C)]
struct rc_client_user_game_summary_t {
    num_promoted_achievements: u32,
    num_unpromoted_achievements: u32,
    num_unlocked_achievements: u32,
    num_unsupported_achievements: u32,
    points_available: u32,
    points_unlocked: u32,
    beaten_time: i64,
    completed_time: i64,
}

#[repr(C)]
struct rc_client_achievement_t {
    title: *const c_char,
    description: *const c_char,
    badge_name: [c_char; 8],
    measured_progress: [c_char; 24],
    measured_percent: f32,
    id: u32,
    points: u32,
    unlock_time: i64,
    state: u8,
    category: u8,
    bucket: u8,
    unlocked: u8,
    rarity: f32,
    rarity_hardcore: f32,
    achievement_type: u8,
    badge_url: *const c_char,
    badge_locked_url: *const c_char,
}

#[repr(C)]
struct rc_client_achievement_bucket_t {
    achievements: *const *const rc_client_achievement_t,
    num_achievements: u32,
    label: *const c_char,
    subset_id: u32,
    bucket_type: u8,
}

#[repr(C)]
struct rc_client_achievement_list_t {
    buckets: *const rc_client_achievement_bucket_t,
    num_buckets: u32,
}

#[repr(C)]
struct rc_client_server_error_t {
    error_message: *const c_char,
    api: *const c_char,
    result: c_int,
    related_id: u32,
}

#[repr(C)]
struct rc_client_event_t {
    event_type: u32,
    achievement: *const rc_client_achievement_t,
    leaderboard: *const c_void,
    leaderboard_tracker: *const c_void,
    leaderboard_scoreboard: *const c_void,
    server_error: *const rc_client_server_error_t,
    subset: *const c_void,
}

// rc_libretro memory regions
const RC_LIBRETRO_MAX_MEMORY_REGIONS: usize = 32;

#[repr(C)]
pub struct rc_libretro_memory_regions_t {
    pub data: [*mut u8; RC_LIBRETRO_MAX_MEMORY_REGIONS],
    pub size: [usize; RC_LIBRETRO_MAX_MEMORY_REGIONS],
    pub total_size: usize,
    pub count: u32,
}

impl Default for rc_libretro_memory_regions_t {
    fn default() -> Self {
        Self {
            data: [ptr::null_mut(); RC_LIBRETRO_MAX_MEMORY_REGIONS],
            size: [0; RC_LIBRETRO_MAX_MEMORY_REGIONS],
            total_size: 0,
            count: 0,
        }
    }
}

#[repr(C)]
pub struct rc_libretro_core_memory_info_t {
    pub data: *mut u8,
    pub size: usize,
}

#[repr(C)]
pub struct retro_memory_descriptor_ffi {
    pub flags: u64,
    pub ptr: *mut c_void,
    pub offset: usize,
    pub start: usize,
    pub select: usize,
    pub disconnect: usize,
    pub len: usize,
    pub addrspace: *const c_char,
}

#[repr(C)]
pub struct retro_memory_map_ffi {
    pub descriptors: *const retro_memory_descriptor_ffi,
    pub num_descriptors: u32,
}

pub type RcLibretroGetCoreMemoryInfoFn =
    unsafe extern "C" fn(id: u32, info: *mut rc_libretro_core_memory_info_t);

type RcClientReadMemoryFn =
    unsafe extern "C" fn(address: u32, buffer: *mut u8, num_bytes: u32, client: *mut rc_client_t) -> u32;
type RcClientServerCallbackFn =
    unsafe extern "C" fn(server_response: *const rc_api_server_response_t, callback_data: *mut c_void);
type RcClientServerCallFn = unsafe extern "C" fn(
    request: *const rc_api_request_t,
    callback: RcClientServerCallbackFn,
    callback_data: *mut c_void,
    client: *mut rc_client_t,
);
type RcClientCallbackFn = unsafe extern "C" fn(
    result: c_int,
    error_message: *const c_char,
    client: *mut rc_client_t,
    userdata: *mut c_void,
);
type RcClientEventHandlerFn =
    unsafe extern "C" fn(event: *const rc_client_event_t, client: *mut rc_client_t);
type RcGetTimeMillisecsFn = unsafe extern "C" fn(client: *const rc_client_t) -> u64;

extern "C" {
    fn rc_client_create(
        read_memory_function: RcClientReadMemoryFn,
        server_call_function: RcClientServerCallFn,
    ) -> *mut rc_client_t;
    fn rc_client_destroy(client: *mut rc_client_t);
    fn rc_client_set_hardcore_enabled(client: *mut rc_client_t, enabled: c_int);
    fn rc_client_get_hardcore_enabled(client: *const rc_client_t) -> c_int;
    fn rc_client_set_get_time_millisecs_function(
        client: *mut rc_client_t,
        handler: RcGetTimeMillisecsFn,
    );
    fn rc_client_set_event_handler(client: *mut rc_client_t, handler: RcClientEventHandlerFn);
    fn rc_client_begin_login_with_password(
        client: *mut rc_client_t,
        username: *const c_char,
        password: *const c_char,
        callback: RcClientCallbackFn,
        callback_userdata: *mut c_void,
    ) -> *mut rc_client_async_handle_t;
    fn rc_client_begin_login_with_token(
        client: *mut rc_client_t,
        username: *const c_char,
        token: *const c_char,
        callback: RcClientCallbackFn,
        callback_userdata: *mut c_void,
    ) -> *mut rc_client_async_handle_t;
    fn rc_client_logout(client: *mut rc_client_t);
    fn rc_client_get_user_info(client: *const rc_client_t) -> *const rc_client_user_t;
    fn rc_client_get_user_game_summary(
        client: *const rc_client_t,
        summary: *mut rc_client_user_game_summary_t,
    );
    fn rc_client_begin_identify_and_load_game(
        client: *mut rc_client_t,
        console_id: u32,
        file_path: *const c_char,
        data: *const u8,
        data_size: usize,
        callback: RcClientCallbackFn,
        callback_userdata: *mut c_void,
    ) -> *mut rc_client_async_handle_t;
    fn rc_client_is_game_loaded(client: *const rc_client_t) -> c_int;
    fn rc_client_unload_game(client: *mut rc_client_t);
    fn rc_client_get_game_info(client: *const rc_client_t) -> *const rc_client_game_t;
    fn rc_client_create_achievement_list(
        client: *mut rc_client_t,
        category: c_int,
        grouping: c_int,
    ) -> *mut rc_client_achievement_list_t;
    fn rc_client_destroy_achievement_list(list: *mut rc_client_achievement_list_t);
    fn rc_client_do_frame(client: *mut rc_client_t);
    fn rc_client_idle(client: *mut rc_client_t);
    fn rc_client_reset(client: *mut rc_client_t);

    fn rc_libretro_memory_init(
        regions: *mut rc_libretro_memory_regions_t,
        mmap: *const retro_memory_map_ffi,
        get_core_memory_info: Option<RcLibretroGetCoreMemoryInfoFn>,
        console_id: u32,
    ) -> c_int;
    fn rc_libretro_memory_destroy(regions: *mut rc_libretro_memory_regions_t);
    fn rc_libretro_memory_read(
        regions: *const rc_libretro_memory_regions_t,
        address: u32,
        buffer: *mut u8,
        num_bytes: u32,
    ) -> u32;
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct RaUserInfo {
    pub username: String,
    pub display_name: String,
    pub token: String,
    pub score: u32,
    pub score_casual: u32,
    pub avatar_url: String,
    pub hardcore: bool,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct RaAchievement {
    pub id: u32,
    pub title: String,
    pub description: String,
    pub points: u32,
    pub unlocked: bool,
    pub unlocked_hardcore: bool,
    pub unlock_time: i64,
    pub badge_url: String,
    pub badge_locked_url: String,
    pub measured_progress: String,
    pub measured_percent: f32,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct RaGameSummary {
    pub game_id: u32,
    pub console_id: u32,
    pub title: String,
    pub hash: String,
    pub badge_url: String,
    pub total_achievements: u32,
    pub unlocked_achievements: u32,
    pub points_available: u32,
    pub points_unlocked: u32,
    pub hardcore: bool,
    pub achievements: Vec<RaAchievement>,
}

#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct RaEvent {
    pub kind: String,
    pub achievement_id: u32,
    pub title: String,
    pub description: String,
    pub points: u32,
    pub hardcore: bool,
    pub badge_url: String,
    pub message: String,
}

struct SendClientPtr(*mut rc_client_t);
unsafe impl Send for SendClientPtr {}

impl Drop for SendClientPtr {
    fn drop(&mut self) {
        if !self.0.is_null() {
            unsafe { rc_client_destroy(self.0) };
            self.0 = ptr::null_mut();
        }
    }
}

struct RaState {
    client: SendClientPtr,
    memory: rc_libretro_memory_regions_t,
    events: Vec<RaEvent>,
}

unsafe impl Send for RaState {}

static RA_ACTIVE: AtomicBool = AtomicBool::new(false);
static RA_STATE: OnceLock<Mutex<RaState>> = OnceLock::new();
static HTTP_CLIENT: OnceLock<reqwest::blocking::Client> = OnceLock::new();

/// Retorna `true` somente quando há sessão autenticada ativa no RetroAchievements.
/// Permite fast-path lock-free a 60 Hz na thread de emulação quando deslogado.
pub fn is_active() -> bool {
    RA_ACTIVE.load(Ordering::Acquire)
}

fn lock_recover<T>(m: &Mutex<T>) -> MutexGuard<'_, T> {
    m.lock().unwrap_or_else(|e| e.into_inner())
}

fn http_client() -> &'static reqwest::blocking::Client {
    HTTP_CLIENT.get_or_init(|| {
        reqwest::blocking::Client::builder()
            .user_agent("UniversalEmu/0.1.0 (Windows; RetroAchievements)")
            .timeout(Duration::from_secs(15))
            .build()
            .expect("reqwest client")
    })
}

fn cstr_opt(ptr: *const c_char) -> String {
    if ptr.is_null() {
        return String::new();
    }
    unsafe { CStr::from_ptr(ptr).to_string_lossy().into_owned() }
}

unsafe extern "C" fn get_time_millisecs(_client: *const rc_client_t) -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

unsafe extern "C" fn read_memory_cb(
    address: u32,
    buffer: *mut u8,
    num_bytes: u32,
    _client: *mut rc_client_t,
) -> u32 {
    if buffer.is_null() || num_bytes == 0 {
        return 0;
    }
    let Some(lock) = RA_STATE.get() else {
        return 0;
    };
    let Ok(state) = lock.try_lock() else {
        return 0;
    };
    if state.memory.count == 0 {
        return 0;
    }
    rc_libretro_memory_read(&state.memory, address, buffer, num_bytes)
}

struct ServerCallbackPtr(RcClientServerCallbackFn, *mut c_void);
unsafe impl Send for ServerCallbackPtr {}

unsafe extern "C" fn server_call_cb(
    request: *const rc_api_request_t,
    callback: RcClientServerCallbackFn,
    callback_data: *mut c_void,
    _client: *mut rc_client_t,
) {
    if request.is_null() {
        return;
    }
    let url = cstr_opt((*request).url);
    let post_data = if (*request).post_data.is_null() {
        None
    } else {
        Some(cstr_opt((*request).post_data))
    };
    let content_type = if (*request).content_type.is_null() {
        "application/x-www-form-urlencoded".to_string()
    } else {
        cstr_opt((*request).content_type)
    };

    let cb_ptr = ServerCallbackPtr(callback, callback_data);
    std::thread::spawn(move || {
        let client = http_client();
        let res = match post_data {
            Some(body) => client
                .post(&url)
                .header("Content-Type", &content_type)
                .body(body)
                .send(),
            None => client.get(&url).send(),
        };

        let (status_code, body_bytes) = match res {
            Ok(resp) => {
                let code = resp.status().as_u16() as c_int;
                let bytes = resp.bytes().map(|b| b.to_vec()).unwrap_or_default();
                (code, bytes)
            }
            Err(_) => (-2, Vec::new()),
        };

        let server_resp = rc_api_server_response_t {
            body: if body_bytes.is_empty() {
                ptr::null()
            } else {
                body_bytes.as_ptr() as *const c_char
            },
            body_length: body_bytes.len(),
            http_status_code: status_code,
        };
        let cb = cb_ptr;
        unsafe {
            (cb.0)(&server_resp, cb.1);
        }
    });
}

unsafe extern "C" fn event_handler_cb(event: *const rc_client_event_t, client: *mut rc_client_t) {
    if event.is_null() {
        return;
    }
    let ev = &*event;
    let hardcore = rc_client_get_hardcore_enabled(client) != 0;

    let ra_event = match ev.event_type {
        RC_CLIENT_EVENT_ACHIEVEMENT_TRIGGERED if !ev.achievement.is_null() => {
            let ach = &*ev.achievement;
            Some(RaEvent {
                kind: "achievement_triggered".to_string(),
                achievement_id: ach.id,
                title: cstr_opt(ach.title),
                description: cstr_opt(ach.description),
                points: ach.points,
                hardcore,
                badge_url: cstr_opt(ach.badge_url),
                message: format!("Conquista desbloqueada: {}", cstr_opt(ach.title)),
            })
        }
        RC_CLIENT_EVENT_GAME_COMPLETED => Some(RaEvent {
            kind: "game_completed".to_string(),
            achievement_id: 0,
            title: "Jogo Masterizado!".to_string(),
            description: "Todas as conquistas deste jogo foram desbloqueadas.".to_string(),
            points: 0,
            hardcore,
            badge_url: String::new(),
            message: "Todas as conquistas deste jogo foram desbloqueadas!".to_string(),
        }),
        RC_CLIENT_EVENT_ACHIEVEMENT_PROGRESS_INDICATOR_SHOW
        | RC_CLIENT_EVENT_ACHIEVEMENT_PROGRESS_INDICATOR_UPDATE
            if !ev.achievement.is_null() =>
        {
            let ach = &*ev.achievement;
            Some(RaEvent {
                kind: "progress".to_string(),
                achievement_id: ach.id,
                title: cstr_opt(ach.title),
                description: cstr_opt(ach.measured_progress.as_ptr()),
                points: ach.points,
                hardcore,
                badge_url: cstr_opt(ach.badge_url),
                message: cstr_opt(ach.measured_progress.as_ptr()),
            })
        }
        RC_CLIENT_EVENT_ACHIEVEMENT_PROGRESS_INDICATOR_HIDE => Some(RaEvent {
            kind: "progress_hide".to_string(),
            achievement_id: 0,
            title: String::new(),
            description: String::new(),
            points: 0,
            hardcore,
            badge_url: String::new(),
            message: String::new(),
        }),
        RC_CLIENT_EVENT_RESET => Some(RaEvent {
            kind: "reset_required".to_string(),
            achievement_id: 0,
            title: String::new(),
            description: String::new(),
            points: 0,
            hardcore,
            badge_url: String::new(),
            message: "Hardcore ativado: reinicie o jogo se necessário.".to_string(),
        }),
        RC_CLIENT_EVENT_SERVER_ERROR if !ev.server_error.is_null() => {
            let err = &*ev.server_error;
            Some(RaEvent {
                kind: "server_error".to_string(),
                achievement_id: err.related_id,
                title: cstr_opt(err.api),
                description: cstr_opt(err.error_message),
                points: 0,
                hardcore,
                badge_url: String::new(),
                message: cstr_opt(err.error_message),
            })
        }
        RC_CLIENT_EVENT_DISCONNECTED => Some(RaEvent {
            kind: "disconnected".to_string(),
            achievement_id: 0,
            title: "RetroAchievements".to_string(),
            description: "Sem conexão; desbloqueio pendente.".to_string(),
            points: 0,
            hardcore,
            badge_url: String::new(),
            message: "Sem conexão com RetroAchievements.".to_string(),
        }),
        RC_CLIENT_EVENT_RECONNECTED => Some(RaEvent {
            kind: "reconnected".to_string(),
            achievement_id: 0,
            title: "RetroAchievements".to_string(),
            description: "Reconectado e conquistas sincronizadas.".to_string(),
            points: 0,
            hardcore,
            badge_url: String::new(),
            message: "Reconectado ao RetroAchievements.".to_string(),
        }),
        _ => None,
    };

    if let Some(item) = ra_event {
        if let Some(lock) = RA_STATE.get() {
            if let Ok(mut state) = lock.try_lock() {
                state.events.push(item);
            }
        }
    }
}

fn state_lock() -> &'static Mutex<RaState> {
    RA_STATE.get_or_init(|| unsafe {
        let client = rc_client_create(read_memory_cb, server_call_cb);
        rc_client_set_get_time_millisecs_function(client, get_time_millisecs);
        rc_client_set_event_handler(client, event_handler_cb);
        rc_client_set_hardcore_enabled(client, 1);
        Mutex::new(RaState {
            client: SendClientPtr(client),
            memory: rc_libretro_memory_regions_t::default(),
            events: Vec::new(),
        })
    })
}

struct AsyncWaiter {
    done: Mutex<Option<Result<(), String>>>,
    cv: Condvar,
}

unsafe extern "C" fn async_waiter_cb(
    result: c_int,
    error_message: *const c_char,
    _client: *mut rc_client_t,
    userdata: *mut c_void,
) {
    let waiter = &*(userdata as *const AsyncWaiter);
    let outcome = if result == RC_OK {
        Ok(())
    } else {
        let msg = cstr_opt(error_message);
        Err(if msg.is_empty() {
            format!("RetroAchievements error {result}")
        } else {
            msg
        })
    };
    let mut guard = lock_recover(&waiter.done);
    *guard = Some(outcome);
    waiter.cv.notify_all();
}

fn run_async_wait<F>(starter: F) -> Result<(), String>
where
    F: FnOnce(*mut rc_client_t, RcClientCallbackFn, *mut c_void),
{
    let waiter = Arc::new(AsyncWaiter {
        done: Mutex::new(None),
        cv: Condvar::new(),
    });
    let waiter_ptr = Arc::as_ptr(&waiter) as *mut c_void;

    {
        let guard = lock_recover(state_lock());
        starter(guard.client.0, async_waiter_cb, waiter_ptr);
    }

    let mut done_guard = lock_recover(&waiter.done);
    while done_guard.is_none() {
        let (g, timeout) = waiter
            .cv
            .wait_timeout(done_guard, Duration::from_secs(20))
            .unwrap_or_else(|e| e.into_inner());
        done_guard = g;
        if timeout.timed_out() && done_guard.is_none() {
            return Err("Tempo esgotado ao comunicar com RetroAchievements".to_string());
        }
    }
    done_guard
        .take()
        .unwrap_or_else(|| Err("Estado interno inesperado ao aguardar RetroAchievements".to_string()))
}

pub fn login_with_password(username: &str, password: &str) -> Result<RaUserInfo, String> {
    let u = CString::new(username).map_err(|_| "Usuário inválido")?;
    let p = CString::new(password).map_err(|_| "Senha inválida")?;
    run_async_wait(|client, cb, ud| unsafe {
        rc_client_begin_login_with_password(client, u.as_ptr(), p.as_ptr(), cb, ud);
    })?;
    let info = get_user_info().ok_or_else(|| "Usuário não autenticado".to_string())?;
    RA_ACTIVE.store(true, Ordering::Release);
    Ok(info)
}

pub fn login_with_token(username: &str, token: &str) -> Result<RaUserInfo, String> {
    let u = CString::new(username).map_err(|_| "Usuário inválido")?;
    let t = CString::new(token).map_err(|_| "Token inválido")?;
    run_async_wait(|client, cb, ud| unsafe {
        rc_client_begin_login_with_token(client, u.as_ptr(), t.as_ptr(), cb, ud);
    })?;
    let info = get_user_info().ok_or_else(|| "Sessão expirada".to_string())?;
    RA_ACTIVE.store(true, Ordering::Release);
    Ok(info)
}

pub fn logout() {
    RA_ACTIVE.store(false, Ordering::Release);
    if let Some(lock) = RA_STATE.get() {
        let guard = lock_recover(lock);
        unsafe {
            rc_client_logout(guard.client.0);
        }
    }
}

pub fn get_user_info() -> Option<RaUserInfo> {
    let guard = lock_recover(state_lock());
    unsafe {
        let user = rc_client_get_user_info(guard.client.0);
        if user.is_null() {
            return None;
        }
        let u = &*user;
        Some(RaUserInfo {
            username: cstr_opt(u.username),
            display_name: cstr_opt(u.display_name),
            token: cstr_opt(u.token),
            score: u.score,
            score_casual: u.score_casual,
            avatar_url: cstr_opt(u.avatar_url),
            hardcore: rc_client_get_hardcore_enabled(guard.client.0) != 0,
        })
    }
}

pub fn set_hardcore(enabled: bool) {
    let guard = lock_recover(state_lock());
    unsafe {
        rc_client_set_hardcore_enabled(guard.client.0, if enabled { 1 } else { 0 });
    }
}

pub fn load_game(console_id: u32, rom_path: &str) -> Result<RaGameSummary, String> {
    let path_c = CString::new(rom_path).map_err(|_| "Caminho de ROM inválido")?;
    run_async_wait(|client, cb, ud| unsafe {
        rc_client_begin_identify_and_load_game(
            client,
            console_id,
            path_c.as_ptr(),
            ptr::null(),
            0,
            cb,
            ud,
        );
    })?;
    get_game_summary().ok_or_else(|| "Jogo não identificado no RetroAchievements".to_string())
}

pub fn get_game_summary() -> Option<RaGameSummary> {
    let guard = lock_recover(state_lock());
    unsafe {
        if rc_client_is_game_loaded(guard.client.0) == 0 {
            return None;
        }
        let game_ptr = rc_client_get_game_info(guard.client.0);
        if game_ptr.is_null() {
            return None;
        }
        let game = &*game_ptr;
        let mut summary = std::mem::zeroed::<rc_client_user_game_summary_t>();
        rc_client_get_user_game_summary(guard.client.0, &mut summary);

        let mut achievements = Vec::new();
        let list_ptr = rc_client_create_achievement_list(
            guard.client.0,
            RC_CLIENT_ACHIEVEMENT_CATEGORY_PROMOTED_AND_UNPROMOTED,
            RC_CLIENT_ACHIEVEMENT_LIST_GROUPING_LOCK_STATE,
        );
        if !list_ptr.is_null() {
            let list = &*list_ptr;
            let buckets = std::slice::from_raw_parts(list.buckets, list.num_buckets as usize);
            for bucket in buckets {
                let achs = std::slice::from_raw_parts(
                    bucket.achievements,
                    bucket.num_achievements as usize,
                );
                for &ach_ptr in achs {
                    if ach_ptr.is_null() {
                        continue;
                    }
                    let ach = &*ach_ptr;
                    achievements.push(RaAchievement {
                        id: ach.id,
                        title: cstr_opt(ach.title),
                        description: cstr_opt(ach.description),
                        points: ach.points,
                        unlocked: ach.state == RC_CLIENT_ACHIEVEMENT_STATE_UNLOCKED
                            || (ach.unlocked & RC_CLIENT_ACHIEVEMENT_UNLOCKED_CASUAL) != 0
                            || (ach.unlocked & RC_CLIENT_ACHIEVEMENT_UNLOCKED_HARDCORE) != 0,
                        unlocked_hardcore: (ach.unlocked & RC_CLIENT_ACHIEVEMENT_UNLOCKED_HARDCORE)
                            != 0,
                        unlock_time: ach.unlock_time,
                        badge_url: cstr_opt(ach.badge_url),
                        badge_locked_url: cstr_opt(ach.badge_locked_url),
                        measured_progress: cstr_opt(ach.measured_progress.as_ptr()),
                        measured_percent: ach.measured_percent,
                    });
                }
            }
            rc_client_destroy_achievement_list(list_ptr);
        }

        Some(RaGameSummary {
            game_id: game.id,
            console_id: game.console_id,
            title: cstr_opt(game.title),
            hash: cstr_opt(game.hash),
            badge_url: cstr_opt(game.badge_url),
            total_achievements: summary.num_promoted_achievements,
            unlocked_achievements: summary.num_unlocked_achievements,
            points_available: summary.points_available,
            points_unlocked: summary.points_unlocked,
            hardcore: rc_client_get_hardcore_enabled(guard.client.0) != 0,
            achievements,
        })
    }
}

/// Inicializa o mapeamento de memória libretro usado pelo `rcheevos`.
///
/// # Safety
/// `mmap` deve ser nulo ou apontar para um `retro_memory_map_ffi` válido cujos
/// descritores permaneçam válidos durante a chamada. `get_core_memory_info`, se
/// presente, deve seguir a ABI esperada por `rc_libretro_memory_init`.
pub unsafe fn init_libretro_memory(
    mmap: *const retro_memory_map_ffi,
    get_core_memory_info: Option<RcLibretroGetCoreMemoryInfoFn>,
    console_id: u32,
) {
    let mut guard = lock_recover(state_lock());
    rc_libretro_memory_destroy(&mut guard.memory);
    guard.memory = rc_libretro_memory_regions_t::default();
    rc_libretro_memory_init(&mut guard.memory, mmap, get_core_memory_info, console_id);
}

pub fn clear_libretro_memory() {
    let mut guard = lock_recover(state_lock());
    unsafe {
        rc_libretro_memory_destroy(&mut guard.memory);
    }
    guard.memory = rc_libretro_memory_regions_t::default();
}

pub fn unload_game() {
    let mut guard = lock_recover(state_lock());
    unsafe {
        rc_client_unload_game(guard.client.0);
        rc_libretro_memory_destroy(&mut guard.memory);
    }
    guard.memory = rc_libretro_memory_regions_t::default();
}

pub fn do_frame() {
    if !RA_ACTIVE.load(Ordering::Relaxed) {
        return;
    }
    if let Ok(guard) = state_lock().try_lock() {
        unsafe {
            rc_client_do_frame(guard.client.0);
        }
    }
}

pub fn idle() {
    if !RA_ACTIVE.load(Ordering::Relaxed) {
        return;
    }
    if let Ok(guard) = state_lock().try_lock() {
        unsafe {
            rc_client_idle(guard.client.0);
        }
    }
}

pub fn reset() {
    let guard = lock_recover(state_lock());
    unsafe {
        rc_client_reset(guard.client.0);
    }
}

pub fn poll_events() -> Vec<RaEvent> {
    let mut guard = lock_recover(state_lock());
    std::mem::take(&mut guard.events)
}

pub fn console_id_from_system(system: &str) -> u32 {
    match system {
        "Mega Drive" | "Genesis" => 1,
        "Nintendo 64" => 2,
        "Super Nintendo" => 3,
        "Game Boy" => 4,
        "Game Boy Advance" => 5,
        "Game Boy Color" => 6,
        "NES" | "Nintendo" => 7,
        "PC Engine" => 8,
        "Sega CD" => 9,
        "Master System" => 11,
        "PlayStation 1" => 12,
        "Game Gear" => 15,
        "GameCube" => 16,
        "Nintendo DS" => 18,
        "Wii" => 19,
        "Wii U" => 20,
        "PlayStation 2" => 21,
        "Arcade" => 27,
        "Saturn" => 39,
        "Dreamcast" => 40,
        "PSP" => 41,
        "Nintendo 3DS" => 62,
        _ => 0,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ra_inactive_by_default_and_do_frame_skips_init_and_lock() {
        assert!(!is_active());
        do_frame();
        idle();
        logout();
        assert!(!is_active());
        assert!(
            RA_STATE.get().is_none(),
            "do_frame/idle/logout must not initialize or lock RA_STATE when logged out"
        );
    }
}
