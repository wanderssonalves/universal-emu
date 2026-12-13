use crate::{abi, measure, platform};
use serde::{Deserialize, Serialize};
use std::{
    env, fs,
    io::{self, Read, Write},
    path::{Path, PathBuf},
    process::{Command, Stdio},
    thread::sleep,
    time::{Duration, Instant, SystemTime, UNIX_EPOCH},
};

#[derive(Serialize, Deserialize)]
pub enum Output {
    Binary(abi::Abi),
    Session(measure::Metrics),
    Interrupted(String, measure::Metrics),
    Error(String),
}
pub const STAGES: [&str; 7] = [
    "ABI",
    "boot",
    "primeiro frame",
    "execução",
    "save state",
    "unload/deinit",
    "saída",
];
pub fn stage(name: &str) {
    fs::write("phase", name).expect("phase");
}

pub fn checkpoint(m: &measure::Metrics) {
    if let Ok(data) = serde_json::to_vec(m) {
        let _ = fs::write("partial", data);
    }
}

fn interrupted(dir: &Path, reason: String) -> Output {
    match fs::read(dir.join("partial"))
        .ok()
        .and_then(|b| serde_json::from_slice(&b).ok())
    {
        Some(m) => Output::Interrupted(reason, m),
        None => Output::Error(reason),
    }
}

pub fn worker() -> io::Result<()> {
    // Block before touching the DLL until the parent owns our process tree.
    io::stdin().read_exact(&mut [0])?;
    platform::quiet();
    let mut args = env::args_os().skip(2);
    let dll = PathBuf::from(args.next().unwrap());
    let result = if let Some(rom) = args.next() {
        stage("boot");
        let seconds = args.next().unwrap().to_str().unwrap().parse().unwrap();
        match measure::run(
            dll,
            rom.into(),
            env::current_dir()?,
            Duration::from_secs(seconds),
        ) {
            Ok(m) => {
                checkpoint(&m);
                Output::Session(m)
            }
            Err(e) => Output::Error(e.into()),
        }
    } else {
        stage("ABI");
        Output::Binary(abi::check(&dll))
    };
    fs::write("result", serde_json::to_vec(&result)?)?;
    stage("saída");
    Ok(())
}

struct Scratch(PathBuf);
impl Drop for Scratch {
    fn drop(&mut self) {
        for _ in 0..10 {
            if fs::remove_dir_all(&self.0).is_ok() {
                return;
            }
            sleep(Duration::from_millis(100));
        }
        eprintln!("Aviso: limpeza temporária incompleta");
    }
}
fn copy_tree(from: &Path, to: &Path) -> io::Result<()> {
    if !from.try_exists()? || from.is_symlink() {
        return Ok(());
    }
    if from.is_file() {
        fs::create_dir_all(to.parent().unwrap())?;
        fs::copy(from, to)?;
    } else {
        fs::create_dir_all(to)?;
        for entry in fs::read_dir(from)? {
            let entry = entry?;
            if entry.file_type()?.is_file() || entry.file_type()?.is_dir() {
                copy_tree(&entry.path(), &to.join(entry.file_name()))?;
            }
        }
    }
    Ok(())
}
fn prepare(bios: &Path, dst: &Path, id: &str) -> io::Result<()> {
    fs::create_dir_all(dst)?;
    // Only copy firmware inputs, never use a live save directory.
    let names: &[&str] = match id {
        "dolphin" => &["dolphin-emu/Sys"],
        "handy" => &["lynxboot.img"],
        "pcsx2" => &["pcsx2/bios"],
        "ue_ps3" => &["rpcs3/dev_flash", "dev_flash", "PS3UPDAT.PUP"],
        "ue_switch" => &[
            "switch/system/prod.keys",
            "switch/system/title.keys",
            "switch/bis/system/Contents/registered",
        ],
        "ue_vita" => &["vita3k/os0", "vita3k/vs0", "PSP2UPDAT.PUP", "PSVUPDAT.PUP"],
        "ue_wiiu" => &["cemu/keys.txt", "keys.txt"],
        "mupen64plus_next" => &["Mupen64plus"],
        "flycast" => &["dc"],
        "ppsspp" => &["PPSSPP"],
        "citra" => &["Citra"],
        _ => &[],
    };
    for name in names {
        copy_tree(&bios.join(name), &dst.join(name))?;
    }
    if bios.is_dir() {
        for file in fs::read_dir(bios)? {
            let file = file?;
            if file.file_type()?.is_file()
                && file
                    .path()
                    .extension()
                    .is_some_and(|e| e.eq_ignore_ascii_case("bin") || e.eq_ignore_ascii_case("rom"))
            {
                copy_tree(&file.path(), &dst.join(file.file_name()))?;
            }
        }
    }
    Ok(())
}

pub fn execute(dll: &Path, game: Option<(&Path, &Path, &str)>, seconds: u64) -> io::Result<Output> {
    let dir = env::temp_dir().join(format!(
        "ue-qa-{}-{}",
        std::process::id(),
        SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    fs::create_dir(&dir)?;
    let _scratch = Scratch(dir.clone());
    let mut cmd = Command::new(env::current_exe()?);
    cmd.arg("--worker")
        .arg(dll)
        .current_dir(&dir)
        .stdin(Stdio::piped())
        .stdout(Stdio::null())
        .stderr(Stdio::null());
    for var in [
        "LOCALAPPDATA",
        "APPDATA",
        "USERPROFILE",
        "HOME",
        "XDG_CONFIG_HOME",
        "XDG_DATA_HOME",
    ] {
        let sub = dir.join(var);
        fs::create_dir_all(&sub)?;
        cmd.env(var, sub);
    }
    if let Some((rom, bios, id)) = game {
        fs::create_dir(dir.join("saves"))?;
        prepare(bios, &dir.join("bios"), id)?;
        cmd.arg(rom).arg(seconds.to_string());
    }
    let mut child = cmd.spawn()?;
    let job = match platform::Job::attach(&child) {
        Ok(j) => j,
        Err(e) => {
            let _ = child.kill();
            let _ = child.wait();
            return Err(e);
        }
    };
    if child.stdin.take().unwrap().write_all(&[1]).is_err() {
        let _ = child.kill();
        let _ = child.wait();
        return Ok(Output::Error("falha ao iniciar processo".into()));
    }
    let mut phase = if game.is_some() { "boot" } else { "ABI" };
    let mut since = Instant::now();
    loop {
        if let Ok(raw) = fs::read_to_string(dir.join("phase")) {
            if let Some(&next) = STAGES.iter().find(|&&p| p == raw) {
                if next != phase {
                    phase = next;
                    since = Instant::now();
                }
            }
        }
        if let Some(status) = child.try_wait()? {
            if !status.success() {
                return Ok(interrupted(&dir, format!("crash em {phase} ({status})")));
            }
            if !job.empty() {
                return Ok(interrupted(
                    &dir,
                    "processos residuais após encerramento".into(),
                ));
            }
            let Ok(bytes) = fs::read(dir.join("result")) else {
                return Ok(interrupted(&dir, format!("saída prematura em {phase}")));
            };
            return Ok(serde_json::from_slice(&bytes)?);
        }
        let limit = match phase {
            "boot" => 45,
            "primeiro frame" => 48,
            "execução" => seconds + 5,
            "save state" => 23,
            _ => 10,
        };
        if since.elapsed() > Duration::from_secs(limit) {
            drop(job);
            let _ = child.kill();
            let _ = child.wait();
            return Ok(interrupted(&dir, format!("timeout em {phase}")));
        }
        sleep(Duration::from_millis(50));
    }
}
