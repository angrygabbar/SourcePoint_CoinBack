#!/usr/bin/env bash
set -Eeuo pipefail

container="${COINBACK_DB_CONTAINER:-sourcepoint_db_dev}"
backup_root="${COINBACK_BACKUP_ROOT:-${HOME}/.config/sourcepoint/backups/coinback}"
key_dir="${COINBACK_BACKUP_KEY_DIR:-${HOME}/.config/sourcepoint/keys}"
key_file="$key_dir/coinback-backup.key"
timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
destination="$backup_root/coinback-$timestamp"
work=""
complete=0

mkdir -p "$backup_root" "$key_dir"
chmod 700 "$backup_root" "$key_dir"
if [[ -e "$destination" ]]; then echo "Backup destination already exists; refusing to overwrite it." >&2; exit 1; fi
if [[ ! -s "$key_file" ]]; then
  temporary_key="$key_file.tmp.$$"
  openssl rand -base64 48 > "$temporary_key"
  chmod 600 "$temporary_key"
  mv "$temporary_key" "$key_file"
fi
chmod 600 "$key_file"
work="$(mktemp -d "$backup_root/.coinback-work.XXXXXX")"
chmod 700 "$work"
mkdir -m 700 "$destination"
cleanup() {
  [[ -z "$work" || ! -d "$work" ]] || rm -rf "$work"
  [[ "$complete" == 1 || ! -d "$destination" ]] || rm -rf "$destination"
}
trap cleanup EXIT

docker exec "$container" pg_dump -U dev_user -d sourcepoint_db --schema=coinback -Fc -Z 6 --no-owner --no-privileges > "$work/coinback.dump"
test -s "$work/coinback.dump"
openssl enc -aes-256-cbc -salt -pbkdf2 -iter 200000 -pass "file:$key_file" -in "$work/coinback.dump" -out "$destination/coinback-schema.dump.enc"
openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass "file:$key_file" -in "$destination/coinback-schema.dump.enc" -out "$work/coinback.verify.dump"
docker exec -i "$container" pg_restore --list < "$work/coinback.verify.dump" > "$work/archive.list"
grep -q 'SCHEMA - coinback' "$work/archive.list"
sha="$(shasum -a 256 "$work/coinback.dump" | awk '{print $1}')"
size="$(stat -f '%z' "$destination/coinback-schema.dump.enc")"
image="$(docker inspect -f '{{.Config.Image}}' sourcepoint_coinback_api)"
cat > "$destination/manifest.json" <<EOF
{
  "created_at_utc": "$timestamp",
  "database_container": "$container",
  "database": "sourcepoint_db",
  "schema": "coinback",
  "archive_sha256": "$sha",
  "encrypted_bytes": $size,
  "application_image": "$image",
  "encryption": "openssl aes-256-cbc with PBKDF2 and 200000 iterations",
  "archive_index_verified": true,
  "key_file": "$key_file"
}
EOF
chmod 600 "$destination/coinback-schema.dump.enc" "$destination/manifest.json"
test -s "$destination/coinback-schema.dump.enc"
complete=1
echo "Encrypted CoinBack schema backup verified at $destination"
