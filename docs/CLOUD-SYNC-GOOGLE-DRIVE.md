# Cloud Sync com Google Drive — Guia de Configuração

O **Universal Emu** sincroniza seus saves de bateria (`.srm`, `.sav`, `.mcr`, `.eep`, `.fla`, `.dsv`, `.rtc`, `.nv`) e, opcionalmente, Save States (`.state`, `.state0`..`.state9`, até 32 MB por arquivo) diretamente com a sua conta do **Google Drive**, sem servidores intermediários e sem necessidade de `client_secret`.

---

## Passo 1: Criar projeto e ativar a Google Drive API

1. Acesse o [Google Cloud Console](https://console.cloud.google.com/).
2. Crie um novo projeto (ex.: `Universal Emu Sync`) ou selecione um existente.
3. No menu lateral, vá em **APIs e serviços → Biblioteca**.
4. Pesquise por **Google Drive API** e clique em **Ativar**.

---

## Passo 2: Configurar a Tela de Consentimento OAuth

1. Vá em **APIs e serviços → Tela de permissão OAuth** (ou **Google Auth Platform → Público-alvo / Escopos**).
2. Selecione o tipo **Externo** (para contas Google pessoais) e preencha o nome do app (ex.: `Universal Emu`) e seu e-mail de suporte.
3. Em **Escopos**, adicione exclusivamente o escopo restrito:
   ```text
   https://www.googleapis.com/auth/drive.file
   ```
   > Este escopo concede acesso **somente** aos arquivos e pastas criados pelo próprio Universal Emu (`UniversalEmu/Saves/<coreId>/`), sem acesso ao restante do seu Google Drive.
4. Em **Usuários de teste** (enquanto o app estiver em modo *Testing*), adicione os e-mails das contas Google que você usará para sincronizar.

---

## Passo 3: Criar os OAuth 2.0 Client IDs (Desktop e Android)

Vá em **APIs e serviços → Credenciais → Criar credenciais → ID do cliente OAuth**.

### 3.1. Client ID para Desktop (Windows)
- **Tipo de aplicativo:** `App para computador` (*Desktop app*).
- **Nome:** `Universal Emu Windows`.
- Copie o **ID do cliente** gerado (ex.: `123456789-xxxx.apps.googleusercontent.com`).
- O fluxo Desktop usa loopback local efêmero (`http://127.0.0.1:<porta>/callback`), suportado nativamente pelo tipo *Desktop app*.

### 3.2. Client ID para Android
- **Tipo de aplicativo:** `Android`.
- **Nome:** `Universal Emu Android`.
- **Nome do pacote:** `io.github.wanderssonalves.universal_emu`.
- **Impressão digital do certificado SHA-1:** informe o SHA-1 da sua keystore (debug ou release). Para obter o SHA-1 local:
  ```bash
  keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android
  ```
- Habilite **Custom URI Scheme** se exibido nas configurações avançadas do cliente Android. O redirecionamento configurado no manifesto é `io.github.wanderssonalves.universal_emu:/oauth2redirect`.
- Copie o **ID do cliente** gerado para Android.

---

## Passo 4: Informar os Client IDs no Universal Emu

Você pode fornecer os Client IDs em **tempo de compilação** (`--dart-define`) ou em **tempo de execução** via arquivo `cloud_sync_config.json`.

### Opção A — Via `--dart-define` (build)

**Windows:**
```bash
flutter build windows --release \
  --dart-define=GOOGLE_DRIVE_CLIENT_ID_DESKTOP=SEU_CLIENT_ID_DESKTOP.apps.googleusercontent.com
```

**Android:**
```bash
flutter build apk --release \
  --dart-define=GOOGLE_DRIVE_CLIENT_ID_ANDROID=SEU_CLIENT_ID_ANDROID.apps.googleusercontent.com
```

*(Também é possível passar ambas as flags no mesmo comando ou durante `flutter run`.)*

### Opção B — Via `cloud_sync_config.json` (runtime)

Crie o arquivo `cloud_sync_config.json` na pasta raiz de dados do app (`<data_root>/cloud_sync_config.json`):

```json
{
  "GOOGLE_DRIVE_CLIENT_ID_DESKTOP": "SEU_CLIENT_ID_DESKTOP.apps.googleusercontent.com",
  "GOOGLE_DRIVE_CLIENT_ID_ANDROID": "SEU_CLIENT_ID_ANDROID.apps.googleusercontent.com"
}
```

Quando presente, `cloud_sync_config.json` sobrescreve os valores definidos em tempo de compilação, permitindo testar ou alternar credenciais sem recompilar o aplicativo.

---

## Passo 5: Conectar e sincronizar no aplicativo

1. Abra o **Universal Emu** e vá em **Configurações → Geral → Cloud Sync (Google Drive)**.
2. Clique em **Conectar Google Drive** e conclua a autorização no navegador.
3. Ative **Sincronização Automática** (sincroniza antes de abrir o jogo com timeout de segurança e após encerrar a sessão, com fila offline automática) e, se desejar, **Incluir Save States (máx. 32 MB)**.
4. Use **Sincronizar Agora** sempre que quiser forçar um merge completo (3-way SHA-256).
   - Antes de qualquer sobrescrita por um arquivo remoto, uma cópia de segurança é gravada em `saves/.cloud_backups/`.
   - Se o save local e o remoto forem modificados de forma divergente, o app **nunca sobrescreve** automaticamente: um banner de conflito permite escolher entre **Manter Local (enviar)**, **Usar do Google Drive** ou **Manter Ambos**.

---

## Segurança e Privacidade

- **OAuth 2.0 com PKCE (RFC 7636 / S256) e `state` anti-CSRF:** a troca de código por token usa `code_verifier` e `code_challenge` gerados localmente com SHA-256. **Nenhum `client_secret` é necessário ou embutido no aplicativo.**
- **Escopo mínimo (`drive.file`):** o app enxerga apenas os arquivos que ele próprio cria dentro de `UniversalEmu/Saves/`.
- **Criptografia de tokens em repouso:** as credenciais (`refresh_token` e `access_token`) são salvas em `<data_root>/gdrive_credentials.dat` criptografadas pelo cofre nativo do sistema operacional:
  - **Windows:** Windows **DPAPI** (*Data Protection API*) vinculado ao usuário logado.
  - **Android:** **Android Keystore** com chave protegida por hardware/sistema.
- **Desconexão limpa:** clicar em **Desconectar** revoga o token em `https://oauth2.googleapis.com/revoke` e remove `gdrive_credentials.dat` do dispositivo.
