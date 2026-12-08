use std::path::PathBuf;

fn main() {
    let manifest_dir = PathBuf::from(std::env::var("CARGO_MANIFEST_DIR").unwrap());
    let rcheevos_dir = manifest_dir.join("../third_party/rcheevos");
    let libretro_common = manifest_dir.join("../custom_cores/common");

    let mut build = cc::Build::new();
    build
        .include(rcheevos_dir.join("include"))
        .include(rcheevos_dir.join("src"))
        .include(&libretro_common)
        .define("RC_CLIENT_SUPPORTS_HASH", None)
        .warnings(false);

    // Coleta todos os arquivos .c de rcheevos/src
    let src_dir = rcheevos_dir.join("src");
    let mut stack = vec![src_dir];
    while let Some(dir) = stack.pop() {
        if let Ok(entries) = std::fs::read_dir(&dir) {
            for entry in entries.flatten() {
                let path = entry.path();
                if path.is_dir() {
                    stack.push(path);
                } else if path.extension().and_then(|e| e.to_str()) == Some("c") {
                    println!("cargo:rerun-if-changed={}", path.display());
                    build.file(&path);
                }
            }
        }
    }

    build.compile("rcheevos");
}
