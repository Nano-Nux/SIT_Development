# SIT local backup and restore guide

Use this guide to restore staging backups into local PostgreSQL and SeaweedFS, run the development stack, and capture new staging backups. Run command examples from the `SIT_Development` repository root. [Technical handover guide](document.md)

## Script locations

| Task | Command |
| --- | --- |
| Restore the downloaded data locally | `./backups/restore-local.sh` |
| Start or stop local development in Bash | `./dev-scripts/start-dev.sh` or `./dev-scripts/stop-dev.sh` |
| Start or stop local development in PowerShell | `.\dev-scripts\start-dev.ps1` or `.\dev-scripts\stop-dev.ps1` |
| Deploy or stop staging on the VPS | `./staging-scripts/deploy-staging.sh` or `./staging-scripts/stop-staging.sh` |

## Before running restore-local.sh

1. **Check your local tools and Docker access.** Use an Ubuntu terminal with Bash, Node.js, Python 3, and the commands listed below. Use a local Docker socket and the Compose plugin with support for `up --wait`. Run the Docker checks as the same user who will run the scripts. The local launcher and restore were tested with Node.js 26.13.1, npm 11.20.0, and Docker Compose 5.8.1.

   ```bash
   command -v bash docker node python3 tar sha256sum flock ss realpath
   docker context inspect --format '{{.Endpoints.docker.Host}}'
   docker info --format '{{.ServerVersion}}'
   docker compose version
   ```

   The Docker endpoint should start with `unix://`. If the socket check returns `permission denied` after your account joined the `docker` group, start a fresh Ubuntu login session and check again. Docker needs registry access the first time it downloads an image. The restore uses the PostgreSQL tools inside the container. If the scripts lost their executable permissions during transfer, run `chmod +x backups/restore-local.sh dev-scripts/start-dev.sh`.

