#!/usr/bin/env bash
# Terapkan berkas SQL ke project Supabase (remote) memakai Supabase CLI.
#
# Pemakaian:
#   ./scripts/apply_doctor_sql.sh                     # default: 09_doctor_module.sql
#   ./scripts/apply_doctor_sql.sh supabase/11_...sql
#
# Kebutuhan di .env:
#   SUPABASE_URL=https://<ref>.supabase.co
#   SUPABASE_ACCESS_TOKEN=sbp_...   (scope: database_read, database_write)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="$ROOT/.env"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Berkas .env tidak ditemukan." >&2
  exit 1
fi

get_env() {
  # Membaca nilai dari .env tanpa menampilkannya.
  sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$ENV_FILE" \
    | tail -n1 \
    | sed -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//"
}

URL="$(get_env SUPABASE_URL)"
TOKEN="$(get_env SUPABASE_ACCESS_TOKEN)"
REF="$(printf '%s' "$URL" | sed -n 's#https://\([a-z0-9]*\)\.supabase\.co.*#\1#p')"

if [[ -z "$REF" ]]; then
  echo "SUPABASE_URL tidak valid atau belum diisi di .env." >&2
  exit 2
fi

if [[ -z "$TOKEN" ]]; then
  cat >&2 <<'MSG'
SUPABASE_ACCESS_TOKEN belum ada di .env.

Tambahkan satu baris berikut (tanpa tanda kutip), lalu jalankan lagi:
  SUPABASE_ACCESS_TOKEN=sbp_xxxxxxxxxxxxxxxx

Token dibuat di Supabase Dashboard -> Account -> Access Tokens
(scope minimal: database_read, database_write).
MSG
  exit 3
fi

SQL_FILE="${1:-supabase/09_doctor_module.sql}"
if [[ ! -f "$ROOT/$SQL_FILE" && ! -f "$SQL_FILE" ]]; then
  echo "Berkas SQL tidak ditemukan: $SQL_FILE" >&2
  exit 4
fi
PATH_ARG="$SQL_FILE"
[[ -f "$ROOT/$SQL_FILE" ]] && PATH_ARG="$ROOT/$SQL_FILE"

echo "Menerapkan $SQL_FILE ke project $(printf '%s' "$REF" | cut -c1-6)…"
SUPABASE_ACCESS_TOKEN="$TOKEN" "$ROOT/scripts/sb.sh" \
  db query --remote="$REF" --file "$PATH_ARG" --yes
