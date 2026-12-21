//! Ring buffer em memória para Rewind em tempo real de Save States.

use std::collections::VecDeque;
use std::sync::atomic::{AtomicBool, Ordering};

/// Quantidade máxima padrão de snapshots mantidos no ring buffer (~10s a 1 snapshot/20 frames @ 60 FPS).
pub const DEFAULT_MAX_SNAPSHOTS: usize = 30;

/// Tamanho máximo permitido por snapshot individual (4 MiB).
pub const MAX_SNAPSHOT_BYTES: usize = 4 * 1024 * 1024;

/// Teto padrão total de memória do ring buffer (120 MiB).
pub const DEFAULT_MAX_TOTAL_BYTES: usize = DEFAULT_MAX_SNAPSHOTS * MAX_SNAPSHOT_BYTES;

/// Intervalo padrão de captura em frames (1 snapshot a cada 20 frames).
pub const REWIND_CAPTURE_INTERVAL_FRAMES: u64 = 20;

static DEFAULT_REWIND_ENABLED: AtomicBool = AtomicBool::new(true);

pub fn set_default_rewind_enabled(enabled: bool) {
    DEFAULT_REWIND_ENABLED.store(enabled, Ordering::SeqCst);
}

pub fn default_rewind_enabled() -> bool {
    DEFAULT_REWIND_ENABLED.load(Ordering::SeqCst)
}

/// Ring buffer limitado para snapshots de rewind em memória.
#[derive(Debug)]
pub struct RewindBuffer {
    slots: VecDeque<Vec<u8>>,
    max_snapshots: usize,
    max_snapshot_bytes: usize,
    max_total_bytes: usize,
    total_bytes: usize,
    enabled: bool,
}

impl Default for RewindBuffer {
    fn default() -> Self {
        Self::new()
    }
}

impl RewindBuffer {
    /// Cria um novo ring buffer com capacidade para 30 snapshots de até 4 MiB cada.
    pub fn new() -> Self {
        Self::with_limits(
            DEFAULT_MAX_SNAPSHOTS,
            MAX_SNAPSHOT_BYTES,
            DEFAULT_MAX_TOTAL_BYTES,
        )
    }

    /// Cria um ring buffer com limites customizados.
    pub fn with_limits(
        max_snapshots: usize,
        max_snapshot_bytes: usize,
        max_total_bytes: usize,
    ) -> Self {
        Self {
            slots: VecDeque::with_capacity(max_snapshots.min(64)),
            max_snapshots,
            max_snapshot_bytes,
            max_total_bytes,
            total_bytes: 0,
            enabled: true,
        }
    }

    /// Habilita ou desabilita o rewind. Ao desabilitar, limpa snapshots existentes para liberar RAM.
    pub fn set_enabled(&mut self, enabled: bool) {
        self.enabled = enabled;
        if !enabled {
            self.clear();
        }
    }

    pub fn is_enabled(&self) -> bool {
        self.enabled
    }

    /// Verifica se um snapshot de `size` bytes pode ser capturado nas regras atuais.
    pub fn can_capture_size(&self, size: usize) -> bool {
        self.enabled
            && self.max_snapshots > 0
            && size > 0
            && size <= self.max_snapshot_bytes
            && size <= self.max_total_bytes
    }

    /// Insere um snapshot no topo do ring buffer, descartando os mais antigos se necessário.
    /// Retorna `true` se o snapshot foi armazenado ou `false` se foi rejeitado.
    pub fn push(&mut self, snapshot: Vec<u8>) -> bool {
        if !self.can_capture_size(snapshot.len()) {
            return false;
        }

        while self.slots.len() >= self.max_snapshots
            || self.total_bytes.saturating_add(snapshot.len()) > self.max_total_bytes
        {
            let Some(evicted) = self.slots.pop_front() else {
                break;
            };
            self.total_bytes = self.total_bytes.saturating_sub(evicted.len());
        }

        self.total_bytes = self.total_bytes.saturating_add(snapshot.len());
        self.slots.push_back(snapshot);
        true
    }

    /// Insere um snapshot respeitando a trava de RetroAchievements Hardcore.
    /// Se `hardcore_active` for `true`, limpa o buffer e rejeita a captura.
    pub fn push_with_hardcore_guard(&mut self, snapshot: Vec<u8>, hardcore_active: bool) -> bool {
        if hardcore_active {
            if !self.slots.is_empty() {
                self.clear();
            }
            return false;
        }
        self.push(snapshot)
    }

