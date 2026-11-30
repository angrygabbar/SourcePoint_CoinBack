#!/usr/bin/env bash
set -Eeuo pipefail
container="${COINBACK_DB_CONTAINER:-sourcepoint_db_dev}"
docker exec "$container" psql -XqAt -v ON_ERROR_STOP=1 -U dev_user -d sourcepoint_db -c "SELECT version_num FROM coinback.alembic_version"
