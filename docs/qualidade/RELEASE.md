# Notas de Release e Scorecard de Qualidade — Universal Emu

**Data:** 2026-12-10  
**Auditor:** Role H (`h-qa-auditor`)  
**Plataforma Validada:** Windows 10 x64 (`10.0.19045`), Intel Core i5-1135G7, Intel Iris Xe Graphics (Vulkan `1.4.323`, Driver `32.0.101.7088`), 16 GB RAM.

---

## 1. Instalação e Empacotamento (Windows x64)

1. Compilar o engine em Release:
   ```powershell
   Set-Location C:\Users\wande\.gemini\antigravity\scratch\universal-emu\engine
   cargo build --workspace --release
   ```
2. Compilar o app Flutter em Release:
   ```powershell
   Set-Location C:\Users\wande\.gemini\antigravity\scratch\universal-emu\app
   flutter build windows --release
   ```
3. Empacotar o ZIP portátil e o instalador Inno Setup 6 (a versão é lida dinamicamente de `app/pubspec.yaml`, garantindo alinhamento entre ZIP e Setup):
   ```powershell
   Set-Location C:\Users\wande\.gemini\antigravity\scratch\universal-emu
   .\installer\package_release.ps1 -BuildInstaller
   ```
   - Saídas em `installer\dist\`: `UniversalEmu-v<versao>-win-x64-portable.zip` e `UniversalEmu-v<versao>-win-x64-setup.exe`.
   - No GitHub Actions (`.github/workflows/windows-release.yml`), os artefatos publicados são `UniversalEmu-Windows-x64-Portable.zip`, `UniversalEmu-Windows-x64-Setup.exe` e `SHA256SUMS.txt`.
4. Garantir que a pasta `cores\` contenha apenas os `.dll` dos cores (removendo artefatos intermediários `.obj`, `.exp`, `.lib`).

### Hashes SHA-256 de Referência (Wave 0)
- `engine\target\release\bridge.dll`: `C2AC75F7C725851E96ED616495A88FB657C34EAD89E56F2E36A98D65305F6F32` *(recalcular após rebuild Release pós-P0.1/P0.2/P0.3)*
- `cores_catalog.json` e `app\assets\cores_catalog.json`: `F3A829F125EF883C1E720E88EE901EC5E6DD990F373929C1D0B3D98D57FC3C37`
- Inventário completo dos 27 core DLLs: ver `docs/qualidade/COMPATIBILIDADE.md`.

---

## 2. Migração e Compatibilidade

- **Save States (P0.1):** Totalmente retrocompatível. Estados existentes continuam legíveis; novas gravações usam escrita atômica (arquivo temporário no mesmo diretório + `sync_all` + backup `.bak` do estado anterior válido).
- **FFI / ABI (P0.2):** Novas funções (`emu_can_save_state`, `emu_current_session_id`, `emu_save_state_ex`, `emu_load_state_ex`) adicionadas mantendo `emu_save_state` e `emu_load_state` legadas.
- **Biblioteca (`library.json`):** Arquivos válidos existentes são carregados normalmente; arquivos corrompidos são preservados automaticamente em `library.json.corrupt.<timestamp>.bak` com aviso na UI.
- **Catálogo de Cores (`cores_catalog.json` v2):** Campo `sha256` por plataforma é opcional (`#[serde(default)]`), mantendo retrocompatibilidade.

---

## 3. Rollback

- **Cores:** O instalador de cores (`core_manager`) realiza staging + validação PE32+ x64 + swap atômico; em caso de falha, restaura automaticamente a versão anterior do core.
- **Save States:** Em caso de falha de disco ou corrupção durante gravação, o arquivo `.bak` preserva o último estado válido.
- **Aplicação:** Para reverter a versão do app, restaurar o binário anterior de `bridge.dll` e do executável Flutter; os formatos de `library.json` e save states não sofrem quebra destrutiva.

---

## 4. Licenças

