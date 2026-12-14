mod abi;
mod catalog;
mod isolation;
mod measure;
mod platform;
mod report;
use catalog::{Config, Firmware, SyncStatus};
use isolation::{execute, stage, Output};
use measure::Metrics;
use serde::Serialize;
use std::{
    fs, io,
    time::{SystemTime, UNIX_EPOCH},
};

const FAIL: &str = "FALHA";
const DEP: &str = "DEPENDÊNCIA";
const PART: &str = "PARCIAL";
const PASS: &str = "APROVADO";

#[derive(Serialize)]
struct Game {
    status: &'static str,
    score: f64,
    issues: Vec<String>,
    metrics: Option<Metrics>,
}
fn round(x: f64) -> f64 {
    (x * 100.).round() / 100.
}
impl Game {
    fn error(status: &'static str, msg: impl Into<String>) -> Self {
        Self {
            status,
            score: if status == DEP { 1. } else { 0. },
            issues: vec![msg.into()],
            metrics: None,
        }
    }
    fn grade(m: Metrics) -> Self {
        let mut issues = vec![];
        let mut score: f64 = 2.; // ABI + boot
        let mut failed = false;
        if m.visible == 0 || m.width == 0 || m.height == 0 {
            issues.push(
                if m.frames == 0 {
                    "nenhum framebuffer recebido"
                } else {
                    "tela preta"
                }
                .into(),
            );
            failed = true
        } else if m.distinct < 2 {
            issues.push("imagem estática".into());
            score += 1.
        } else {
            score += 2.
        }
        if m.target_fps > 0.
            && m.fps >= m.target_fps * 0.90
            && m.low_1pct >= m.target_fps * 0.50
            && m.last_gap_ms <= 500.
        {
            score += 1.5
        } else {
            issues.push("FPS ou cadência abaixo do limite".into())
        }
        if m.sample_rate > 0. && m.non_silent_pairs > 0 && m.starvation_ms <= m.seconds * 200. {
            score += 1.5
        } else {
            issues.push(
                if m.non_silent_pairs == 0 {
                    "PCM ausente ou silencioso"
                } else {
                    "taxa ausente ou falta persistente de PCM"
                }
                .into(),
            )
        }
        if m.buttons_read & measure::BUTTONS == measure::BUTTONS
            && m.frames_after_input > 0
            && m.changed_after_input
        {
            score += 1.
        } else {
            issues.push("leitura dos botões ou variação visual não confirmada".into())
        }
        if m.state_ok == Some(false) {
            issues.push("roundtrip de estado falhou".into())
        } else {
            score += 1.
        }
        if !m.deinitialized {
            failed = true;
            issues.push("deinit não confirmado".into())
        } else {
            score += 1.
        }
        Self {
            status: if failed {
                FAIL
            } else if issues.is_empty() {
                PASS
            } else {
                PART
            },
            score: if failed { score.min(3.) } else { score },
            issues,
            metrics: Some(m),
        }
    }
}

#[derive(Serialize)]
struct Row {
    id: String,
    active: bool,
    abi: abi::Abi,
    firmware: Firmware,
    fallback_bios: bool,
    games: Vec<Game>,
    score: f64,
    status: &'static str,
}
impl Row {
    fn summarize(&mut self) {
        if self.abi.error.is_some() {
            self.status = FAIL;
            self.score = 0.;
            return;
        }
        if self.games.is_empty() {
            self.status = DEP;
            self.score = 1.;
            return;
        }
        self.score =
            round(self.games.iter().map(|g| g.score).sum::<f64>() / self.games.len() as f64);
        self.status = if self.games.iter().any(|g| g.status == FAIL) {
            FAIL
        } else if self.games.iter().all(|g| g.status == DEP) {
            DEP
        } else if self.games.iter().any(|g| g.status != PASS) {
            PART
        } else {
            PASS
        };
    }
}
#[derive(Serialize)]
struct Report {
    schema: u32,
    unix_time: u64,
    seconds: u64,
    catalog: SyncStatus,
    ignored_files: usize,
    score: f64,
    cores: Vec<Row>,
}

