# Backend deployment

## Status

Production container, proxy, backup, and restore configuration is included in `deploy/`. It was syntax-validated with `docker compose config`, but it was not started in this workspace because the Docker daemon was unavailable.

## Files

- `deploy/Dockerfile`: builds the API image from `server/`.
- `deploy/docker-compose.prod.yml`: PostgreSQL 18, API, and HTTPS reverse proxy.
- `deploy/nginx.conf`: redirects HTTP to HTTPS and caps request bodies at 12 MB.
- `deploy/.env.production.example`: production environment template.
- `deploy/entrypoint.sh`: applies Alembic migrations before starting the API.
- `deploy/backup.sh` and `deploy/restore.sh`: PostgreSQL dump and restore helpers.

## First deployment

1. Copy the environment template:

   ```powershell
   Copy-Item deploy\.env.production.example deploy\.env.production
   ```

2. Replace `CHANGE_ME` values, set the production host, and verify `DATABASE_URL` points to the `postgres` service.

3. Place the TLS certificate and key at:

   - `deploy/certs/fullchain.pem`
   - `deploy/certs/privkey.pem`

4. Start the stack:

   ```powershell
   docker compose --env-file deploy\.env.production -f deploy\docker-compose.prod.yml up -d --build
   ```

5. Verify health:

   ```powershell
   curl "$env:PRODUCTION_API_URL/api/v1/health"
   ```

The API container runs `alembic upgrade head` on every start before Uvicorn accepts traffic.

## Logs and health

- Uvicorn writes structured application logs to stdout.
- Nginx writes access and error logs to `deploy/logs/nginx/`.
- Docker health checks PostgreSQL with `pg_isready`.
- External monitoring can poll `/api/v1/health` through HTTPS.

Restrict docs and health exposure at the proxy if they should not be public.

## Backups

Create a backup:

```powershell
wsl bash deploy/backup.sh
```

Restore a backup:

```powershell
wsl bash deploy/restore.sh deploy/backups/paraphrase_me-YYYYMMDDTHHMMSSZ.dump
```

Backups are written to `deploy/backups/`, which is ignored by Git. Store copies off-host and test restores on a schedule.

## Updates

1. Take a backup.
2. Pull or build the new image.
3. Run `docker compose ... up -d --build`.
4. Check health and application logs.
5. If a migration fails, restore from the backup before retrying.

## Security notes

- Terminate TLS at Nginx or another trusted proxy.
- Keep `deploy/.env.production`, certificates, keystores, and backups out of Git.
- Add rate limiting at the proxy or gateway before exposing registration, login, and provider-backed endpoints publicly.
- Keep `client_max_body_size` at or just above `DOCUMENT_MAX_BYTES`.
