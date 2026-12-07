#!/usr/bin/env python3
"""Terapkan satu berkas SQL ke Supabase via Management API.

Dipakai ketika Supabase CLI menolak format Personal Access Token, tetapi token
itu valid. Hanya berkas yang diberikan yang dijalankan (tidak ada berkas lain).

Pemakaian:
    python3 scripts/apply_sql_management_api.py supabase/13_fix_prescription_message.sql
"""

from __future__ import annotations

import json
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def load_env() -> dict[str, str]:
    env: dict[str, str] = {}
    path = ROOT / ".env"
    if not path.exists():
        return env
    for raw in path.read_text().splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        env[key.strip()] = value.strip().strip('"').strip("'")
    return env


def main() -> int:
    if len(sys.argv) < 2:
        print("Pemakaian: apply_sql_management_api.py <file.sql>", file=sys.stderr)
        return 64

    target = Path(sys.argv[1])
    if not target.is_absolute():
        target = (ROOT / target) if (ROOT / target).exists() else Path.cwd() / target
    if not target.exists():
        print(f"Berkas SQL tidak ditemukan: {sys.argv[1]}", file=sys.stderr)
        return 66

    env = load_env()
    token = env.get("SUPABASE_ACCESS_TOKEN", "")
    url = env.get("SUPABASE_URL", "")
    match = re.match(r"https://([a-z0-9]+)\.supabase\.co", url.strip())
    if not token or not match:
        print("SUPABASE_ACCESS_TOKEN / SUPABASE_URL belum valid di .env.", file=sys.stderr)
        return 2

    ref = match.group(1)
    sql = target.read_text()
    print(f"Menerapkan {target.name} ({len(sql)} karakter) ke project {ref[:6]}...")

    request = urllib.request.Request(
        f"https://api.supabase.com/v1/projects/{ref}/database/query",
        data=json.dumps({"query": sql}).encode("utf-8"),
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
        },
        method="POST",
    )

    try:
        with urllib.request.urlopen(request, timeout=180) as response:
            body = response.read().decode("utf-8", errors="replace")
        print("BERHASIL:", body[:600] if body.strip() else "(tanpa keluaran)")
        return 0
    except urllib.error.HTTPError as error:
        detail = error.read().decode("utf-8", errors="replace")
        print(f"GAGAL {error.code}: {detail}", file=sys.stderr)
        return 1
    except urllib.error.URLError as error:
        print(f"GAGAL koneksi: {error.reason}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
