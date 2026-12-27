//! Parser dinâmico de opções de core libretro (v0/v1/v2), persistência JSON e overrides.

use std::collections::HashMap;
use std::ffi::{c_char, c_void, CStr};
use std::path::{Path, PathBuf};
use std::sync::atomic::Ordering;
use std::sync::{OnceLock, RwLock};

use crate::ffi_types::*;

use super::VARS_DIRTY_GLOBAL;

static CORE_OPTIONS_STORE: OnceLock<RwLock<CoreOptionsStore>> = OnceLock::new();

const MAX_CORE_OPTIONS_COUNT: usize = 2048;

/// Definição normalizada de uma opção de core libretro (v0, v1 ou v2).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CoreOptionEntry {
    pub key: String,
    pub desc: String,
    pub info: String,
    pub category: String,
    pub values: Vec<String>,
    pub default_value: String,
    pub current_value: String,
}

#[derive(Debug, Default)]
struct CoreOptionsStore {
    core_id: String,
    system_dir: Option<PathBuf>,
    entries: Vec<CoreOptionEntry>,
    overrides: HashMap<String, String>,
}

fn core_options_store() -> &'static RwLock<CoreOptionsStore> {
    CORE_OPTIONS_STORE.get_or_init(|| RwLock::new(CoreOptionsStore::default()))
}

pub fn sanitize_core_id(raw: &str) -> String {
    let lower = raw.trim().to_ascii_lowercase();
    let stripped = lower
        .strip_suffix("_libretro_android")
        .or_else(|| lower.strip_suffix("_libretro"))
        .unwrap_or(&lower);
    stripped
        .chars()
        .filter(|c| c.is_ascii_alphanumeric() || *c == '_' || *c == '-')
        .collect()
}

fn core_options_file_path(system_dir: &Path, core_id: &str) -> Option<PathBuf> {
    let clean_id = sanitize_core_id(core_id);
    if clean_id.is_empty() {
        return None;
    }
    let base = match system_dir.parent() {
        Some(p) if !p.as_os_str().is_empty() => p.to_path_buf(),
        _ => system_dir.join(".."),
    };
    Some(base.join("core_options").join(format!("{clean_id}.json")))
}

fn load_persisted_core_options(system_dir: &Path, core_id: &str) -> HashMap<String, String> {
    let Some(path) = core_options_file_path(system_dir, core_id) else {
        return HashMap::new();
    };
    let Ok(raw) = std::fs::read_to_string(&path) else {
        return HashMap::new();
    };
    let Ok(serde_json::Value::Object(map)) = serde_json::from_str::<serde_json::Value>(&raw) else {
        return HashMap::new();
    };
    let mut out = HashMap::with_capacity(map.len());
    for (k, v) in map {
        if let Some(s) = v.as_str() {
            out.insert(k, s.to_string());
        }
    }
    out
}

fn persist_core_options(system_dir: &Path, core_id: &str, overrides: &HashMap<String, String>) {
    let Some(path) = core_options_file_path(system_dir, core_id) else {
        return;
    };
    if let Some(parent) = path.parent() {
        let _ = std::fs::create_dir_all(parent);
    }
    let mut map = serde_json::Map::with_capacity(overrides.len());
    for (k, v) in overrides {
        map.insert(k.clone(), serde_json::Value::String(v.clone()));
    }
    if let Ok(json) = serde_json::to_string_pretty(&serde_json::Value::Object(map)) {
        let _ = std::fs::write(&path, json);
    }
}

pub(super) fn init_core_options_session(core_id: &str, system_dir: &CStr) {
    let clean_id = sanitize_core_id(core_id);
    let sys_path = system_dir.to_str().ok().map(PathBuf::from);
    let loaded = sys_path
        .as_deref()
        .map(|p| load_persisted_core_options(p, &clean_id))
        .unwrap_or_default();

    if let Ok(mut store) = core_options_store().write() {
        store.core_id = clean_id;
        store.system_dir = sys_path;
        store.entries.clear();
        store.overrides = loaded;
    }
}

