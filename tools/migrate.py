import argparse
import hashlib
import os
import re
import sys
from pathlib import Path

import psycopg
from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parent.parent
MIGRATIONS_DIR = ROOT / "sql" / "migrations"
NAME_RE = re.compile(r"^(\d{4})_[a-z0-9_]+\.sql$")
LOCK_ID = 727001

BOOTSTRAP = """
CREATE TABLE IF NOT EXISTS schema_migrations (
    version text PRIMARY KEY,
    filename text NOT NULL,
    checksum text NOT NULL,
    applied_at timestamptz NOT NULL DEFAULT now()
);
"""
def load_files():
    if not MIGRATIONS_DIR.is_dir():
        sys.exit(f"ERROR: folder not found: {MIGRATIONS_DIR}")
    files, seen = [], set()
    for path in sorted(MIGRATIONS_DIR.glob("*.sql")):
        m = NAME_RE.match(path.name)
        if not m:
            sys.exit(f"ERROR: bad file name{path.name!r} (expected NNNN_name.sql)")
        version = m.group(1)
        if version in seen:
            sys.exit(f"ERROR: two files with version {version}")
        seen.add(version)
        body = path.read_text(encoding = "utf-8").replace("\r\n", "\n")
        if not body.strip():
            sys.exit(f"ERROR: {path.name} is empty. Write the SQL first, then run.")
        checksum = hashlib.sha256(body.encode("utf-8")).hexdigest()
        files.append((version, path.name, body, checksum))
    return files

def read_applied(conn):
    exists = conn.execute("SELECT to_regclass('schema_migrations')").fetchone()[0]
    if exists is None:
        return {}
    rows = conn.execute("SELECT version, checksum FROM schema_migrations").fetchall()
    return dict(rows)

def check(files, applied):
    by_version = {f[0]: f for f in files}
    for version, checksum in applied.items():
        if version not in by_version:
            sys.exit(f"ERROR: migration {version} is applied but its file is missing")
        if by_version[version][3] != checksum:
            sys.exit(f"ERROR: {by_version[version][1]} was edited after it was applied."
                     "undo the edit and put the change in a new migration.")
    pending = [f for f in files if f[0] not in applied]
    if applied and pending and pending[0][0] < max(applied):
         sys.exit(f"ERROR: {pending[0][1]} is older than the newest applied migration. "
                 "Give it a higher number.")
    return pending

def main():
    parser = argparse.ArgumentParser(description="Apply sql migrations.")
    parser.add_argument("--status", action="store_true",
                        help= "show applied and pending migeration, change nothing")
    args = parser.parse_args()

    load_dotenv(ROOT / ".env")
    url = os.environ.get("DATABASE_URL")
    if not url:
        sys.exit("ERROR: DATABASE_URL is not set (put it in .env)")

    files = load_files()

    with psycopg.connect(url, autocommit = True, connect_timeout=10) as conn:
        if args.status:
            applied = read_applied(conn)
            pending = check(files, applied)
            print(f"applied: {len(applied)} pending: {len(pending)}")
            for version, name, _, _ in files:
                print(f" [{'applied' if version in applied else 'PENDING'}] {name}")
            if not files:
                print(" (no migration files yet)")
            return 

        conn.execute("SELECT pg_advisory_lock(%s)", (LOCK_ID,))
        try:
            conn.execute(BOOTSTRAP)
            pending = check(files, read_applied(conn))
            if not pending:
                print("Nothing to apply. Database is up to date.")
                return 
            for version, name, body, checksum in pending:
                print(f"applying {name}...", flush=True)
                try:
                    with conn.transaction():
                        conn.execute(body)
                        conn.execute(
                            "INSERT INTO schema_migrations(version, filename, checksum)"
                            "VALUES (%s, %s, %s)",
                            (version, name, checksum),
                        )
                except psycopg.Error as exc:
                    sys.exit(f"FAILED {name}: {exc}\n"
                            "Nothing from this file was applied. Fix it and run again")
                print(" ok")
            print(f"Done. Applied {len(pending)} migrations(s).")
        finally:
            conn.execute("SELECT pg_advisory_unlock(%s)", (LOCK_ID,))

if __name__ == "__main__":
    main()
