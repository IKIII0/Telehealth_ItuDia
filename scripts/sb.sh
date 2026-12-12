#!/usr/bin/env bash
# Wrapper Supabase CLI lokal (tanpa instalasi global).
# HOME diarahkan ke folder project agar CLI tidak menulis ke ~/.supabase
# (read-only di sandbox).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export HOME="$ROOT/.tools/home"
mkdir -p "$HOME"
exec "$ROOT/.tools/supabase" "$@"