fn run() -> io::Result<()> {
    if std::env::args().nth(1).as_deref() == Some("--worker") {
        return isolation::worker();
    }
    let config = Config::parse()?;
    let (sync, cores) = config.catalogs()?;
    let (mut games, ignored_files) = config.games(&cores)?;
    let mut report = Report {
        schema: 2,
        unix_time: SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_secs(),
        seconds: config.seconds,
        catalog: sync,
        ignored_files,
        score: 0.,
        cores: vec![],
    };
    for (i, c) in cores.iter().enumerate() {
        let dll = c.dll(&config.desktop);
        let firmware = c.firmware(&config.bios);
        let bios = config
            .fallback
            .as_ref()
            .filter(|p| !firmware.ready && c.firmware(p).ready);
        let abi = if c.is_standalone() {
            abi::check_standalone(&c.standalone_exe(&config.desktop))
        } else {
            match execute(&dll, None, config.seconds)? {
                Output::Binary(a) => a,
                Output::Error(e) => abi::Abi {
                    error: Some(e),
                    exists: dll.is_file(),
                    ..Default::default()
                },
                _ => unreachable!(),
            }
        };
        let mut row = Row {
            id: c.id.clone(),
            active: i < report.catalog.active,
            abi,
            firmware,
            fallback_bios: bios.is_some(),
            games: vec![],
            score: 0.,
            status: DEP,
        };
        if row.abi.error.is_none() {
            for rom in games.remove(&c.id).unwrap_or_default() {
                let game = if !rom.is_file() {
                    Game::error(DEP, "ROM cadastrada ausente")
                } else if !row.firmware.ready && bios.is_none() {
                    Game::error(DEP, "firmware obrigatório indisponível")
                } else if c.is_standalone() {
                    Game::error(DEP, "execução headless não aplicável a emulador standalone")
                } else {
                    let source = bios.unwrap_or(&config.bios);
                    match execute(&dll, Some((&rom, source, &c.id)), config.seconds) {
                        Ok(Output::Session(m)) => Game::grade(m),
                        Ok(Output::Interrupted(e, m)) => Game {
                            metrics: Some(m),
                            ..Game::error(FAIL, e)
                        },
                        Ok(Output::Error(e)) => Game::error(FAIL, e),
                        Err(e) => {
                            Game::error(FAIL, format!("erro de isolamento ou I/O ({:?})", e.kind()))
                        }
                        _ => unreachable!(),
                    }
                };
                println!(
                    "{} #{} {} {:?}",
                    c.id,
                    row.games.len() + 1,
                    game.status,
                    game.issues
                );
                row.games.push(game);
            }
        }
        row.summarize();
        println!(
            "[{}/{}] {} {} {} {:?}",
            i + 1,
            cores.len(),
            c.id,
            row.status,
            row.score,
            row.abi.error
        );
        report.cores.push(row);
    }
    report.score = round(
        report
            .cores
            .iter()
            .filter(|r| r.active)
            .map(|r| r.score)
            .sum::<f64>()
            / report.catalog.active.max(1) as f64,
    );
    fs::create_dir_all(&config.out)?;
    fs::write(
        config.out.join("SELF-EVAL-REPORT.json"),
        serde_json::to_vec_pretty(&report)?,
    )?;
    fs::write(
        config.out.join("SELF-EVAL-REPORT.md"),
        report::markdown(&report),
    )?;
    println!("Nota geral: {:.2}/10", report.score);
    if config.strict
        && (!report.catalog.flutter
            || !report.catalog.desktop
            || report
                .cores
                .iter()
                .any(|r| r.active && (r.status != PASS || !r.firmware.ready)))
    {
        std::process::exit(1);
    }
    Ok(())
}
fn main() {
    if let Err(e) = run() {
        eprintln!(
            "Avaliação interrompida ({:?}). Confira --help e o acesso aos dados.",
            e.kind()
        );
        std::process::exit(2)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn good() -> Metrics {
        Metrics {
            seconds: 10.,
            frames: 600,
            visible: 600,
            distinct: 50,
            width: 320,
            height: 240,
            fps: 60.,
            target_fps: 60.,
            low_1pct: 55.,
            sample_rate: 44100.,
            pcm_pairs: 441000,
            non_silent_pairs: 12000,
            buttons_read: measure::BUTTONS,
            frames_after_input: 420,
            changed_after_input: true,
            deinitialized: true,
            extra_threads: Some(0),
            ..Default::default()
        }
    }
    #[test]
    fn unsupported_states_are_neutral() {
        let g = Game::grade(good());
        assert_eq!(g.status, PASS);
        assert_eq!(g.score, 10.);
    }
    #[test]
    fn missing_pixels_and_black_frames_have_distinct_diagnostics() {
        let black = Game::grade(Metrics {
            visible: 0,
            distinct: 0,
            ..good()
        });
        let missing = Game::grade(Metrics {
            frames: 0,
            visible: 0,
            distinct: 0,
            ..good()
        });
        assert_eq!(missing.status, FAIL);
        assert_ne!(missing.issues, black.issues);
    }
    #[test]
    fn black_or_incomplete_shutdown_fails() {
        for m in [
            Metrics {
                visible: 0,
                distinct: 0,
                ..good()
            },
            Metrics {
                deinitialized: false,
                ..good()
            },
        ] {
            let g = Game::grade(m);
            assert_eq!(g.status, FAIL);
            assert!(g.score <= 3.);
        }
    }
    #[test]
    fn degraded_runs_are_not_approved() {
        for m in [
            Metrics {
                distinct: 1,
                ..good()
            },
            Metrics {
                buttons_read: 0,
                ..good()
            },
            Metrics {
                non_silent_pairs: 0,
                ..good()
            },
            Metrics {
                starvation_ms: 2500.,
                ..good()
            },
            Metrics {
                low_1pct: 10.,
                ..good()
            },
            Metrics { fps: 45., ..good() },
            Metrics {
                state_ok: Some(false),
                ..good()
            },
        ] {
            let g = Game::grade(m);
            assert_eq!(g.status, PART);
            assert!(g.score < 10.);
        }
    }

    #[test]
    fn runtime_threads_are_reported_without_reducing_core_score() {
        let g = Game::grade(Metrics {
            extra_threads: Some(18),
            ..good()
        });
        assert_eq!(g.status, PASS);
        assert_eq!(g.score, 10.);
    }
    #[test]
    fn aggregate_keeps_failures_and_dependencies() {
        let mut row = Row {
            id: "test".into(),
            active: true,
            abi: abi::Abi::default(),
            firmware: Firmware {
                required: false,
                ready: true,
                missing: vec![],
            },
            fallback_bios: false,
            games: vec![],
            score: 0.,
            status: DEP,
        };
        row.summarize();
        assert_eq!((row.status, row.score), (DEP, 1.));
        row.games.push(Game::grade(good()));
        row.games.push(Game::error(DEP, "ROM"));
        row.summarize();
        assert_eq!((row.status, row.score), (PART, 5.5));
        row.games.push(Game::error(FAIL, "timeout"));
        row.summarize();
        assert_eq!(row.status, FAIL);
    }
}
