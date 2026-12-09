#!/usr/bin/env bash
# Build Flutter Web di Vercel.
#
# Vercel tidak menyediakan Flutter SDK, jadi SDK diunduh saat build lalu
# proyek di-build ke build/web. Kredensial diambil dari Environment Variables
# Vercel dan ditulis ke .env (flutter_dotenv membacanya sebagai asset).
set -euo pipefail

FLUTTER_DIR="${HOME}/flutter"

if [ ! -x "${FLUTTER_DIR}/bin/flutter" ]; then
  echo "Mengunduh Flutter SDK (stable)..."
  git clone --depth 1 -b stable https://github.com/flutter/flutter.git "${FLUTTER_DIR}"
fi

export PATH="${FLUTTER_DIR}/bin:${PATH}"
flutter --version
flutter config --enable-web

flutter pub get

# .env hanya berisi kunci publik (Supabase anon + Firebase web config).
cat > .env <<EOF
SUPABASE_URL=${SUPABASE_URL:-}
SUPABASE_ANON_KEY=${SUPABASE_ANON_KEY:-}
FIREBASE_WEB_API_KEY=${FIREBASE_WEB_API_KEY:-}
FIREBASE_WEB_APP_ID=${FIREBASE_WEB_APP_ID:-}
FIREBASE_WEB_MESSAGING_SENDER_ID=${FIREBASE_WEB_MESSAGING_SENDER_ID:-}
FIREBASE_WEB_PROJECT_ID=${FIREBASE_WEB_PROJECT_ID:-}
FIREBASE_WEB_AUTH_DOMAIN=${FIREBASE_WEB_AUTH_DOMAIN:-}
FIREBASE_WEB_STORAGE_BUCKET=${FIREBASE_WEB_STORAGE_BUCKET:-}
EOF

flutter build web --release
