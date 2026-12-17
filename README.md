# Company Management Bench

A self-contained Frappe project where **this repository IS the bench**: the Docker
Compose configs, the apps and the sites all live inside `frappe-bench/`.

| Component  | Version                                   |
| ---------- | ----------------------------------------- |
| Frappe     | v16 (`version-16` branch)                 |
| ERPNext    | v16 (`version-16` branch)                 |
| Database   | MariaDB **11.8** (official v16 requirement) |
| Redis      | 6.2 (cache + queue)                       |
| Runtime    | Python 3.14 / Node 24 (inside the images) |
| Editor     | Zed (`.zed/`) + VS Code (`.vscode/`) configs included |

Everything that belongs to the project lives in this one folder; generated runtime
data (`env/`, `logs/`, `sites/<site>/`, `node_modules/`) is gitignored, while the
shared site config, compose files, scripts and your custom apps are committed.

## Repository layout

```
frappe-bench/
├── docker-compose.dev.yml      # dev stack: db + redis + bench dev container
├── docker-compose.prod.yml     # prod stack: configurator/backend/websocket/frontend/queues
├── .env.example                # copy to .env (versions, passwords, ports)
├── docker/
│   └── Dockerfile              # builds the production image with HRMS and apps/
├── scripts/
│   └── bootstrap-dev.sh        # one-time bench init inside the dev container
├── Makefile                    # make dev / bootstrap / new-site / up / backup ...
├── sites/
│   └── common_site_config.json # committed: points the bench at db + redis services
├── apps/                       # frappe + erpnext + hrms fetched by bootstrap (ignored);
│                               # project-owned apps are committed here
├── backups/                    # output of `make backup`
├── .zed/                       # Zed settings + tasks
├── .vscode/                    # VS Code settings, extensions, debug, tasks
├── .editorconfig
├── .gitignore
└── .dockerignore
```

## Prerequisites

- Docker Engine 24+ with the Compose v2 plugin (`docker compose version`)
- make
- ~4 GB free RAM for the dev stack and ~10 min for the first bootstrap

## Quick start (development)

```bash
cp .env.example .env      # adjust ports/passwords if you like
make bootstrap            # start db+redis+bench container, fetch apps, register custom apps
make new-site SITE=dev.localhost   # creates the site and installs erpnext + hrms
make start                # runs `bench start` (foreground, Ctrl-C to stop)
```

Open <http://localhost:8000> and log in with `Administrator` / the
`ADMIN_PASSWORD` (default `admin`).

What `make bootstrap` does (idempotent — re-running skips finished steps):

1. `docker compose -f docker-compose.dev.yml up -d --wait`
2. `bash scripts/bootstrap-dev.sh` **inside** the container:
   - `bench init --frappe-branch version-16` into the mounted repo root
   - `bench set-config` for `db_host=db`, redis URLs, socketio port
   - `bench get-app erpnext --branch version-16` and `bench get-app hrms --branch version-16`
   - install and register the repository's `arabic_translations` and `better_theme` apps
   - rewrites the `Procfile` web line to `bench serve --port 8000 --host 0.0.0.0`
     so the published port is reachable from your machine

### Day-to-day dev commands

| Command                          | What it does                                   |
| -------------------------------- | ---------------------------------------------- |
| `make dev`                       | start the dev stack                            |
| `make dev-shell`                 | bash inside the bench container                |
| `make update-apps`               | back up sites, update apps on current branches, migrate and rebuild |
| `make start`                     | `bench start` in the foreground                |
| `make new-site SITE=x.localhost` | create a site + install erpnext and hrms + `bench use` |
| `make install-app SITE=x APP=y`  | install an app on a site                       |
| `make console SITE=x.localhost`  | frappe console (`bench --site x console`)      |
| `make new-app APP=myapp`         | scaffold `apps/myapp` (interactive prompts)    |
| `make dev-logs` / `make dev-ps`  | follow logs / status                           |
| `make dev-down`                  | stop the stack (data kept in volumes)          |

`make update-apps` updates Frappe, ERPNext and HRMS on the configured
`version-N` branches (`FRAPPE_VERSION` and `ERPNEXT_VERSION`). It refuses to
run if an app is checked out on a different branch, then backs up sites,
updates requirements, runs migrations and rebuilds assets. It does not pass
Bench's `--force` option. Commit or stash local changes in app repositories
before running it.

In Zed, the `.zed/tasks.json` tasks cover most of these (`task: dev: ...` in the
command palette); in VS Code the same commands are in `.vscode/tasks.json`.

### Working inside the dev container

Run all bench commands in `make dev-shell` (or from Zed/VS Code terminals):
`bench start`, `bench migrate`, `bench build`, `bench new-site`, `bench clear-cache`,
`bench execute ...`. Your edits in `apps/` and `sites/` are live-mounted — hot
reload is on for Python (werkzeug reloader) and JS/CSS (`bench watch` on port 6787).

