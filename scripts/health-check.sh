#!/usr/bin/env bash
set -Eeuo pipefail
: "${COINBACK_ENV_FILE:=/Users/gaurav/Developer/SourcePoint_CoinBack/.env.production}"
repo_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$repo_root"
compose=(docker compose --project-name source-point --env-file "$COINBACK_ENV_FILE" -f "$repo_root/docker-compose.prod.yml")
"${compose[@]}" ps coinback-api coinback-scanner coinback-frontend
docker exec sourcepoint_app python -c 'import urllib.request; urls=("http://coinback-api:8000/ready", "http://coinback-frontend:3000/coinback/"); [urllib.request.urlopen(u, timeout=10).close() for u in urls]; print("SourcePoint gateway can reach CoinBack API and frontend.")'
python3 ./scripts/production_row_counts.py
