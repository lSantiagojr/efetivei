#!/usr/bin/env bash
# Build da versão Web na Vercel: instala o Flutter fixo e gera build/web.
# As variáveis abaixo são públicas (URL do Supabase, chave publishable e
# ID do cliente OAuth Web) e vêm das variáveis de ambiente do projeto.
set -euo pipefail

FLUTTER_VERSION="${FLUTTER_VERSION:-3.50.3}"
FLUTTER_DIR="${HOME}/flutter-${FLUTTER_VERSION}"

if [ ! -x "${FLUTTER_DIR}/bin/flutter" ]; then
  curl -sSfL "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
    | tar -xJ -C "${HOME}"
  mv "${HOME}/flutter" "${FLUTTER_DIR}"
fi
export PATH="${FLUTTER_DIR}/bin:${PATH}"
git config --global --add safe.directory "${FLUTTER_DIR}"

flutter --version
flutter config --no-analytics >/dev/null
flutter pub get --enforce-lockfile

defines=()
for key in SUPABASE_URL SUPABASE_PUBLISHABLE_KEY AUTH_GOOGLE AUTH_EMAIL_OTP GOOGLE_WEB_CLIENT_ID; do
  if [ -n "${!key:-}" ]; then
    defines+=("--dart-define=${key}=${!key}")
  fi
done

flutter build web --release --no-web-resources-cdn "${defines[@]}"
python3 -B tool/web_sw_assets.py
