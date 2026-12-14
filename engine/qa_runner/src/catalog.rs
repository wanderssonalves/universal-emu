use core_manager::bios::diagnose_core_firmware;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::{
    collections::BTreeMap,
    env, fs, io,
    path::{Path, PathBuf},
};

fn default_backend() -> String {
    "libretro".into()
}

#[derive(Deserialize, Clone)]
pub struct Core {
    pub id: String,
    #[serde(default = "default_backend")]
    pub backend: String,
    pub extensions: Vec<String>,
    pub requires_bios: bool,
}
#[derive(Deserialize)]
struct Catalog {
    cores: Vec<Core>,
}
#[derive(Serialize)]
pub struct SyncStatus {
    pub active: usize,
    pub flutter: bool,
    pub desktop: bool,
    pub historical: usize,
}
#[derive(Serialize)]
pub struct Firmware {
    pub required: bool,
    pub ready: bool,
    pub missing: Vec<String>,
}

pub struct Config {
    pub strict: bool,
    pub repo: PathBuf,
    pub desktop: PathBuf,
    pub bios: PathBuf,
    pub profile: PathBuf,
    pub out: PathBuf,
    pub seconds: u64,
    pub roms: Option<PathBuf>,
    pub extra: Vec<(String, PathBuf)>,
    pub fallback: Option<PathBuf>,
}
fn invalid() -> io::Error {
    io::Error::other("argumento, caminho ou catálogo inválido")
}
fn absolute(path: impl AsRef<Path>) -> io::Result<PathBuf> {
    std::path::absolute(path)
}
impl Config {
    pub fn parse() -> io::Result<Self> {
        let mut args = env::args().skip(1);
        let mut fallback = None;
        let mut strict = false;
        let mut repo = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .parent()
            .unwrap()
            .parent()
            .unwrap()
            .to_owned();
        let mut desktop = PathBuf::from(env::var_os("USERPROFILE").unwrap_or_default())
            .join("Desktop/Universal Emu");
        let mut profile =
            PathBuf::from(env::var_os("LOCALAPPDATA").unwrap_or_default()).join("UniversalEmu");
        let (mut bios, mut out, mut roms, mut seconds, mut extra) = (None, None, None, 10, vec![]);
        while let Some(arg) = args.next() {
            if arg == "--help" {
                println!("ue_self_eval [--repo DIR] [--desktop DIR] [--profile DIR] [--bios DIR] [--fallback-bios DIR] [--roms DIR] [--game ID=ARQUIVO]... [--seconds 1..3600] [--out DIR] [--strict]");
                std::process::exit(0);
            }
            if arg == "--strict" {
                strict = true;
                continue;
            }
            let val = args.next().ok_or_else(invalid)?;
            match arg.as_str() {
                "--fallback-bios" => fallback = Some(absolute(val)?),
                "--repo" => repo = absolute(val)?,
                "--desktop" => desktop = absolute(val)?,
                "--profile" => profile = absolute(val)?,
                "--bios" => bios = Some(absolute(val)?),
                "--out" => out = Some(absolute(val)?),
                "--roms" => roms = Some(absolute(val)?),
                "--seconds" => {
                    seconds = val
                        .parse()
                        .ok()
                        .filter(|s| (1..=3600).contains(s))
                        .ok_or_else(invalid)?
                }
                "--game" => {
                    let (id, file) = val.split_once('=').ok_or_else(invalid)?;
                    extra.push((id.to_owned(), absolute(file)?));
                }
                _ => return Err(invalid()),
            }
        }
        Ok(Self {
            strict,
            fallback,
            bios: bios.unwrap_or_else(|| profile.join("bios")),
            out: out.unwrap_or_else(|| repo.join("docs/qualidade")),
            repo,
            desktop: absolute(desktop)?,
            profile: absolute(profile)?,
            seconds,
            roms,
            extra,
        })
    }
    pub fn catalogs(&self) -> io::Result<(SyncStatus, Vec<Core>)> {
        let json: Value = serde_json::from_slice(&fs::read(self.repo.join("cores_catalog.json"))?)?;
        let same = |path: PathBuf| {
            fs::read(path)
                .ok()
                .and_then(|b| serde_json::from_slice::<Value>(&b).ok())
                .as_ref()
                == Some(&json)
        };
        let mut cores = serde_json::from_value::<Catalog>(json.clone())?.cores;
        let active = cores.len();
        if active == 0 {
            return Err(invalid());
        }
        let mut ids = std::collections::HashSet::new();
        for c in &cores {
            if c.id.is_empty()
                || !c
                    .id
                    .bytes()
                    .all(|x| x.is_ascii_lowercase() || x.is_ascii_digit() || x == b'_')
                || !ids.insert(c.id.clone())
            {
                return Err(invalid());
            }
        }
        // These four historical binaries are audited even if absent, but never added to the app.
        for (id, ext, bios) in [
            ("handy", "lnx", true),
            ("mednafen_pce_fast", "pce", false),
            ("mednafen_wswan", "ws wsc", false),
            ("fbneo", "zip 7z", false),
        ] {
            if !ids.contains(id) {
                cores.push(Core {
                    id: id.into(),
                    backend: "libretro".into(),
                    extensions: ext.split_whitespace().map(str::to_owned).collect(),
                    requires_bios: bios,
                });
            }
        }
        Ok((
            SyncStatus {
                active,
                historical: cores.len() - active,
                flutter: same(self.repo.join("app/assets/cores_catalog.json")),
                desktop: same(
                    self.desktop
                        .join("data/flutter_assets/assets/cores_catalog.json"),
                ),
            },
            cores,
        ))
    }
    pub fn games(&self, cores: &[Core]) -> io::Result<(BTreeMap<String, Vec<PathBuf>>, usize)> {
        let mut map = BTreeMap::<String, Vec<PathBuf>>::new();
        let mut ignored = 0;
        if let Some(dir) = &self.roms {
            scan(dir, cores, &mut map, &mut ignored)?
        } else {
            let path = self.profile.join("library.json");
            if path.try_exists()? {
                let games: Vec<Value> = serde_json::from_slice(&fs::read(path)?)?;
                for g in games {
                    if let (Some(id), Some(file)) = (g["coreId"].as_str(), g["romPath"].as_str()) {
                        if cores.iter().any(|c| c.id == id) {
                            map.entry(id.into()).or_default().push(absolute(file)?);
                            continue;
                        }
                    }
                    ignored += 1;
                }
            }
        }
        for (id, path) in &self.extra {
            if !cores.iter().any(|c| c.id == *id) {
                return Err(invalid());
            }
            map.entry(id.clone()).or_default().push(path.clone());
        }
        for games in map.values_mut() {
            games.sort();
            games.dedup();
        }
        Ok((map, ignored))
    }
}

