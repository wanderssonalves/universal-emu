//! Tuning de prioridade de thread e afinidade de CPU Big/Prime para dispositivos ARM64 Android.

use std::path::Path;

/// Seleciona os núcleos Big e Prime a partir de pares `(cpu_id, max_freq_khz)`.
///
/// Regras:
/// - Topologias homogêneas (`max_freq == min_freq`) ou com `< 2` CPUs retornam `Vec` vazio
///   (não restringir afinidade).
/// - Topologias heterogêneas (`max_freq > min_freq`, ex.: big.LITTLE / LITTLE+Big+Prime):
///   coleta todos os núcleos com `freq > min_freq`. Se houver `>= 2` núcleos, retorna-os
///   ordenados; caso haja `< 2` núcleos acima de `min_freq` (topologia incomum, ex.: 3 LITTLE + 1 Big),
///   seleciona os 2 núcleos de maior frequência ordenados por `cpu_id`.
pub fn select_big_prime_cpus(cpu_max_freqs_khz: &[(usize, u64)]) -> Vec<usize> {
    if cpu_max_freqs_khz.len() < 2 {
        return Vec::new();
    }

    let mut min_freq = u64::MAX;
    let mut max_freq = 0u64;
    for &(_, freq) in cpu_max_freqs_khz {
        if freq < min_freq {
            min_freq = freq;
        }
        if freq > max_freq {
            max_freq = freq;
        }
    }

    if max_freq <= min_freq {
        return Vec::new();
    }

    let mut fast_cpus: Vec<usize> = cpu_max_freqs_khz
        .iter()
        .filter(|&&(_, freq)| freq > min_freq)
        .map(|&(cpu_id, _)| cpu_id)
        .collect();
    fast_cpus.sort_unstable();
    fast_cpus.dedup();

    if fast_cpus.len() >= 2 {
        return fast_cpus;
    }

    let mut ranked: Vec<(usize, u64)> = cpu_max_freqs_khz.to_vec();
    ranked.sort_by(|a, b| b.1.cmp(&a.1).then_with(|| b.0.cmp(&a.0)));
    let mut top_two = Vec::with_capacity(2);
    for (cpu_id, _) in ranked {
        if !top_two.contains(&cpu_id) {
            top_two.push(cpu_id);
            if top_two.len() == 2 {
                break;
            }
        }
    }
    if top_two.len() < 2 {
        return Vec::new();
    }
    top_two.sort_unstable();
    top_two
}

pub(crate) fn read_sysfs_cpu_max_freqs(cpu_root: &Path) -> Vec<(usize, u64)> {
    let Ok(entries) = std::fs::read_dir(cpu_root) else {
        return Vec::new();
    };
    let mut freqs = Vec::new();
    for entry in entries.flatten() {
        let name = entry.file_name();
        let Some(name_str) = name.to_str() else {
            continue;
        };
        let Some(id_str) = name_str.strip_prefix("cpu") else {
            continue;
        };
        if id_str.is_empty() || !id_str.bytes().all(|b| b.is_ascii_digit()) {
            continue;
        }
        let Ok(cpu_id) = id_str.parse::<usize>() else {
            continue;
        };
        let cpufreq_dir = entry.path().join("cpufreq");
        let raw = std::fs::read_to_string(cpufreq_dir.join("cpuinfo_max_freq"))
            .or_else(|_| std::fs::read_to_string(cpufreq_dir.join("scaling_max_freq")));
        if let Ok(contents) = raw {
            if let Ok(khz) = contents.trim().parse::<u64>() {
                if khz > 0 {
                    freqs.push((cpu_id, khz));
                }
            }
        }
    }
    freqs.sort_by_key(|&(id, _)| id);
    freqs
}

/// Eleva a prioridade da thread de emulação e fixa afinidade nos núcleos Big/Prime no Android.
#[cfg(target_os = "android")]
pub fn apply_emulation_thread_perf() {
    let prio_rc = unsafe { libc::setpriority(libc::PRIO_PROCESS, 0, -6) };

    let cpu_freqs = read_sysfs_cpu_max_freqs(Path::new("/sys/devices/system/cpu"));
    let selected_cpus = select_big_prime_cpus(&cpu_freqs);

    if selected_cpus.len() >= 2 {
        unsafe {
            let mut cpuset: libc::cpu_set_t = std::mem::zeroed();
            libc::CPU_ZERO(&mut cpuset);
            let mut added = 0usize;
            for &cpu in &selected_cpus {
                if cpu < libc::CPU_SETSIZE {
                    libc::CPU_SET(cpu, &mut cpuset);
                    added += 1;
                }
            }
            if added >= 2 {
                let aff_rc = libc::sched_setaffinity(
                    0,
                    std::mem::size_of::<libc::cpu_set_t>(),
                    &cpuset,
                );
                log::info!(
                    "[thread_perf] universal-emu-core priority(-6) rc={prio_rc}, sched_setaffinity({selected_cpus:?}) rc={aff_rc}"
                );
                return;
            }
        }
    }

    log::info!(
        "[thread_perf] universal-emu-core priority(-6) rc={prio_rc}, affinity unrestricted (cpus={cpu_freqs:?})"
    );
}