pub(super) fn clear_core_options_session() {
    if let Ok(mut store) = core_options_store().write() {
        store.core_id.clear();
        store.system_dir = None;
        store.entries.clear();
        store.overrides.clear();
    }
}

pub(super) fn register_core_options(mut entries: Vec<CoreOptionEntry>) {
    if let Ok(mut store) = core_options_store().write() {
        for entry in &mut entries {
            if let Some(overridden) = store.overrides.get(&entry.key) {
                entry.current_value = overridden.clone();
            } else if entry.current_value.is_empty() {
                entry.current_value = entry.default_value.clone();
            }
        }
        store.entries = entries;
    }
}

pub(super) fn lookup_core_option_override(key: &str) -> Option<String> {
    core_options_store()
        .read()
        .ok()
        .and_then(|store| store.overrides.get(key).cloned())
}

pub(super) fn lookup_core_option_entry_value(key: &str) -> Option<String> {
    core_options_store().read().ok().and_then(|store| {
        store
            .entries
            .iter()
            .find(|e| e.key == key)
            .map(|e| e.current_value.clone())
            .filter(|v| !v.is_empty())
    })
}

/// Retorna a lista atual de opções registradas pelo core ativo.
pub fn get_core_options() -> Vec<CoreOptionEntry> {
    core_options_store()
        .read()
        .map(|store| store.entries.clone())
        .unwrap_or_default()
}

/// Serializa as opções do core ativo como array JSON de `CoreOptionEntry`.
pub fn get_core_options_json() -> String {
    let entries = get_core_options();
    let json_items: Vec<serde_json::Value> = entries
        .into_iter()
        .map(|e| {
            serde_json::json!({
                "key": e.key,
                "desc": e.desc,
                "info": e.info,
                "category": e.category,
                "values": e.values,
                "default_value": e.default_value,
                "current_value": e.current_value,
            })
        })
        .collect();
    serde_json::to_string(&json_items).unwrap_or_else(|_| "[]".to_string())
}

/// Define uma opção de core em tempo real, persiste em `<system_dir>/../core_options/<core_id>.json`
/// e marca `VARS_DIRTY_GLOBAL = true` para notificar o core via `GET_VARIABLE_UPDATE`.
pub fn set_core_option(key: &str, value: &str) -> bool {
    let trimmed_key = key.trim();
    if trimmed_key.is_empty() {
        return false;
    }

    let snapshot = if let Ok(mut store) = core_options_store().write() {
        store
            .overrides
            .insert(trimmed_key.to_string(), value.to_string());
        for entry in &mut store.entries {
            if entry.key == trimmed_key {
                entry.current_value = value.to_string();
            }
        }
        Some((
            store.system_dir.clone(),
            store.core_id.clone(),
            store.overrides.clone(),
        ))
    } else {
        None
    };

    if let Some((Some(sys_dir), core_id, overrides)) = snapshot {
        persist_core_options(&sys_dir, &core_id, &overrides);
    }

    VARS_DIRTY_GLOBAL.store(true, Ordering::SeqCst);
    true
}

unsafe fn opt_cstr(ptr: *const c_char) -> Option<String> {
    if ptr.is_null() {
        return None;
    }
    CStr::from_ptr(ptr).to_str().ok().map(String::from)
}

pub(super) unsafe fn parse_core_options_v0(data: *const c_void) -> Vec<CoreOptionEntry> {
    let mut entries = Vec::new();
    let mut ptr = data as *const retro_variable;
    for _ in 0..MAX_CORE_OPTIONS_COUNT {
        let var = &*ptr;
        if var.key.is_null() {
            break;
        }
        if let Some(key) = opt_cstr(var.key) {
            let raw = opt_cstr(var.value).unwrap_or_default();
            let (desc, values_part) = match raw.split_once(';') {
                Some((d, v)) => (d.trim().to_string(), v.trim()),
                None => (raw.trim().to_string(), ""),
            };
            let values: Vec<String> = values_part
                .split('|')
                .map(|s| s.trim())
                .filter(|s| !s.is_empty())
                .map(String::from)
                .collect();
            let default_value = values.first().cloned().unwrap_or_default();
            entries.push(CoreOptionEntry {
                key: key.clone(),
                desc: if desc.is_empty() { key } else { desc },
                info: String::new(),
                category: String::new(),
                values,
                current_value: default_value.clone(),
                default_value,
            });
        }
        ptr = ptr.add(1);
    }
    entries
}