fn scan(
    dir: &Path,
    cores: &[Core],
    map: &mut BTreeMap<String, Vec<PathBuf>>,
    ignored: &mut usize,
) -> io::Result<()> {
    for entry in fs::read_dir(dir)? {
        let e = entry?;
        let p = e.path();
        if e.file_type()?.is_dir() {
            scan(&p, cores, map, ignored)?;
            continue;
        }
        if !e.file_type()?.is_file() {
            continue;
        }
        let ext = p
            .extension()
            .unwrap_or_default()
            .to_string_lossy()
            .to_ascii_lowercase();
        let candidates: Vec<_> = cores
            .iter()
            .filter(|c| c.extensions.contains(&ext))
            .collect();
        // A cue sheet owns its tracks. Never launch a .bin track as a second game.
        if ext == "bin"
            && fs::read_dir(dir)?.flatten().any(|f| {
                f.path()
                    .extension()
                    .is_some_and(|x| x.eq_ignore_ascii_case("cue") || x.eq_ignore_ascii_case("gdi"))
            })
        {
            *ignored += 1;
            continue;
        }
        let chosen = if candidates.len() == 1 {
            Some(candidates[0])
        } else {
            candidates.into_iter().find(|c| {
                p.ancestors()
                    .skip(1)
                    .any(|a| a.file_name().is_some_and(|n| n == c.id.as_str()))
            })
        };
        if let Some(c) = chosen {
            map.entry(c.id.clone()).or_default().push(p)
        } else {
            *ignored += 1
        }
    }
    Ok(())
}