#[cfg(not(target_os = "android"))]
pub fn apply_emulation_thread_perf() {
    let _ = read_sysfs_cpu_max_freqs;
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn selects_big_and_prime_clusters_on_heterogeneous_arm_socs() {
        // 4 LITTLE (1.8 GHz) + 3 Big (2.5 GHz) + 1 Prime (3.0 GHz), unsorted input
        let tri_cluster = [
            (7, 3_000_000),
            (0, 1_800_000),
            (5, 2_500_000),
            (2, 1_800_000),
            (4, 2_500_000),
            (1, 1_800_000),
            (6, 2_500_000),
            (3, 1_800_000),
        ];
        assert_eq!(select_big_prime_cpus(&tri_cluster), vec![4, 5, 6, 7]);

        // 6 LITTLE (2.0 GHz) + 2 Big (2.6 GHz) (e.g. MediaTek Helio G99 / Snapdragon 732G)
        let six_plus_two = [
            (0, 2_000_000),
            (1, 2_000_000),
            (2, 2_000_000),
            (3, 2_000_000),
            (4, 2_000_000),
            (5, 2_000_000),
            (6, 2_600_000),
            (7, 2_600_000),
        ];
        assert_eq!(select_big_prime_cpus(&six_plus_two), vec![6, 7]);
    }

    #[test]
    fn returns_empty_for_homogeneous_or_single_cpu_topologies() {
        assert!(select_big_prime_cpus(&[]).is_empty());
        assert!(select_big_prime_cpus(&[(0, 2_400_000)]).is_empty());

        let homogeneous_octa = [
            (0, 2_200_000),
            (1, 2_200_000),
            (2, 2_200_000),
            (3, 2_200_000),
            (4, 2_200_000),
            (5, 2_200_000),
            (6, 2_200_000),
            (7, 2_200_000),
        ];
        assert!(select_big_prime_cpus(&homogeneous_octa).is_empty());
    }

    #[test]
    fn falls_back_to_top_two_cpus_when_only_one_cpu_exceeds_min_freq() {
        // Unusual 3 LITTLE + 1 Prime topology -> keeps Prime + 1 companion CPU (>= 2 CPUs)
        let unusual = [
            (0, 1_800_000),
            (1, 1_800_000),
            (2, 1_800_000),
            (3, 2_900_000),
        ];
        let picked = select_big_prime_cpus(&unusual);
        assert_eq!(picked.len(), 2);
        assert!(picked.contains(&3));
        assert!(picked[0] < picked[1]);
    }

    #[test]
    fn parses_mock_sysfs_cpuinfo_max_freq_tree() {
        let nanos = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        let root = std::env::temp_dir().join(format!("ue_sysfs_cpu_{nanos}"));
        for (dir_name, freq) in [
            ("cpu0", "1800000\n"),
            ("cpu1", "1800000\n"),
            ("cpu2", "2400000\n"),
            ("cpu3", "2800000\n"),
        ] {
            let cpufreq = root.join(dir_name).join("cpufreq");
            std::fs::create_dir_all(&cpufreq).unwrap();
            std::fs::write(cpufreq.join("cpuinfo_max_freq"), freq).unwrap();
        }
        // Non-CPU entries like cpufreq/cpuidle must be ignored
        std::fs::create_dir_all(root.join("cpufreq")).unwrap();
        std::fs::create_dir_all(root.join("cpuidle")).unwrap();

        let parsed = read_sysfs_cpu_max_freqs(&root);
        assert_eq!(
            parsed,
            vec![
                (0, 1_800_000),
                (1, 1_800_000),
                (2, 2_400_000),
                (3, 2_800_000)
            ]
        );
        assert_eq!(select_big_prime_cpus(&parsed), vec![2, 3]);

        let _ = std::fs::remove_dir_all(&root);
    }
}
