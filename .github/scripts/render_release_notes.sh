#!/usr/bin/env bash
set -euo pipefail

TAG="${1:?Usage: render_release_notes.sh <tag> <repo> <short_sha> [version]}"
REPO="${2:-wanderssonalves/universal-emu}"
SHORT_SHA="${3:-main}"
APP_VERSION="${4:-}"

if [ -z "$APP_VERSION" ] && [ -f "app/pubspec.yaml" ]; then
  APP_VERSION="$(sed -nE 's/^[[:space:]]*version:[[:space:]]*["'\'']?([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' app/pubspec.yaml | head -n 1)"
fi
APP_VERSION="${APP_VERSION:-1.0.0}"

BASE_URL="https://github.com/${REPO}/releases/download/${TAG}"

cat <<EOF
## ⬇️ Download Rápido — Universal Emu (v${APP_VERSION})

| Plataforma | Pacote | Download Direto |
| :--- | :--- | :--- |
| 🖥️ **Windows x64** *(Instalador recomendado)* | \`UniversalEmu-Windows-x64-Setup.exe\` | [**Baixar Instalador (.exe)**](${BASE_URL}/UniversalEmu-Windows-x64-Setup.exe) |
| 🖥️ **Windows x64** *(Portátil ZIP)* | \`UniversalEmu-Windows-x64-Portable.zip\` | [**Baixar Portátil (.zip)**](${BASE_URL}/UniversalEmu-Windows-x64-Portable.zip) |
| 📱 **Android arm64-v8a** *(Celular / Tablet)* | \`UniversalEmu-Android-arm64.apk\` | [**Baixar APK Android**](${BASE_URL}/UniversalEmu-Android-arm64.apk) |
| 🔐 **Integridade (SHA-256)** | \`SHA256SUMS-Windows.txt\` · \`SHA256SUMS-Android.txt\` | [Windows SHA-256](${BASE_URL}/SHA256SUMS-Windows.txt) · [Android SHA-256](${BASE_URL}/SHA256SUMS-Android.txt) |

---

### 🚀 Guia Rápido de Instalação

- **🖥️ Windows x64:** Execute o instalador \`UniversalEmu-Windows-x64-Setup.exe\` (ou extraia o \`.zip\` portátil e abra \`universal_emu.exe\`). Na primeira abertura, adicione suas ROMs e conecte opcionalmente RetroAchievements e Google Drive.
- **📱 Android arm64-v8a:** Baixe \`UniversalEmu-Android-arm64.apk\`, toque no arquivo e autorize *"Instalar apps desconhecidos"* se solicitado. Os motores Libretro já vêm embutidos no APK prontos para jogar.

---

> **Build:** \`v${APP_VERSION}\` (\`${SHORT_SHA}\`) · **Tag:** \`${TAG}\`
EOF