2. **Have the dump, both file archives, and their checksums available.** Check them using [Check the backup files](#check-the-backup-files). Keep `backups/rewrite-local-media.sql` with the restore script. Allow enough disk space for the compressed backups, extracted media, and Docker images and volumes.
3. **Prepare the private Docker settings file.** If the file already exists, keep its password and volume settings. On a new device, run this once with `openssl` installed. It creates the file only when needed.

   ```bash
   (
     set -eu
     umask 077
     settings="${SIT_POSTGRES_ENV_FILE:-$HOME/.local/share/sit-development/postgres/local.env}"
     mkdir -p "$(dirname "$settings")"
     if [ ! -s "$settings" ]; then
       password=$(openssl rand -hex 24)
       printf 'SIT_POSTGRES_PASSWORD=%s\n' "$password" > "$settings"
     fi
     grep -q '^SIT_POSTGRES_PASSWORD=.' "$settings"
   )
   ```

4. **Stop the local apps and check the target.** Stop the development launcher with Ctrl+C if it is running. If another PostgreSQL instance uses port `55432`, stop it before restoring. PostgreSQL for this Compose project can already be running, provided `sit_local` has zero public tables. The restore starts PostgreSQL when needed and prepares SeaweedFS storage while SeaweedFS is stopped.

## Before running start-dev.sh

1. **Finish the restore.** Wait for `restore-local.sh` to print `100%`. If the local database was reset, restore it again before launching the stack.
2. **Configure both apps.** Set the values in [Point the app at the restored services](#point-the-app-at-the-restored-services). The backend's active `DATABASE_URL` must use `127.0.0.1:55432/sit_local` with the same password as the private Docker settings file. Configure the local S3 and filer endpoints and point the frontend at the local API. The environment section also covers creating the files on a new checkout.
3. **Install dependencies and generate Prisma.** Make sure `npm` and `curl` are available. Run these on a fresh checkout or when the dependency lockfiles or Prisma schema change.

   ```bash
   command -v npm curl
   (cd university_backend && npm ci && npx prisma generate)
   (cd university_frontend && npm ci)
   ```

4. **Keep the development ports available.** The stack uses `3000` for the frontend, `5000` for the backend, `55432` for PostgreSQL, `8333`, `8888`, and `9333` for SeaweedFS, and `9000` for Prometheus. Existing containers from the same Compose project can be reused. Stop older stacks that occupy those ports.

## First time restore order

Once the [restore prerequisites](#before-running-restore-localsh) are ready, load the staging archives supplied in this checkout:

```bash
./backups/restore-local.sh
```

The restore script checks that the local database is empty, preserves any existing SeaweedFS volume, imports the downloaded data, and updates saved media URLs. After the import, complete the [launcher prerequisites](#before-running-start-devsh), then run `./dev-scripts/start-dev.sh`.

For a manual restore, use this order:

1. Check that your terminal can run `docker info`.
2. Follow [Restore PostgreSQL](#restore-postgresql). Its first command starts **only PostgreSQL**. If you already ran `./dev-scripts/start-dev.sh` and it reported a missing schema, PostgreSQL may already be running. You can run the PostgreSQL start command again and then import the dump.
3. Follow [Restore SeaweedFS and local uploads](#restore-seaweedfs-and-local-uploads). SeaweedFS stays **stopped** while its archive is copied into the Docker volume.
4. Check the local environment settings and run the media URL update in [Point the app at the restored services](#point-the-app-at-the-restored-services). This step needs only PostgreSQL running.
5. Run `./dev-scripts/start-dev.sh` to bring up the whole stack.

## What start-dev.sh launches

| Service | Started by `bash dev-scripts/start-dev.sh` | Default local address |
| --- | --- | --- |
| Next.js frontend | Yes | `http://localhost:3000` |
| NestJS backend | Yes | `http://localhost:5000/api` |
| SeaweedFS | Yes, with the combined staging-compatible layout | S3 `127.0.0.1:8333`, filer `127.0.0.1:8888`, master `127.0.0.1:9333` |
| Prometheus | Yes, with SeaweedFS and both app metrics configured | `http://127.0.0.1:9000` |
| PostgreSQL | Yes, using `postgres-compose.yml` | `127.0.0.1:55432` |

The launcher starts PostgreSQL first and checks for the SIT schema before starting SeaweedFS, Prometheus, and the apps. The legacy split stack in `seaweedfs-compose.yml` uses the same ports. Stop it before using this launcher. Ctrl+C stops the Node.js apps and leaves the Docker services available. `./dev-scripts/stop-dev.sh` stops the full development stack.

## Check the backup files

The current files are under `backups/database/` and `backups/files_data/`. Keep both archives and the database dump in restricted storage. They may contain admissions records and applicant documents. `backups/.gitignore` excludes backup data and partial runs while keeping the restore script available in Git.

```bash
(cd backups/database && sha256sum -c aiven-defaultdb-20261201-110539.dump.sha256)
(cd backups/files_data && sha256sum -c seaweedfs-20261201-120443.tar.gz.sha256)
tar -tzf backups/files_data/local-uploads-20261201-120443.tar.gz >/dev/null
```

The two checksum commands should print `OK`. The archive listing check finishes silently when the local uploads archive is readable.

## Restore PostgreSQL

For a manual restore, prepare the private Docker settings file first. Then start PostgreSQL 18.6 at `127.0.0.1:55432` and create `sit_local` if needed. The next command imports the dump.

```bash
docker compose --env-file "$HOME/.local/share/sit-development/postgres/local.env" \
  -f postgres-compose.yml up -d --wait
```

Restore only into an empty database. If the guard reports existing public tables, keep that database and restore into a separate empty database or volume for testing.

```bash
(
  set -eu
  state="$HOME/.local/share/sit-development/postgres"
  pg=(docker compose --env-file "$state/local.env" -f postgres-compose.yml)
  count=$("${pg[@]}" exec -T postgres psql -XAt -v ON_ERROR_STOP=1 \
    -U sit_local -d sit_local \
    -c "SELECT count(*) FROM pg_tables WHERE schemaname='public';")
  if [ "$count" != 0 ]; then
    printf 'Restore skipped because sit_local already contains public tables.\n' >&2
    exit 1
  fi
  "${pg[@]}" exec -T postgres pg_restore -U sit_local -d sit_local \
    --no-owner --no-privileges --single-transaction --exit-on-error \
    < backups/database/aiven-defaultdb-20261201-110539.dump
  "${pg[@]}" exec -T postgres psql -XAt -v ON_ERROR_STOP=1 \
    -U sit_local -d sit_local \
    -c "SELECT count(*) FROM pg_tables WHERE schemaname='public';"
)
```

The supplied dump restores **28 public tables**. It already contains the schema and records. Skip the Prisma seed, which replaces editable CMS content.

## Restore SeaweedFS and local uploads

The staging archive includes the volume data and indexes, `filerldb2` metadata, and the staging master's `m9333` state. A new local master address could not elect a leader with the staging state during testing. Import the filer and volume data into a **new** volume, and let the local master create fresh state. The original archive retains the staging state. SeaweedFS **4.55** successfully read this snapshot in the isolated test.

If an earlier launch already created a SeaweedFS volume and you still need to import the backup, choose a fresh volume. Set `SIT_SEAWEEDFS_VOLUME=sit-restored-seaweedfs-data-v2` in `$HOME/.local/share/sit-development/postgres/local.env`, then run the block below. It stops the previous Compose SeaweedFS container and preserves its volume. The launcher will use the new volume. If you already imported the backup, reuse its volume and continue to the local uploads step.

```bash
(
  set -euo pipefail
  state="$HOME/.local/share/sit-development/postgres"
  storage=(docker compose --env-file "$state/local.env"
    -f postgres-compose.yml -f compose.dev.yml)
  volume=$("${storage[@]}" config --format json | node -p \
    'JSON.parse(require("node:fs").readFileSync(0, "utf8")).volumes.seaweedfs_data.name')
  archive=backups/files_data/seaweedfs-20261201-120443.tar.gz
  if docker volume inspect "$volume" >/dev/null 2>&1; then
    printf 'Restore skipped because %s already exists.\n' "$volume" >&2
    exit 1
  fi
  if [ -n "$("${storage[@]}" ps -q seaweedfs)" ]; then
    "${storage[@]}" stop seaweedfs
  fi
  "${storage[@]}" create seaweedfs
  docker run --rm -i --mount "type=volume,src=$volume,dst=/data" alpine:3 \
    sh -ec 'tar -xzf - -C /data; test -d /data/filerldb2
      if [ -d /data/m9333 ]; then
        previous_master=$(mktemp -d /data/previous-master-XXXXXX)
        mv /data/m9333 "$previous_master/"
      fi' < "$archive"
)
```

The restore creates the Compose container and fills its volume before starting it. If you already restored this snapshot into the named volume using the earlier standalone instructions, reuse that volume and its existing master state. Stop the previous standalone container before starting the Compose copy.

Copy the disk-fallback uploads into the backend directory. The GNU tar flag keeps files already present in the checkout. For this snapshot, the nine files present in both places were byte-for-byte identical. One additional upload comes from the archive.

```bash
tar -xzf backups/files_data/local-uploads-20261201-120443.tar.gz \
  --skip-old-files -C university_backend
```

## Point the app at the restored services

If `university_backend/.env` is missing, create it from `university_backend/.env.example`. Set exactly one active `DATABASE_URL` and point it at the restored database. Replace `LOCAL_PASSWORD` below with the value of `SIT_POSTGRES_PASSWORD` in the private Docker settings file. The backend synchronizes the configured primary admin at startup. Set a development `JWT_SECRET`, `ADMIN_EMAIL`, and `ADMIN_PASSWORD`, and leave `RESEND_API_KEY` empty to use mock email. Keep the environment files private.

```dotenv
DATABASE_URL=postgresql://sit_local:LOCAL_PASSWORD@127.0.0.1:55432/sit_local?schema=public
PORT=5000
S3_ENDPOINT=http://127.0.0.1:8333
FILER_ENDPOINT=http://127.0.0.1:8888
S3_BUCKET=university-media
S3_PUBLIC_URL=http://localhost:5000/uploads
BACKEND_PUBLIC_URL=http://localhost:5000
RESEND_API_KEY=
```

Create `university_frontend/.env` if needed. Comment out any previous `NEXT_PUBLIC_API_URL` and set this active value. If a local override such as `.env.local` also sets the variable, update that value too.

```dotenv
NEXT_PUBLIC_API_URL=http://127.0.0.1:5000/api
```

These settings determine URLs for new uploads. The database dump also contains URLs pointing to staging, the university domain, and direct local S3. `restore-local.sh` updates those references automatically. If you imported the dump manually, run the following against **the local Docker database only**. It rewrites known media URL prefixes in text and text arrays, including gallery arrays and attachment URLs inside text data. Relative URLs and unrelated links are preserved.

```bash
docker compose --env-file "$HOME/.local/share/sit-development/postgres/local.env" \
  -f postgres-compose.yml exec -T postgres psql -X -v ON_ERROR_STOP=1 \
  -U sit_local -d sit_local < backups/rewrite-local-media.sql
```

## Launch and check the restored stack

After the restore and app setup are complete, run the launcher from the repository root.

```bash
./dev-scripts/start-dev.sh
```

The launcher prints the frontend URL, `http://localhost:3000`, when Next.js starts. Once it reports `Development stack ready`, open that URL and test the homepage video, a faculty photo, a news gallery, and an admissions PDF. The audit below lists gaps in this particular backup. To check the services directly, run the following commands in a second terminal from the repository root.

```bash
curl -fsS http://127.0.0.1:3000/ >/dev/null
curl -fsS http://127.0.0.1:5000/api/departments >/dev/null
curl -fsS http://127.0.0.1:9333/cluster/status
curl -fsS http://127.0.0.1:8333/university-media >/dev/null
curl -fsS http://127.0.0.1:9000/-/ready
docker compose --env-file "$HOME/.local/share/sit-development/postgres/local.env" \
  -f postgres-compose.yml -f compose.dev.yml ps
```

Press Ctrl+C in the launcher terminal to stop both apps. To stop the tracked apps and all three Docker services while retaining their data volumes, run this from any terminal with Docker access:

```bash
./dev-scripts/stop-dev.sh
```

If the apps were started by an earlier launcher that did not record its process, press Ctrl+C in the original terminal first.

## Run the development stack on Windows

Use PowerShell with Docker Desktop running Linux containers. Install Node.js and npm on Windows, then check Docker and the command-line tools from PowerShell. [Docker Desktop WSL 2 setup](https://docs.docker.com/desktop/features/wsl/)

```powershell
Get-Command docker, node, npm.cmd, curl.exe
docker info --format '{{.OSType}}'
docker compose version
```

The Docker server should report `linux`. For the first restore, enable Docker Desktop integration for your Ubuntu WSL distribution. In Ubuntu WSL, open the same checkout and set `SIT_POSTGRES_ENV_FILE` to the Windows user's settings file before following the [restore prerequisites](#before-running-restore-localsh) and running `./backups/restore-local.sh`. Replace `YourName` with the Windows profile folder name.

```bash
export SIT_POSTGRES_ENV_FILE="$(wslpath 'C:\Users\YourName\.local\share\sit-development\postgres\local.env')"
```

The PowerShell scripts read that same settings file from the Windows home directory. In PowerShell, configure the app environment files as described above and install the Windows dependencies. Run these from the project root.

```powershell
Push-Location .\university_backend
try {
    npm.cmd ci
    if ($LASTEXITCODE -ne 0) { throw 'Backend dependency install failed.' }
    npx.cmd prisma generate
    if ($LASTEXITCODE -ne 0) { throw 'Prisma client generation failed.' }
} finally {
    Pop-Location
}
Push-Location .\university_frontend
try {
    npm.cmd ci
    if ($LASTEXITCODE -ne 0) { throw 'Frontend dependency install failed.' }
} finally {
    Pop-Location
}
.\dev-scripts\start-dev.ps1
```

The frontend address is `http://localhost:3000`. Ctrl+C in the launch window stops both Node.js apps. To stop the apps and Docker services while preserving volumes, run `.\dev-scripts\stop-dev.ps1` from a second PowerShell terminal. Use one development launcher at a time.

## Deploy and stop staging

Run these from the checked-out project on the staging host. Configure the staging `university_backend/.env` first. The deployment builds both apps, synchronizes the staging schema without automatically accepting data loss, applies the Chinese translation SQL update, and checks that both apps respond on their assigned ports. It supplies the public API and media URLs to the build and runtime without editing the environment files.

```bash
./staging-scripts/deploy-staging.sh "$SIT_STAGING_HOST" \
  "$SIT_FRONTEND_PORT" "$SIT_BACKEND_PORT"
```

Set the three variables to your assigned values before using the command, or run `./staging-scripts/deploy-staging.sh` to use the script's staging defaults. Check `backend_staging.log` and `frontend_staging.log` if a process fails to start. To stop the staging apps, run `./staging-scripts/stop-staging.sh`. It stops the tracked Node.js processes and leaves SeaweedFS running. Use the SeaweedFS maintenance steps below when you need to stop its container for a backup.

## Create fresh backups

### Back up staging

Pause application and upload writes while capturing a matched set. Run the PostgreSQL dump and file archive in the same maintenance window, keep them off the staging host, and retain their checksums. The app can write uploads to disk during storage outages, so include both SeaweedFS and `university_backend/uploads/`.

#### PostgreSQL

Use a compatible `pg_dump` client, PostgreSQL 18 for the current database. Run this on a trusted machine. Set the four source connection variables to the values from the deployment secret store and enter the password when prompted.

```bash
(
  set -eu
  umask 077
  export PGHOST='<database-host>' PGPORT='<database-port>'
  export PGDATABASE='<database-name>' PGUSER='<database-user>'
  export PGSSLMODE=require
  mkdir -p backups/database
  cd backups/database
  dump="sit-postgres-$(date -u +%Y%m%d-%H%M%S).dump"
  pg_dump --password --format=custom --file="$dump.partial"
  pg_restore --list "$dump.partial" >/dev/null
  mv "$dump.partial" "$dump"
  sha256sum "$dump" > "$dump.sha256"
)
```

#### Staging SeaweedFS and local disk

Run this on the staging server from the deployed project directory while writes are paused. It targets the single-container deployment in `seaweedfs-staging.yml`. If your server instead uses `seaweedfs-compose.yml`, back up the master, filer and volume data volumes together after stopping their writers.

```bash
(
  set -eu
  umask 077
  out="$HOME/sit-backups"
  mkdir -p "$out"
  chmod 700 "$out"
  stamp="$(date -u +%Y%m%d-%H%M%S)"
  archive="$out/seaweedfs-$stamp.tar.gz"
  cid="$(docker compose -f seaweedfs-staging.yml ps -q seaweedfs)"
  test -n "$cid"
  volume="$(docker inspect --format \
    '{{range .Mounts}}{{if eq .Destination "/data"}}{{.Name}}{{end}}{{end}}' "$cid")"
  test -n "$volume"
  docker pull alpine:3
  trap 'docker compose -f seaweedfs-staging.yml start seaweedfs' EXIT
  docker compose -f seaweedfs-staging.yml stop -t 60 seaweedfs
  docker run --rm --mount "type=volume,src=$volume,dst=/source,readonly" \
    alpine:3 tar -czf - -C /source . > "$archive.partial"
  docker compose -f seaweedfs-staging.yml start seaweedfs
  trap - EXIT
  tar -tzf "$archive.partial" >/dev/null
  mv "$archive.partial" "$archive"
  tar -czf "$out/local-uploads-$stamp.tar.gz" -C university_backend uploads
  (cd "$out" && sha256sum "seaweedfs-$stamp.tar.gz" \
    "local-uploads-$stamp.tar.gz" > "files-$stamp.sha256")
)
```

Check an existing media file on staging before resuming writes. Transfer the archives and checksums into `backups/files_data/` using SFTP, then run `sha256sum -c` on the downloaded checksum file.

## Results for the supplied backup set

Verified on 3 December 2026 using a temporary PostgreSQL restore and a loopback SeaweedFS process.

| Check | Result |
| --- | --- |
| PostgreSQL archive checksum and clean restore | Passed. Restored 28 public tables. |
| SeaweedFS archive checksum and local uploads archive readability | Passed. |
| Unique uploaded paths referenced in PostgreSQL | 38 unique paths across 44 references. |
| Files present | 31 paths matched, with 21 readable through SeaweedFS S3 and 10 present in the local uploads archive. |
| Missing paths | 7 paths were absent from both archives. |
| Media file sizes | All 27 located `Media` rows matched their recorded byte sizes. The other 6 `Media` rows reference missing paths. |
| Bundled frontend assets | All 49 distinct relative media paths found outside `/uploads/` existed under `university_frontend/public/`. |

The missing paths affect one faculty photo, one news gallery image, four other entries in the media library, and one application attachment reference. Rewriting the URLs fixes where the app looks for files. Recover missing file contents from a different backup or the original upload source.

The archive audit used isolated PostgreSQL and SeaweedFS processes. A later Linux Docker run imported the same backup set, served the restored homepage video, and passed both app readiness checks. The relocated Bash and PowerShell launchers were checked with simulated startup and shutdown from outside the repository. Native Windows and a live staging redeploy still need verification.
