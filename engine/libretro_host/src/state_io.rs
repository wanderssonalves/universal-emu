//! Operações atômicas e validadas de leitura/escrita de Save States.

use std::fs::{self, File, OpenOptions};
use std::io::{Read, Write};
use std::path::{Path, PathBuf};

use flate2::read::GzDecoder;
use flate2::write::GzEncoder;
use flate2::Compression;

/// Código de resultado de operações de Save/Load State (estável para FFI).
#[repr(i32)]
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum StateOpStatus {
    Ok = 0,
    Pending = 1,
    Unsupported = 2,
    DiskError = 3,
    IncompatibleState = 4,
    SessionClosed = 5,
    CoreFailed = 6,
    Timeout = 7,
}

impl StateOpStatus {
    pub fn as_i32(self) -> i32 {
        self as i32
    }
}

/// Resultado completo de uma operação assíncrona de Save/Load State.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StateOpResult {
    pub session_id: u64,
    pub op_id: u64,
    pub status: StateOpStatus,
    pub message: String,
}

impl StateOpResult {
    pub fn new(session_id: u64, op_id: u64, status: StateOpStatus, message: impl Into<String>) -> Self {
        Self {
            session_id,
            op_id,
            status,
            message: message.into(),
        }
    }

    pub fn is_ok(&self) -> bool {
        self.status == StateOpStatus::Ok
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum StateIoError {
    EmptyState,
    DiskError(String),
    IncompatibleState(String),
}

impl StateIoError {
    pub fn status(&self) -> StateOpStatus {
        match self {
            StateIoError::EmptyState => StateOpStatus::CoreFailed,
            StateIoError::DiskError(_) => StateOpStatus::DiskError,
            StateIoError::IncompatibleState(_) => StateOpStatus::IncompatibleState,
        }
    }

    pub fn message(&self) -> String {
        match self {
            StateIoError::EmptyState => "O core retornou um save state vazio.".to_string(),
            StateIoError::DiskError(m) => m.clone(),
            StateIoError::IncompatibleState(m) => m.clone(),
        }
    }
}

/// Retorna o caminho do arquivo de backup `.bak` associado a `path`.
pub fn backup_path_for(path: &Path) -> PathBuf {
    let mut os = path.as_os_str().to_os_string();
    os.push(".bak");
    PathBuf::from(os)
}

fn temp_path_for(path: &Path, op_id: u64) -> PathBuf {
    let pid = std::process::id();
    let mut os = path.as_os_str().to_os_string();
    os.push(format!(".{pid}.{op_id}.tmp"));
    PathBuf::from(os)
}

/// Grava um save state de forma atômica:
/// 1. Valida que `raw_state` não é vazio.
/// 2. Comprime com gzip e valida saída não vazia.
/// 3. Escreve em arquivo temporário no mesmo diretório, faz `flush()` e `sync_all()`.
/// 4. Valida o tamanho do arquivo temporário em disco.
/// 5. Se já existir um save state válido em `path`, preserva-o em `<path>.bak`.
/// 6. Renomeia o arquivo temporário para `path`. Em caso de falha, remove o temporário sem perder o estado anterior.
pub fn write_state_atomic(path: &Path, raw_state: &[u8], op_id: u64) -> Result<(), StateIoError> {
    if raw_state.is_empty() {
        return Err(StateIoError::EmptyState);
    }

    let mut encoder = GzEncoder::new(Vec::new(), Compression::fast());
    encoder
        .write_all(raw_state)
        .map_err(|e| StateIoError::DiskError(format!("Falha ao comprimir save state: {e}")))?;
    let compressed = encoder
        .finish()
        .map_err(|e| StateIoError::DiskError(format!("Falha ao finalizar compressão: {e}")))?;

    if compressed.is_empty() {
        return Err(StateIoError::EmptyState);
    }

    if let Some(parent) = path.parent() {
        if !parent.as_os_str().is_empty() {
            fs::create_dir_all(parent)
                .map_err(|e| StateIoError::DiskError(format!("Falha ao criar diretório: {e}")))?;
        }
    }

    let tmp_path = temp_path_for(path, op_id);

    let write_res: Result<(), StateIoError> = (|| {
        let mut f = OpenOptions::new()
            .write(true)
            .create(true)
            .truncate(true)
            .open(&tmp_path)
            .map_err(|e| StateIoError::DiskError(format!("Falha ao criar arquivo temporário: {e}")))?;
        f.write_all(&compressed)
            .map_err(|e| StateIoError::DiskError(format!("Falha ao gravar arquivo temporário: {e}")))?;
        f.flush()
            .map_err(|e| StateIoError::DiskError(format!("Falha ao fazer flush: {e}")))?;
        f.sync_all()
            .map_err(|e| StateIoError::DiskError(format!("Falha ao sincronizar em disco: {e}")))?;

        let meta = f
            .metadata()
            .map_err(|e| StateIoError::DiskError(format!("Falha ao validar metadados: {e}")))?;
        if meta.len() != compressed.len() as u64 || meta.len() == 0 {
            return Err(StateIoError::DiskError(
                "Tamanho gravado diverge do buffer comprimido.".to_string(),
            ));
        }
        Ok(())
    })();

    if let Err(err) = write_res {
        let _ = fs::remove_file(&tmp_path);
        return Err(err);
    }

    // Preserva o estado anterior válido em .bak antes de substituir
    if path.exists() {
        if let Ok(existing_meta) = fs::metadata(path) {
            if existing_meta.is_file() && existing_meta.len() > 0 {
                let bak_path = backup_path_for(path);
                let bak_tmp = temp_path_for(&bak_path, op_id);
                if fs::copy(path, &bak_tmp).is_ok() {
                    if let Ok(bf) = File::open(&bak_tmp) {
                        let _ = bf.sync_all();
                    }
                    if fs::rename(&bak_tmp, &bak_path).is_err() {
                        let _ = fs::remove_file(&bak_tmp);
                    }
                } else {
                    let _ = fs::remove_file(&bak_tmp);
                }
            }
        }
    }

    if let Err(e) = fs::rename(&tmp_path, path) {
        let _ = fs::remove_file(&tmp_path);
        return Err(StateIoError::DiskError(format!(
            "Falha ao substituir arquivo de save state: {e}"
        )));
    }

    Ok(())
}

/// Lê e valida um arquivo de save state (gzip ou legado sem compressão).
/// Rejeita arquivos vazios ou streams gzip truncados/corrompidos.
pub fn read_state_validated(path: &Path) -> Result<Vec<u8>, StateIoError> {
    let raw = fs::read(path)
        .map_err(|e| StateIoError::DiskError(format!("Falha ao ler save state: {e}")))?;
    if raw.is_empty() {
        return Err(StateIoError::IncompatibleState(
            "Arquivo de save state está vazio.".to_string(),
        ));
    }

    if raw.len() >= 2 && raw[0] == 0x1f && raw[1] == 0x8b {
        let mut decoder = GzDecoder::new(raw.as_slice());
        let mut decompressed = Vec::new();
        decoder.read_to_end(&mut decompressed).map_err(|e| {
            StateIoError::IncompatibleState(format!("Save state corrompido ou truncado: {e}"))
        })?;
        if decompressed.is_empty() {
            return Err(StateIoError::IncompatibleState(
                "Save state descomprimido está vazio.".to_string(),
            ));
        }
        Ok(decompressed)
    } else {
        Ok(raw)
    }
}

/// Tenta recuperar o save state a partir do arquivo de backup `.bak`.
pub fn read_backup_state_validated(path: &Path) -> Result<Vec<u8>, StateIoError> {
    let bak = backup_path_for(path);
    read_state_validated(&bak)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::{SystemTime, UNIX_EPOCH};

    fn unique_test_dir(prefix: &str) -> PathBuf {
        let nanos = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos();
        std::env::temp_dir().join(format!("ue_{prefix}_{nanos}"))
    }

    #[test]
    fn atomic_write_creates_backup_and_recovers() {
        let dir = unique_test_dir("state_atomic");
        let state_path = dir.join("slot1.state");

        let v1 = b"first-valid-save-state-payload";
        let v2 = b"second-valid-save-state-payload-updated";

        write_state_atomic(&state_path, v1, 1).expect("v1 write");
        assert_eq!(read_state_validated(&state_path).unwrap(), v1);
        assert!(!backup_path_for(&state_path).exists());

        write_state_atomic(&state_path, v2, 2).expect("v2 write");
        assert_eq!(read_state_validated(&state_path).unwrap(), v2);
        assert!(backup_path_for(&state_path).exists());
        assert_eq!(read_backup_state_validated(&state_path).unwrap(), v1);

        // Simula corrupção do arquivo principal e valida recuperação via .bak
        fs::write(&state_path, b"\x1f\x8b\x08\x00truncated").unwrap();
        let err = read_state_validated(&state_path).unwrap_err();
        assert_eq!(err.status(), StateOpStatus::IncompatibleState);
        assert_eq!(read_backup_state_validated(&state_path).unwrap(), v1);

        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn rejects_empty_and_truncated_files() {
        let dir = unique_test_dir("state_trunc");
        fs::create_dir_all(&dir).unwrap();

        // Empty write is rejected
        let p = dir.join("empty.state");
        let err = write_state_atomic(&p, &[], 1).unwrap_err();
        assert_eq!(err.status(), StateOpStatus::CoreFailed);
        assert!(!p.exists());

        // Empty file on disk is rejected
        fs::write(&p, &[]).unwrap();
        let err = read_state_validated(&p).unwrap_err();
        assert_eq!(err.status(), StateOpStatus::IncompatibleState);

        // Truncated gzip file is rejected
        let valid = b"some-real-emulator-ram-snapshot-1234567890";
        write_state_atomic(&p, valid, 2).unwrap();
        let bytes = fs::read(&p).unwrap();
        let truncated = &bytes[..bytes.len() / 2];
        fs::write(&p, truncated).unwrap();
        let err = read_state_validated(&p).unwrap_err();
        assert_eq!(err.status(), StateOpStatus::IncompatibleState);

        let _ = fs::remove_dir_all(&dir);
    }
}