After creating a custom site you usually want developer mode (to edit DocTypes
from the UI):

```bash
make dev-shell
bench --site dev.localhost set-config developer_mode 1
```

Git identity is needed once inside the container before `bench new-app`:

```bash
git config --global user.name  "Your Name"
git config --global user.email "you@example.com"
```

## Adding your own app

```bash
make new-app APP=myapp        # scaffolds apps/myapp (committed by git)
```

During development: `bench --site dev.localhost install-app myapp`,
then restart `bench start`. When it is ready for production:

```bash
# 1. build the configured production image (includes HRMS and copies ./apps):
make image
# 2. recreate the prod containers:
make down && make up
# 3. install another app on the prod site:
make install-app-prod SITE=erp.example.com APP=myapp
```

If assets look stale after adding an app to an existing prod site, rebuild them
inside the running container:

```bash
docker compose -f docker-compose.prod.yml exec backend bench build
```

## Production

The prod stack follows the official `frappe_docker` compose pattern:

| Service       | Role                                              |
| ------------- | ------------------------------------------------- |
| `db`          | MariaDB 11.8 with healthcheck, `--innodb-snapshot-isolation=OFF` |
| `redis-cache` / `redis-queue` | Redis 6.2 (queue has a data volume) |
| `configurator`| one-shot: writes `sites/common_site_config.json`  |
| `backend`     | gunicorn (HTTP API)                               |
| `websocket`   | node `socketio.js` (realtime)                     |
| `frontend`    | nginx (baked into the app image) — public entry   |
| `queue-short` / `queue-long` | background workers                 |
| `scheduler`   | scheduled jobs                                    |

Sites are created **manually** (by design):

```bash
cp .env.example .env
make image
make up
make new-site-prod SITE=erp.example.com ADMIN_PASSWORD=secret # installs erpnext + hrms
# then visit http://localhost:8080 (or set HTTP_PUBLISH_PORT in .env)
```

Behind a real reverse proxy (TLS terminates there) the defaults already trust
`X-Forwarded-For`; tune with `FRAPPE_SITE_NAME_HEADER`, `UPSTREAM_REAL_IP_*`,
`PROXY_READ_TIMEOUT`, `CLIENT_MAX_BODY_SIZE` in `.env`.

Useful prod commands: `make ps`, `make logs`, `make pull`, `make down`,
`make backup SITE=erp.example.com` (db + files, copied into `./backups/`),
`make nuke` (**destroys all prod + dev data volumes — careful**).

## Ports overview (defaults, all in `.env`)

| Port | Used by                          |
| ---- | -------------------------------- |
| 8000 | dev web (`bench serve`)          |
| 9000 | dev socketio                     |
| 6787 | dev asset watcher / livereload   |
| 5678 | debugpy (see `.vscode/launch.json`) |
| 3307 | dev MariaDB (from your machine)  |
| 8080 | prod nginx (`HTTP_PUBLISH_PORT`) |

## Debugging in VS Code

1. `make dev` then `make dev-shell`
2. inside the container:
   `env/bin/python -m debugpy --listen 0.0.0.0:5678 env/bin/bench serve --port 8000 --host 0.0.0.0 --noreload`
3. on the host run the launch config **"Attach to dev container (debugpy :5678)"**

Zed: use its Python debugger (DAP) against the same `5678` port; tasks and
project settings are already in `.zed/`.

## Troubleshooting

- **Permission mismatches on the bind mount.** The dev container runs as user
  `frappe` (uid/gid 1000). If your Linux user is not uid 1000, files created in
  the container appear owned by uid 1000 on the host: fix with
  `sudo chown -R "$(id -u):$(id -g)" .` (macOS/Windows Docker Desktop are unaffected).
- **Site not reachable via `http://<site>:8000`.** Multi-site dev resolves sites
  by hostname; add `127.0.0.1 dev.localhost` to your hosts file, or just use
  `http://localhost:8000` (it maps to the site set by `bench use` / `currentsite.txt`).
- **Port already in use.** Change `DEV_WEB_PORT`, `HTTP_PUBLISH_PORT`, etc. in `.env`.
- **Fresh clone of this repo.** Run `cp .env.example .env && make bootstrap` —
  bench runtime files (`env/`, `Procfile`, apps) are generated, only configs are committed.
- **MariaDB refuses connections on first start.** Wait for the healthcheck to
  pass (`make dev` already waits); check `docker compose -f docker-compose.dev.yml logs db`.
- **Switching Frappe/ERPNext branches.** Update `FRAPPE_VERSION` / `ERPNEXT_VERSION`
  in `.env`, then inside `make dev-shell`: `bench switch-to-branch <branch>` and
  `bench update --requirements` — or delete `apps/` and re-run `make bootstrap`.
