# SourcePoint CoinBack Finder

CoinBack Finder is deployed from this repository as three independent application services: the API, the scheduled scanner, and the Next.js frontend. Each service can be started, stopped, restarted, or deployed independently through GitHub Actions. The scanner and API use the same backend image; the frontend has its own image.

## Existing SourcePoint integration

SourcePoint remains the identity and gateway layer. Its admin navigation opens the module at `/coinback/`; it proxies API calls through `/coinback-api/`. The module does not expose host ports. Its frontend and API keep the service DNS names `coinback-frontend` and `coinback-api` on the existing `source-point_default` Docker network, so the gateway continues to use its current upstream configuration and shared SSO secret.

Production uses the existing `sourcepoint_db_dev` PostgreSQL 15 container and the existing `source-point_postgres_data_dev` volume. CoinBack tables remain in the dedicated `coinback` schema of database `sourcepoint_db`. No new database is created and no CoinBack records are copied or deleted as part of this setup. The deployment records row counts before applying migrations, creates and verifies an encrypted schema backup, then confirms every pre-existing table retained at least its prior row count.

## Repository structure

- `backend/`: FastAPI API and scanner runtime.
- `database/migrations/`: Alembic migrations for the `coinback` schema.
- `frontend/`: Next.js admin interface built at `/coinback`.
- `docker-compose.prod.yml`: application-only production stack on SourcePoint's external Docker network. It deliberately does not define PostgreSQL.
- `.github/workflows/`: independent image publish, production deployment, operations, and backup pipelines.
- `scripts/`: image staging, encrypted backups, production health, and data-preservation checks.

## Build and release

Push to `main` publishes ARM64 images to GHCR with both `latest` and `sha-<commit>` tags. CI builds the API and frontend images. To release a specific commit, open the `Deploy CoinBack to production` workflow and pass its published `sha-...` image tag. Production runs on the dedicated Mac mini runner label `coinback-deploy`.

The production deployment stages public GHCR images, verifies the currently running gateway, database volume, SSO alignment, and current row counts, then creates a protected backup. It runs Alembic against the existing `coinback` schema and replaces only the API, scanner, and frontend containers. It checks service health, gateway reachability, row counts, database container identity, and the unchanged persistent volume before recording the image references.

The `CoinBack production operations` workflow can inspect or start, stop, and restart the API, frontend, scanner, or all three. It never operates on the SourcePoint database. `Back up CoinBack production data` creates an encrypted schema-only archive and verifies it can be decrypted and read by PostgreSQL's archive indexer.

## Production configuration

The Mac mini keeps its private configuration at `/Users/gaurav/Developer/SourcePoint_CoinBack/.env.production` with mode `0600`. During initial setup, the database URL and `COINBACK_SSO_SECRET` are copied from the running service, then only CoinBack-specific settings are kept. The SSO value must continue to match SourcePoint's gateway setting. Do not commit that file or add its contents to GitHub Actions logs.

Optional provider and notification settings are in `.env.example`. Product-page fetching stays disabled unless both `PRODUCT_PAGE_FETCH_ENABLED` and `PRODUCT_PAGE_PERMISSION_CONFIRMED` are true. Configure those values only after confirming the source permits automated access.

## Encrypted data backups

A successful deployment creates a schema-only PostgreSQL custom-format archive under `~/.config/sourcepoint/backups/coinback/`. The encryption key is stored separately at `~/.config/sourcepoint/keys/coinback-backup.key`. The backup folder, key directory, archive, and manifest are restricted to the deployment account. Back up the key separately to the operator's secure key store: an encrypted archive cannot be restored without it. The deployment verifies the archive by decrypting it to a temporary directory and checking its PostgreSQL archive index before changing services.

To inspect the current production deployment, run `scripts/health-check.sh` on the Mac mini from this checkout. For restoration, stop the CoinBack services, decrypt the selected archive with the separate key, and restore only the `coinback` schema into `sourcepoint_db`; never restore over the entire shared SourcePoint database. Validate the restored row counts before restarting the API and scanner.
