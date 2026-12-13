use crate::{Game, Report, Row, DEP, FAIL, PART, PASS};
use std::fmt::Write;

fn yes(b: bool) -> &'static str {
    if b {
        "sim"
    } else {
        "não"
    }
}

fn detail(out: &mut String, r: &Row, i: usize, g: &Game) {
    let label = format!("{} #{}", r.id, i + 1);
    let issues = if g.issues.is_empty() {
        "OK".to_owned()
    } else {
        g.issues.join(" / ")
    };
    if let Some(m) = &g.metrics {
        let audio = if m.non_silent_pairs == 0 {
            "silêncio"
        } else {
            "PCM"
        };
        let state = m.state_ok.map_or("n/a", yes);
        let first = m.first_frame_ms.map_or("—".into(), |v| v.to_string());
        let starvation = m.starvation_ms / (10. * m.seconds);
        writeln!(
            out,
            "| {label} | {} | {:.2} | {}×{} | {}/{}/{} | {:.1} / {:.1} | {:.1} | {:.2} | {audio} {:.0} Hz / {starvation:.1}% | {:03x} / {} | {state} | {} / {first} / {} | {} | {issues} |",
            g.status, g.score, m.width, m.height, m.frames, m.visible, m.distinct,
            m.fps, m.target_fps, m.low_1pct, m.frame_ms, m.sample_rate, m.buttons_read,
            yes(m.changed_after_input), m.boot_ms, m.teardown_ms,
            m.extra_threads.map_or("—".into(),|n|n.to_string())
        ).unwrap();
    } else {
        writeln!(
            out,
            "| {label} | {} | {:.2} | — | — | — | — | — | — | — | — | — | {issues} |",
            g.status, g.score
        )
        .unwrap();
    }
}
pub fn markdown(r: &Report) -> String {
    let mut out = String::new();
    let active = || r.cores.iter().filter(|c| c.active);
    let count = |s| active().filter(|c| c.status == s).count();
    let sessions = active()
        .flat_map(|c| &c.games)
        .filter(|g| g.metrics.is_some())
        .count();
    let abi = r.cores.iter().filter(|c| c.abi.error.is_none()).count();
    writeln!(out, "# Autoavaliação do Universal Emu · Windows x64\n").unwrap();
    writeln!(out,"**Nota geral {:.2}/10** · {} motores ativos · {} aprovados · {} parciais · {} com dependências · {} com falha.\n",
 r.score,r.catalog.active,count(PASS),count(PART),count(DEP),count(FAIL)).unwrap();
    writeln!(out,"ABI validada em {abi}/{} DLLs. Os {} motores históricos não entram na média. Catálogo Flutter sincronizado: {}. Desktop sincronizado: {}.\n",
 r.cores.len(),r.catalog.historical,yes(r.catalog.flutter),yes(r.catalog.desktop)).unwrap();
    writeln!(out,"Janela de {} s por jogo. {sessions} sessões ativas com métricas. Entradas ignoradas: {}. Início em segundos Unix: {}.\n",r.seconds,r.ignored_files,r.unix_time).unwrap();
    for active in [true, false] {
        if !r.cores.iter().any(|c| c.active == active) {
            continue;
        }
        writeln!(
            out,
            "## {}\n",
            if active {
                "Catálogo ativo"
            } else {
                "Histórico fora do catálogo"
            }
        )
        .unwrap();
        out.push_str("| Motor | Nota | Status | ABI x64 | Firmware | Jogos | Diagnóstico |\n|---|---:|---|---|---|---:|---|\n");
        for c in r.cores.iter().filter(|c| c.active == active) {
            let fw = if c.fallback_bios {
                "QA externo"
            } else if !c.firmware.ready {
                "ausente"
            } else if c.firmware.required {
                "detectado"
            } else {
                "opcional"
            };
            let mut notes = vec![];
            if let Some(e) = &c.abi.error {
                notes.push(e.clone())
            }
            if !c.firmware.missing.is_empty() {
                notes.push(format!(
                    "Ausente na base principal: {}",
                    c.firmware.missing.join(", ")
                ))
            }
            if c.games.is_empty() && c.abi.error.is_none() {
                notes.push("sem ROM".into())
            }
            for g in &c.games {
                for issue in &g.issues {
                    if !notes.contains(issue) {
                        notes.push(issue.clone())
                    }
                }
            }
            writeln!(
                out,
                "| {} | {:.2} | {} | {} | {fw} | {} | {} |",
                c.id,
                c.score,
                c.status,
                yes(c.abi.error.is_none()),
                c.games.len(),
                if notes.is_empty() {
                    "OK".into()
                } else {
                    notes.join(" / ")
                }
            )
            .unwrap();
        }
        out.push('\n');
    }
    out.push_str("## Resultados por jogo\n\n| Motor e índice | Status | Nota | Resolução | Frames totais/visíveis/distintos | FPS médio/alvo | 1% low | ms/frame | Áudio / falta | Input / mudança | Estado | Boot / 1º frame / saída (ms) | Threads ao retornar | Diagnóstico |\n|---|---|---:|---|---|---|---:|---:|---|---|---|---|---:|---|\n");
    for c in &r.cores {
        for (i, g) in c.games.iter().enumerate() {
            detail(&mut out, c, i, g)
        }
    }
    out.push_str("\n## Leitura dos resultados\n\nA média inclui dependências e falhas dos motores ativos. O firmware externo é indicado por **QA externo**. O teste usa o host Libretro e mede o PCM produzido com uma fila virtual. A máscara de leitura completa é 188 em hexadecimal. Mudança visual após o input não comprova uma ação específica no jogo. Estado n/a indica serialização indisponível. Threads ao retornar são informativas, pois runtimes e drivers podem manter pools; threads internas não reduzem a nota. O Job Object verifica processos filhos sobreviventes.\n\nConsulte os [critérios e limites](SELF-EVAL.md) e os [dados por sessão](SELF-EVAL-REPORT.json).\n");
    out
}
