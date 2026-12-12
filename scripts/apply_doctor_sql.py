#!/usr/bin/env python3
"""Terapkan migrasi SQL modul dokter ke database Supabase.

Memakai Supabase Management API (POST /v1/projects/{ref}/database/query),
sehingga tidak perlu psql maupun password database.

Kebutuhan:
  SUPABASE_ACCESS_TOKEN   Personal Access Token Supabase (sbp_...)
  .env                    SUPABASE_URL=https://<ref>.supabase.co

Contoh:
  SUPABASE_ACCESS_TOKEN=sbp_xxx python3 scripts/apply_doctor_sql.py
  SUPABASE_ACCESS_TOKEN=sbp_xxx python3 scripts/apply_doctor_sql.py --with-seed

Opsi --with-seed menjalankan juga supabase/10_doctor_demo_seed.sql
(butuh GANTI_DENGAN_FIREBASE_UID_DOKTER sudah diganti).
"""

from __future__ import annotations

import json
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

MIGRATIONS = [
    "supabase/09_doctor_module.sql",
    "supabase/11_doctor_patient_bridge.sql",
    "supabase/12_single_active_consultation.sql",
]
SEED = "supabase/10_doctor_demo_seed.sql"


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


def project_ref(url: str) -> str | None:
    match = re.match(r"https://([a-z0-9]+)\.supabase\.co", url.strip())
    return match.group(1) if match else None


def run_query(ref: str, token: str, sql: str) -> str:
    request = urllib.request.Request(
        f"https://api.supabase.com/v1/projects/{ref}/database/query",
        data=json.dumps({"query": sql}).encode("utf-8"),
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
        },
        method="POST",
    )
    with urllib.request.urlopen(request, timeout=180) as response:
        return response.read().decode("utf-8", errors="replace")


def main() -> int:
    env = load_env()
    token = os.environ.get("SUPABASE_ACCESS_TOKEN") or env.get(
        "SUPABASE_ACCESS_TOKEN", ""
    )
    url = os.environ.get("SUPABASE_URL") or env.get("SUPABASE_URL", "")
    ref = project_ref(url)

    if not token:
        print(
            "SUPABASE_ACCESS_TOKEN belum tersedia.\n"
            "Buat Personal Access Token di Supabase Dashboard -> Account -> "
            "Access Tokens, lalu jalankan:\n"
            "  SUPABASE_ACCESS_TOKEN=sbp_xxx python3 scripts/apply_doctor_sql.py",
            file=sys.stderr,
        )
        return 2
    if not ref:
        print(
            "SUPABASE_URL tidak ditemukan/invalid di .env. "
            "Contoh: SUPABASE_URL=https://abcdefghijkl.supabase.co",
            file=sys.stderr,
        )
        return 2

    files = list(MIGRATIONS)
    if "--with-seed" in sys.argv:
        files.append(SEED)

    for relative in files:
        path = ROOT / relative
        if not path.exists():
            print(f"[lewati] {relative} tidak ditemukan", file=sys.stderr)
            continue
        sql = path.read_text()
        print(f"[jalankan] {relative} ({len(sql)} karakter) ...")
        try:
            result = run_query(ref, token, sql)
        except urllib.error.HTTPError as error:
            detail = error.read().decode("utf-8", errors="replace")
            print(f"  GAGAL {error.code}: {detail}", file=sys.stderr)
            return 1
        except urllib.error.URLError as error:
            print(f"  GAGAL koneksi: {error.reason}", file=sys.stderr)
            return 1
        snippet = result.strip()
        print(f"  OK: {snippet[:400] if snippet else '(tanpa keluaran)'}")

    print("Selesai.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
