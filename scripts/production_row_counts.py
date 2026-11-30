#!/usr/bin/env python3
"""Print stable row counts for every table in the existing CoinBack schema."""
import subprocess
import sys

container = sys.argv[1] if len(sys.argv) > 1 else "sourcepoint_db_dev"
base = ["docker", "exec", container, "psql", "-XqAt", "-v", "ON_ERROR_STOP=1", "-U", "dev_user", "-d", "sourcepoint_db"]
result = subprocess.run(base + ["-c", "SELECT tablename FROM pg_tables WHERE schemaname = 'coinback' ORDER BY tablename"], check=True, text=True, capture_output=True)
tables = [line for line in result.stdout.splitlines() if line]
if not tables:
    raise SystemExit("CoinBack schema has no tables; refusing to record an empty baseline.")
for table in tables:
    quoted = table.replace('"', '""')
    count = subprocess.run(base + ["-c", f'SELECT count(*) FROM "coinback"."{quoted}"'], check=True, text=True, capture_output=True).stdout.strip()
    if not count.isdecimal():
        raise SystemExit(f"Could not read a row count for CoinBack table {table}.")
    print(f"{table}|{count}")