impl Core {
    pub fn is_standalone(&self) -> bool {
        self.backend == "standalone"
    }
    pub fn standalone_exe(&self, desktop: &Path) -> PathBuf {
        let (dir, exe) = match self.id.as_str() {
            "ue_switch" => ("ryujinx", "Ryujinx.exe"),
            "ue_ps3" => ("rpcs3", "rpcs3.exe"),
            "ue_wiiu" => ("cemu", "Cemu.exe"),
            "ue_vita" => ("vita3k", "Vita3K.exe"),
            other => {
                return desktop
                    .join("emulators")
                    .join(other)
                    .join(format!("{other}.exe"))
            }
        };
        desktop.join("emulators").join(dir).join(exe)
    }
    pub fn dll(&self, desktop: &Path) -> PathBuf {
        let name = match self.id.as_str() {
            "ue_ps3" => "rpcs3",
            "ue_vita" => "vita3k",
            "ue_wiiu" => "cemu",
            other => other,
        };
        desktop.join("cores").join(format!("{name}_libretro.dll"))
    }
    pub fn firmware(&self, bios: &Path) -> Firmware {
        let diag = diagnose_core_firmware(&self.id, bios);
        let mut missing = diag.missing_files;
        let has = |name: &str| {
            bios.join(name)
                .metadata()
                .is_ok_and(|m| m.is_file() && m.len() > 0)
        };
        match self.id.as_str() {
            "handy" if !has("lynxboot.img") => missing.push("lynxboot.img".into()),
            "mednafen_saturn" if !has("mpr-17933.bin") && !has("sega_101.bin") => {
                missing.push("mpr-17933.bin ou sega_101.bin".into())
            }
            "ue_switch" => {
                if !has("switch/system/prod.keys") {
                    missing.push("chaves Switch".into())
                }
                if !fs::read_dir(bios.join("switch/bis/system/Contents/registered")).is_ok_and(
                    |mut it| {
                        it.any(|e| {
                            e.is_ok_and(|f| f.path().extension().is_some_and(|x| x == "nca"))
                        })
                    },
                ) {
                    missing.push("firmware Switch".into())
                }
            }
            _ => {}
        }
        let required = diag.required || self.requires_bios;
        Firmware {
            required,
            ready: diag.ready && (!required || missing.is_empty()),
            missing,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn scan_disambiguates_disc_images_and_skips_tracks() {
        let root = env::temp_dir().join(format!(
            "ue-scan-{}-{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        fs::create_dir(&root).unwrap();
        fs::create_dir(root.join("ps")).unwrap();
        for file in [
            "game.ISO",
            "ps/disc.iso",
            "ps/other.cue",
            "ps/track.bin",
            "title.nes",
        ] {
            fs::write(root.join(file), []).unwrap();
        }
        let cores =
            [("ps", "iso cue bin"), ("ps2", "iso bin"), ("nes", "nes")].map(|(id, ext)| Core {
                id: id.into(),
                backend: "libretro".into(),
                extensions: ext.split_whitespace().map(str::to_owned).collect(),
                requires_bios: false,
            });
        let mut games = BTreeMap::new();
        let mut ignored = 0;
        scan(&root, &cores, &mut games, &mut ignored).unwrap();
        assert_eq!(games["ps"].len(), 2);
        assert_eq!(games["nes"], [root.join("title.nes")]);
        assert!(!games.contains_key("ps2"));
        assert_eq!(ignored, 2);
        fs::remove_dir_all(root).unwrap();
    }
}
