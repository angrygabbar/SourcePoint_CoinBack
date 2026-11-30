#!/usr/bin/env bash
set -Eeuo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo_root"
backup="${1:-}"
key_file="${COINBACK_BACKUP_KEY_FILE:-${HOME}/.config/sourcepoint/keys/coinback-backup.key}"
if [[ -z "$backup" || ! -s "$backup" || ! -s "$key_file" ]]; then
  echo "Usage: $0 <encrypted-coinback-schema.dump.enc>" >&2
  echo "The separate backup key must be available at $key_file." >&2
  exit 2
fi
: "${COINBACK_ENV_FILE:=/Users/gaurav/Developer/SourcePoint_CoinBack/.env.production}"
[[ -r "$COINBACK_ENV_FILE" ]] || { echo "CoinBack production configuration is unavailable." >&2; exit 2; }
./scripts/assert_existing_production_stack.sh
printf 'This replaces only schema coinback in database sourcepoint_db using %s.\n' "$backup"
read -r -p 'Type RESTORE COINBACK to continue: ' confirmation
[[ "$confirmation" == 'RESTORE COINBACK' ]] || { echo "Aborted."; exit 1; }

# Take a protected point-in-time backup before replacing any CoinBack tables.
./scripts/create_protected_backup.sh
compose=(docker compose --project-name source-point --env-file "$COINBACK_ENV_FILE" -f "$repo_root/docker-compose.prod.yml")
work="$(mktemp -d "${TMPDIR:-/tmp}/coinback-restore.XXXXXX")"
chmod 700 "$work"
cleanup() { rm -rf "$work"; }
trap cleanup EXIT

"${compose[@]}" stop coinback-scanner coinback-api coinback-frontend
openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass "file:$key_file" -in "$backup" -out "$work/coinback.dump"
docker exec -i sourcepoint_db_dev pg_restore -U dev_user -d sourcepoint_db --clean --if-exists --no-owner --no-privileges - < "$work/coinback.dump"
"${compose[@]}" run --pull never --rm --no-deps coinback-migrate
"${compose[@]}" up --pull never --no-build -d coinback-api coinback-scanner coinback-frontend
./scripts/health-check.sh