unsafe fn extract_option_values(
    vals: &[retro_core_option_value; RETRO_NUM_CORE_OPTION_VALUES_MAX],
) -> Vec<String> {
    let mut out = Vec::new();
    for v in vals {
        if v.value.is_null() {
            break;
        }
        if let Some(s) = opt_cstr(v.value) {
            out.push(s);
        }
    }
    out
}

pub(super) unsafe fn parse_core_options_v1(data: *const c_void) -> Vec<CoreOptionEntry> {
    let mut entries = Vec::new();
    let mut ptr = data as *const retro_core_option_definition;
    for _ in 0..MAX_CORE_OPTIONS_COUNT {
        let def = &*ptr;
        if def.key.is_null() {
            break;
        }
        if let Some(key) = opt_cstr(def.key) {
            let desc = opt_cstr(def.desc)
                .filter(|s| !s.is_empty())
                .unwrap_or_else(|| key.clone());
            let info = opt_cstr(def.info).unwrap_or_default();
            let values = extract_option_values(&def.values);
            let default_value = opt_cstr(def.default_value)
                .filter(|s| !s.is_empty())
                .or_else(|| values.first().cloned())
                .unwrap_or_default();
            entries.push(CoreOptionEntry {
                key,
                desc,
                info,
                category: String::new(),
                values,
                current_value: default_value.clone(),
                default_value,
            });
        }
        ptr = ptr.add(1);
    }
    entries
}

pub(super) unsafe fn parse_core_options_v2(data: *const c_void) -> Vec<CoreOptionEntry> {
    let v2 = &*(data as *const retro_core_options_v2);
    let mut categories: HashMap<String, String> = HashMap::new();
    if !v2.categories.is_null() {
        let mut cat_ptr = v2.categories;
        for _ in 0..MAX_CORE_OPTIONS_COUNT {
            let cat = &*cat_ptr;
            if cat.key.is_null() {
                break;
            }
            if let Some(ckey) = opt_cstr(cat.key) {
                let cdesc = opt_cstr(cat.desc)
                    .filter(|s| !s.is_empty())
                    .unwrap_or_else(|| ckey.clone());
                categories.insert(ckey, cdesc);
            }
            cat_ptr = cat_ptr.add(1);
        }
    }

    let mut entries = Vec::new();
    if !v2.definitions.is_null() {
        let mut def_ptr = v2.definitions;
        for _ in 0..MAX_CORE_OPTIONS_COUNT {
            let def = &*def_ptr;
            if def.key.is_null() {
                break;
            }
            if let Some(key) = opt_cstr(def.key) {
                let desc = opt_cstr(def.desc_categorized)
                    .filter(|s| !s.is_empty())
                    .or_else(|| opt_cstr(def.desc).filter(|s| !s.is_empty()))
                    .unwrap_or_else(|| key.clone());
                let info = opt_cstr(def.info_categorized)
                    .filter(|s| !s.is_empty())
                    .or_else(|| opt_cstr(def.info).filter(|s| !s.is_empty()))
                    .unwrap_or_default();
                let category = opt_cstr(def.category_key)
                    .filter(|s| !s.is_empty())
                    .map(|ck| categories.get(&ck).cloned().unwrap_or(ck))
                    .unwrap_or_default();
                let values = extract_option_values(&def.values);
                let default_value = opt_cstr(def.default_value)
                    .filter(|s| !s.is_empty())
                    .or_else(|| values.first().cloned())
                    .unwrap_or_default();
                entries.push(CoreOptionEntry {
                    key,
                    desc,
                    info,
                    category,
                    values,
                    current_value: default_value.clone(),
                    default_value,
                });
            }
            def_ptr = def_ptr.add(1);
        }
    }
    entries
}