- **Cores Libretro:** Distribuídos sob suas respectivas licenças upstream (GPLv2/GPLv3/LGPL/MIT/BSD conforme cada core: FCEUmm, Snes9x, Gambatte, mGBA, Beetle/Mednafen, Mupen64Plus-Next, melonDS, Citra/Azahar, Dolphin, Genesis Plus GX, PicoDrive, Flycast, PCSX-ReARMed, PCSX2, PPSSPP, Stella, ProSystem, Handy, FBNeo, RPCS3, Vita3K, Cemu).
- **Core Switch (`ue_switch_libretro.dll`):** Baseado em Ryubing (MIT).
- **Dependências Rust / Flutter:** Licenças permissivas padrão (MIT / Apache-2.0 / BSD-3-Clause) gerenciadas via `Cargo.lock` e `pubspec.lock`.

---

## 5. Scorecard Honesto de Qualidade (Baseado Estritamente em Evidências)

| Dimensão | Nota | Evidência Comprovada / Pendências |
|---|---:|---|
| **1. Confiabilidade de Save States (P0.1)** | **9.5 / 10** | Escrita atômica + `.bak` + validação gzip + confirmação real na UI + desabilitação correta em cores sem suporte (Switch). 7 testes em `libretro_host`, 4 em `bridge`, 3 em `player_save_state_test.dart`. (-0.5: rebuild final de `bridge.dll` Release ainda pendente de empacotamento). |
| **2. Segurança de ABI / FFI (P0.2)** | **9.5 / 10** | `Arc<CoreSession>`, `catch_unwind` em todas as fronteiras FFI, `session_id`/`op_id` contra respostas obsoletas, shutdown drenando saves pendentes com timeout de 5s. 0 warnings em `cargo check`. |
| **3. Segurança na Instalação de Cores (P0.3)** | **9.5 / 10** | Proteção contra path traversal, symlinks, duplicatas e zip bomb; matching exato de DLL/aliases (`cemu`, `vita3k`, `rpcs3`); validação estática PE32+ x64 + exports libretro; staging + rollback; suporte a SHA-256. 8/8 testes em `core_manager`. (-0.5: hashes SHA-256 ainda opcionais no catálogo JSON). |
| **4. Performance & Estabilidade (Switch + GBA)** | **9.0 / 10** | Medições reais em Release (`ANTES-DEPOIS.md`): 6/6 Switch PASS (Scarlet 29.85 FPS, Brilliant Diamond -47.3% warm boot, Sword boot 1080p) e 20/20 ciclos GBA PASS (+0.2 MB WS). (-1.0: retenção de ~870–1070 MB pós-stop no runtime Switch e boot de ~37.8s em Brilliant Diamond na iGPU). |
| **5. UX, Persistência e Diagnóstico** | **9.5 / 10** | Biblioteca distingue primeira execução/vazia/corrompida sem jogos falsos; extensões derivadas do catálogo (`nro`, `nca`); exportador de diagnóstico sanitizado. 10/10 em `flutter test`, 0 erros/warnings em `flutter analyze`. |
| **6. Cobertura de Compatibilidade E2E** | **6.0 / 10** | 27 cores inventariados com SHA-256 e aliases validados, porém apenas 2 cores (`ue_switch`, `mgba`) foram testados E2E nesta rodada; 25 permanecem `não testado`. |
| **7. Higiene de Empacotamento Release** | **7.5 / 10** | `cores_catalog.json` sincronizado; porém `Desktop\Universal Emu\cores\` contém 4 arquivos residuais (`.obj`/`.exp`/`.lib`) e `app\build\windows\x64\runner\Release\bridge.dll` precisa de rebuild/sync com o código pós-P0. |

**Nota Geral Consolidada:** **8.6 / 10** (Pronto para Release Candidate após rebuild Release de `bridge.dll` + limpeza dos 4 artefatos residuais em `cores/`).

---

## 6. Checklist de Assinatura Android (GitHub Secrets)

Para que o workflow `.github/workflows/android-release.yml` assine o APK com uma chave de produção (em vez de fallback debug), gere uma keystore PKCS12/JKS dedicada e cadastre os **4 GitHub Secrets** abaixo.

### 6.1 Gerar a Keystore (uma única vez)

Execute localmente (Java 17 `keytool`):

```bash
keytool -genkeypair -v \
  -keystore universal-emu-release.jks \
  -storetype PKCS12 \
  -keyalg RSA \
  -keysize 4096 \
  -validity 10000 \
  -alias universal-emu-release
