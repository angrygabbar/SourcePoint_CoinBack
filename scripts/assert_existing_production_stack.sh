#!/usr/bin/env bash
set -Eeuo pipefail

: "${COINBACK_ENV_FILE:=/Users/gaurav/Developer/SourcePoint_CoinBack/.env.production}"
if [[ ! -r "$COINBACK_ENV_FILE" ]]; then
  echo "CoinBack production configuration is unavailable." >&2
  exit 2
fi

for container in sourcepoint_app sourcepoint_db_dev sourcepoint_coinback_api sourcepoint_coinback_frontend sourcepoint_coinback_scanner; do
  if ! docker inspect "$container" >/dev/null 2>&1; then
    echo "Expected production container is missing: $container" >&2
    exit 1
  fi
  state="$(docker inspect -f '{{.State.Status}}|{{if .State.Health}}{{.State.Health.Status}}{{else}}unconfigured{{end}}' "$container")"
  if [[ "$container" == sourcepoint_coinback_scanner ]]; then
    [[ "${state%%|*}" == "running" ]] || { echo "$container is not running (state: $state)." >&2; exit 1; }
    docker exec "$container" python -c 'import pathlib,sys; sys.exit(0 if b"app.scheduler" in pathlib.Path("/proc/1/cmdline").read_bytes() else 1)' || {
      echo "The existing CoinBack scanner process is not running; refusing deployment." >&2
      exit 1
    }
  else
    [[ "$state" == "running|healthy" ]] || { echo "$container is not healthy (state: $state)." >&2; exit 1; }
  fi
done

[[ "$(docker inspect -f '{{.Config.Image}}' sourcepoint_db_dev)" == "postgres:15" ]] || {
  echo "The existing SourcePoint database image is not postgres:15; refusing deployment." >&2
  exit 1
}
docker inspect sourcepoint_db_dev | python3 -c '
import json, sys
c=json.load(sys.stdin)[0]
mounts={(m.get("Name"),m.get("Destination")) for m in c.get("Mounts",[])}
if ("source-point_postgres_data_dev","/var/lib/postgresql/data") not in mounts:
    raise SystemExit("The shared SourcePoint PostgreSQL data volume mapping has changed.")
networks=c.get("NetworkSettings",{}).get("Networks",{})
if "source-point_default" not in networks:
    raise SystemExit("The shared SourcePoint database network is missing.")
'
for item in "sourcepoint_coinback_api:coinback-api" "sourcepoint_coinback_frontend:coinback-frontend" "sourcepoint_coinback_scanner:coinback-scanner"; do
  container="${item%%:*}"; alias="${item#*:}"
  docker inspect "$container" | EXPECTED_ALIAS="$alias" python3 -c '
import json, os, sys
c=json.load(sys.stdin)[0]
expected=os.environ["EXPECTED_ALIAS"]
network=c.get("NetworkSettings",{}).get("Networks",{}).get("source-point_default",{})
if not network or expected not in network.get("Aliases",[]):
    raise SystemExit(f"Required gateway network alias is missing: {expected}")
'
done

docker exec sourcepoint_db_dev psql -XqAt -v ON_ERROR_STOP=1 -U dev_user -d sourcepoint_db -c "SELECT 1 FROM pg_namespace WHERE nspname='coinback'" | grep -qx 1
./scripts/production_schema_version.sh >/dev/null
echo "Existing CoinBack services, shared PostgreSQL volume, schema, and gateway network are verified."