    /// Remove e retorna o snapshot mais recente, ou `None` se desabilitado/vazio.
    pub fn pop(&mut self) -> Option<Vec<u8>> {
        if !self.enabled {
            return None;
        }
        let item = self.slots.pop_back()?;
        self.total_bytes = self.total_bytes.saturating_sub(item.len());
        Some(item)
    }

    /// Remove e retorna o snapshot mais recente respeitando a trava de RetroAchievements Hardcore.
    pub fn pop_with_hardcore_guard(&mut self, hardcore_active: bool) -> Option<Vec<u8>> {
        if hardcore_active {
            return None;
        }
        self.pop()
    }

    /// Remove todos os snapshots armazenados.
    pub fn clear(&mut self) {
        self.slots.clear();
        self.total_bytes = 0;
    }

    pub fn len(&self) -> usize {
        self.slots.len()
    }

    pub fn is_empty(&self) -> bool {
        self.slots.is_empty()
    }

    pub fn total_bytes(&self) -> usize {
        self.total_bytes
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn wrap_around_evicts_oldest_snapshots() {
        let mut buf = RewindBuffer::new();
        for i in 0..35u8 {
            assert!(buf.push(vec![i; 16]));
        }
        assert_eq!(buf.len(), DEFAULT_MAX_SNAPSHOTS);
        assert_eq!(buf.total_bytes(), DEFAULT_MAX_SNAPSHOTS * 16);

        // Deve retornar do mais recente (34) até o 5 (os 0..5 foram descartados).
        for expected in (5..35u8).rev() {
            let snap = buf.pop().expect("snapshot esperado");
            assert_eq!(snap, vec![expected; 16]);
        }
        assert!(buf.is_empty());
        assert_eq!(buf.total_bytes(), 0);
    }

    #[test]
    fn rejects_snapshots_exceeding_4mb_or_empty() {
        let mut buf = RewindBuffer::new();
        assert!(!buf.push(Vec::new()));
        assert!(!buf.push(vec![0xAA; MAX_SNAPSHOT_BYTES + 1]));
        assert!(buf.is_empty());

        assert!(buf.push(vec![0xBB; MAX_SNAPSHOT_BYTES]));
        assert_eq!(buf.len(), 1);
        assert_eq!(buf.total_bytes(), MAX_SNAPSHOT_BYTES);
    }

    #[test]
    fn enforces_total_byte_cap() {
        let mut buf = RewindBuffer::with_limits(10, 1024, 200);
        assert!(buf.push(vec![1; 100]));
        assert!(buf.push(vec![2; 100]));
        assert_eq!(buf.len(), 2);
        assert_eq!(buf.total_bytes(), 200);

        // Terceiro snapshot deve descartar o primeiro para manter <= 200 bytes.
        assert!(buf.push(vec![3; 100]));
        assert_eq!(buf.len(), 2);
        assert_eq!(buf.total_bytes(), 200);
        assert_eq!(buf.pop().unwrap()[0], 3);
        assert_eq!(buf.pop().unwrap()[0], 2);
        assert!(buf.pop().is_none());
    }

    #[test]
    fn empty_pop_returns_none() {
        let mut buf = RewindBuffer::new();
        assert!(buf.is_empty());
        assert_eq!(buf.len(), 0);
        assert!(buf.pop().is_none());
    }

    #[test]
    fn disabled_and_hardcore_guards_block_rewind() {
        let mut buf = RewindBuffer::new();
        assert!(buf.push_with_hardcore_guard(vec![1, 2, 3], false));
        assert_eq!(buf.len(), 1);

        // Hardcore ativo bloqueia pop sem consumir o buffer e bloqueia novas capturas (limpando).
        assert!(buf.pop_with_hardcore_guard(true).is_none());
        assert!(!buf.push_with_hardcore_guard(vec![4, 5, 6], true));
        assert!(buf.is_empty());

        // Desabilitar bloqueia push e limpa snapshots existentes.
        assert!(buf.push(vec![7, 8, 9]));
        assert_eq!(buf.len(), 1);
        buf.set_enabled(false);
        assert!(buf.is_empty());
        assert!(!buf.push(vec![10, 11, 12]));
        assert!(buf.pop().is_none());
    }
}