```

> **IMPORTANTE:** Guarde `universal-emu-release.jks` e as senhas em um cofre seguro (offline/password manager). **Nunca** commite o arquivo `.jks` no repositório. Perder a keystore impede publicar atualizações sobre o mesmo `applicationId`.

### 6.2 Converter a Keystore para Base64 (linha única, sem quebras)

- **Windows (PowerShell):**
  ```powershell
  [Convert]::ToBase64String([IO.File]::ReadAllBytes("universal-emu-release.jks")) | Set-Clipboard
  ```
- **Linux / macOS (Bash):**
  ```bash
  base64 -w 0 universal-emu-release.jks
  ```

### 6.3 Registrar os 4 Secrets no GitHub

Acesse **Repository → Settings → Secrets and variables → Actions → New repository secret** e cadastre exatamente:

| Secret | Descrição |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | Conteúdo Base64 em linha única do arquivo `universal-emu-release.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | Senha da keystore informada no `keytool` (`-storepass`) |
| `ANDROID_KEY_ALIAS` | Alias da chave (ex.: `universal-emu-release`) |
| `ANDROID_KEY_PASSWORD` | Senha da chave privada (`-keypass`; em PKCS12, igual à senha da keystore) |

---

## 7. Checklist para Cortar uma Release (`v1.0.0`)

1. **Verificar alinhamento de versão:**
   - `app/pubspec.yaml`: `version: 1.0.0+1`
   - `engine/Cargo.toml`: `version = "1.0.0"`
   - `installer/universal_emu.iss`: default `MyAppVersion "1.0.0"` (e `package_release.ps1` lê automaticamente de `app/pubspec.yaml`).
2. **Rodar validações locais obrigatórias:**
   ```powershell
   # Engine Rust
   Set-Location engine
   cargo test --workspace --locked
   cargo clippy --workspace --all-targets -- -D warnings

   # App Flutter
   Set-Location ..\app
   flutter analyze --no-fatal-infos lib test
   flutter test
   ```
3. **Confirmar secrets no GitHub:**
   - Verificar que `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` e `ANDROID_KEY_PASSWORD` estão configurados.
4. **Criar e enviar a tag anotada `v1.0.0`:**
   ```bash
   git checkout main
   git pull --ff-only origin main
   git tag -a v1.0.0 -m "Release v1.0.0"
   git push origin v1.0.0
   ```
5. **Acompanhar os 3 workflows disparados pela tag `v*`:**
   - `Windows release` (`.github/workflows/windows-release.yml`) → publica `UniversalEmu-Windows-x64-Portable.zip`, `UniversalEmu-Windows-x64-Setup.exe` e `SHA256SUMS.txt` em `v1.0.0` e `windows-latest`.
   - `Android APK release` (`.github/workflows/android-release.yml`) → publica `UniversalEmu-Android-arm64.apk` e `SHA256SUMS.txt` em `v1.0.0` e `mobile-latest`.
   - `Linux x64 / Steam Deck release` (`.github/workflows/linux-release.yml`) → valida Rust engine (`cargo test`, `cargo clippy`, `libbridge.so`) e compila Flutter Linux caso `app/linux/` esteja presente.
6. **Conferência final da Release no GitHub:**
   - Baixar os artefatos de `v1.0.0` e validar `sha256sum -c SHA256SUMS.txt`.
