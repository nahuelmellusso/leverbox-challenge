# Leverbox — Development Environment

This repository (`leverbox-dev`) is the single entry point for setting up the
entire Leverbox development stack on a local machine.

A new developer only needs to run **one command** after cloning:

```bash
./scripts/setup.sh
```

This document explains what that command does at every step, what is happening
inside each container while it starts, and what the environment looks like when
everything is ready.

---

## Table of Contents

1. [Prerequisites](#1-prerequisites)
2. [Installation — the three commands](#2-installation)
3. [What setup.sh does — step by step](#3-what-setupsh-does)
4. [What happens inside each container](#4-what-happens-inside-each-container)
5. [When setup finishes — the final state](#5-when-setup-finishes)
6. [Daily use after the first run](#6-daily-use)
7. [Script reference](#7-script-reference)
8. [Environment variables](#8-environment-variables)
9. [Troubleshooting](#9-troubleshooting)

---

## 1. Prerequisites

Before running anything, make sure these tools are installed and running.

| Tool | Minimum version | How to check |
|---|---|---|
| Docker Desktop (Mac/Windows) or Docker Engine (Linux) | 20.10 | `docker --version` |
| Docker Compose V2 | 2.0 | `docker compose version` |
| Git | any | `git --version` |

Docker Desktop ships with Compose V2 included. On Linux, install the Compose
plugin separately if it is missing:

```bash
# Ubuntu / Debian
sudo apt-get install docker-compose-plugin
```

**Linux only — allow running Docker without `sudo`:**

```bash
sudo usermod -aG docker $USER
newgrp docker
```

Log out and back in if `newgrp` does not take effect immediately.

---

## 2. Installation

```bash
# Clone this repository
git clone git@github.com:nahuelmellusso/leverbox-dev.git
cd leverbox-dev

# (Optional) review default settings — ports, passwords, repo URLs
# The setup script creates .env automatically if it does not exist
cp .env.example .env

# Run the full setup
./scripts/setup.sh
```

That is it. Everything else is automatic.

---

## 3. What `setup.sh` does

The script is divided into eight sequential steps. Each step is idempotent,
meaning it detects whether its work is already done and skips it if so. You can
run `setup.sh` multiple times safely.

---

### Step 1 — Check prerequisites

```
▶  Checking prerequisites
[ok]    Docker 27.x · Compose 2.x
```

The script calls `docker --version`, `docker info`, and `docker compose version`
to confirm:
- Docker is installed
- The Docker daemon is running
- Compose V2 is available (not the legacy `docker-compose` plugin)

If any of these fail, the script exits immediately with a clear error message.

---

### Step 2 — Load environment

```
▶  Loading environment
[info]  No .env found — creating from .env.example
```

If `leverbox-dev/.env` does not exist, it is copied from `.env.example`.
The variables in `.env` are then exported into the shell session with `set -a`
so that both the script and `docker compose` can read them.

The `.env` file controls all ports, passwords, and repository URLs. You can
edit it at any time; the next `./scripts/start.sh` will pick up changes.

---

### Step 3 — Clone the application repositories

```
▶  Checking application repositories
[ok]    leverbox-backend already present — skipping clone
[ok]    leverbox-frontend already present — skipping clone
```

The script checks whether `../leverbox-backend` and `../leverbox-frontend`
exist as siblings of the `leverbox-dev` directory.

- If a directory **exists** → the step is skipped entirely.
- If a directory **does not exist** and a repo URL is set in `.env` → `git clone` runs.
- If a directory does not exist and no URL is set → a warning is printed and the
  step is skipped (you can clone the repo manually later).

After this step the workspace looks like:

```
<workspace>/
├── leverbox-backend/    ← Laravel application
├── leverbox-frontend/   ← Vue 3 application
└── leverbox-dev/        ← this repo (you are here)
```

---

### Step 4 — Create application `.env` files

```
▶  Bootstrapping application environment files
[ok]    Created leverbox-backend/.env
```

If `leverbox-backend/.env` does not exist, it is copied from
`leverbox-backend/.env.example`.

The database credentials and host in `leverbox-backend/.env` do not matter in
Docker because `docker-compose.yml` injects the correct values as container
environment variables, which override the file. The file copy is done so
Laravel does not fail to boot because the `.env` is missing entirely.

---

### Step 5 — Build Docker images

```
▶  Building Docker images
[+] Building 34.2s (18/18) FINISHED
```

`docker compose build --parallel` builds two custom images in parallel:

**Backend image** (`leverbox-backend/Dockerfile`):
- Base: `php:8.3-cli-alpine` (~60 MB)
- Adds: bash, git, curl, unzip, mysql-client, and all required system libraries
- Installs PHP extensions: `pdo_mysql`, `mbstring`, `tokenizer`, `xml`,
  `ctype`, `fileinfo`, `bcmath`, `exif`, `pcntl`, `gd`, `zip`
- Copies Composer binary from the official `composer:2` image
- Copies `docker/entrypoint.sh`

**Frontend image** (`leverbox-frontend/Dockerfile`):
- Base: `node:22-alpine` (~70 MB)
- Copies `docker/entrypoint.sh`

MySQL and phpMyAdmin use official images that are pulled, not built.

Layer caching means subsequent builds are much faster — only layers affected
by a code change are rebuilt.

---

### Step 6 — Start all containers

```
▶  Starting containers
[+] Running 4/4
 ✔  Container leverbox_mysql       Started
 ✔  Container leverbox_backend     Started
 ✔  Container leverbox_frontend    Started
 ✔  Container leverbox_phpmyadmin  Started
```

`docker compose up -d` starts all four containers in the background.

Docker respects the `depends_on` rules defined in `docker-compose.yml`:

- **MySQL** starts first (no dependencies).
- **Backend** waits until MySQL passes its health check before starting.
- **phpMyAdmin** waits until MySQL passes its health check before starting.
- **Frontend** starts immediately (it does not depend on MySQL or the backend).

At this point the containers are running, but the services inside them are
still initialising. Steps 7 and 8 wait for them to be ready.

---

### Step 7 — Wait for MySQL

```
▶  Waiting for MySQL
  Polling.....
[ok]    MySQL is healthy
```

Even though the backend depends on MySQL's health check, `setup.sh` confirms
MySQL readiness independently by polling `mysqladmin ping` every three seconds
(up to 90 seconds). This check is separate from the container health check so
that `setup.sh` can print clear progress output.

On first run MySQL takes 15–30 seconds because it initialises the system
databases, creates the application database and user, and starts the InnoDB
engine.

---

### Step 8 — Wait for the backend

```
▶  Waiting for Laravel backend
[info]  This may take a minute on first run (composer install is downloading packages)...
  Polling..............
[ok]    Backend is responding
```

`setup.sh` polls `http://localhost:8000/up` (Laravel's built-in health
endpoint) every five seconds, up to 180 seconds.

This step takes the longest on first run because the backend entrypoint is
doing significant work inside the container. See the next section for a
detailed breakdown of what the entrypoint does.

---

## 4. What happens inside each container

While `setup.sh` is waiting in steps 7 and 8, the containers are doing
real work through their entrypoint scripts. Here is exactly what runs.

---

### MySQL container (`leverbox_mysql`)

MySQL runs the official `mysql:8.0` image with no custom entrypoint.
On first start, the official image automatically:

1. Initialises the MySQL data directory
2. Creates the `root` user with the password from `MYSQL_ROOT_PASSWORD`
3. Creates the application database defined by `MYSQL_DATABASE`
4. Creates the application user defined by `MYSQL_USER` / `MYSQL_PASSWORD`
   and grants it full access to the application database
5. Starts the MySQL server

On subsequent starts, the data directory already exists (it is in the
`mysql_data` named volume) and MySQL boots in a few seconds.

---

### Backend container (`leverbox_backend`)

The container runs `leverbox-backend/docker/entrypoint.sh` as PID 1.
It performs these steps in order:

**1. Wait for MySQL**

```
[entrypoint] Waiting for MySQL at mysql:3306...
[entrypoint] MySQL is ready.
```

Even though Docker starts the backend only after MySQL passes its health check,
the entrypoint runs its own `mysqladmin ping` loop (polling every 2 seconds)
as a belt-and-suspenders guard for brief MySQL restart windows.

**2. Bootstrap `.env`**

If `leverbox-backend/.env` does not exist inside the container, the entrypoint
copies `.env.example` to `.env`. In normal operation this file already exists
because it was created in setup step 4.

**3. Composer install**

```
[entrypoint] Running composer install...
Installing dependencies from lock file ...
```

`composer install --no-interaction --prefer-dist --optimize-autoloader` runs on
every container start. On first run it downloads all PHP packages defined in
`composer.lock` into the `vendor_data` named volume. On subsequent starts
Composer checks the lock file, finds nothing to do, and finishes in under a
second.

The vendor directory lives in a named volume (not in the bind-mounted source
directory) so the host copy never interferes with the container's packages.

**4. Generate APP_KEY**

```
[entrypoint] Generating APP_KEY...
```

The script reads the `APP_KEY=` line from `.env`. If the value is empty, it
runs `php artisan key:generate --force`, which writes the generated key back
into the `.env` file on disk. Because the source directory is bind-mounted, the
key is written to `leverbox-backend/.env` on the host machine and persists
across container restarts.

On subsequent starts the key is already present, and this step is skipped.

**5. Storage symlink**

```
php artisan storage:link
```

Creates `public/storage → storage/app/public`. This command is idempotent; if
the symlink already exists it does nothing.

**6. Database migrations**

```
[entrypoint] Running migrations...
  Migrating: 2024_01_01_000000_create_users_table
  Migrated:  2024_01_01_000000_create_users_table (12ms)
  ...
```

`php artisan migrate --force` runs all pending migrations against the MySQL
database. The `--force` flag is required because the application environment
is set to `local` (Laravel requires the flag to prevent accidental migration in
production). On subsequent starts, migrations that have already run are skipped
automatically by Laravel's migration system.

The following tables are created on first run:
- `users`, `password_reset_tokens`, `sessions`
- `cache`, `cache_locks`
- `jobs`, `job_batches`, `failed_jobs`
- `migrations` (tracking table)

**7. Start Laravel**

```
[entrypoint] Starting php artisan serve on 0.0.0.0:8000
```

`php artisan serve --host=0.0.0.0 --port=8000` starts the PHP built-in
development server listening on all interfaces. Binding to `0.0.0.0` rather
than `127.0.0.1` is required so Docker's port mapping can forward traffic
from the host machine to the container.

This is the last step; once it runs, the `/up` health check responds and
`setup.sh` moves on.

---

### Frontend container (`leverbox_frontend`)

The container runs `leverbox-frontend/docker/entrypoint.sh` as PID 1.

**1. npm install**

```
[entrypoint] Running npm install...
added 312 packages in 45s
```

`npm install` runs on every container start. On first run it downloads all
packages from `package-lock.json` into the `node_modules_data` named volume.
On subsequent starts it completes in a few seconds because the volume is already
populated.

The `node_modules` directory lives in a named volume (overlaid on top of the
bind-mounted source) so the host's `node_modules` — which may have been
built for a different OS or CPU architecture — is never used inside the
container.

**2. Start Vite**

```
[entrypoint] Starting Vite dev server on 0.0.0.0:5173...

  VITE v8.x  ready in 312ms

  ➜  Local:   http://localhost:5173/
  ➜  Network: http://0.0.0.0:5173/
```

`npm run dev -- --host` starts the Vite development server. The `--host` flag
binds Vite to `0.0.0.0` so:
- The port is reachable from the host machine via `localhost:5173`
- HMR (Hot Module Replacement) WebSocket connections work through Docker's
  port forwarding — file changes made on the host are reflected in the browser
  immediately

---

## 5. When setup finishes

Once `setup.sh` completes, the terminal shows:

```
  ╔══════════════════════════════════════════╗
  ║  Leverbox is ready!                      ║
  ╚══════════════════════════════════════════╝

  Backend  (Laravel)  →  http://localhost:8000
  Frontend (Vue)      →  http://localhost:5173
  phpMyAdmin          →  http://localhost:8080
  MySQL               →  localhost:3306
```

At this point the following is true:

**Containers running:**

| Container | Status | What is inside |
|---|---|---|
| `leverbox_backend` | healthy | PHP 8.3 running `php artisan serve` |
| `leverbox_frontend` | running | Node 22 running Vite dev server |
| `leverbox_mysql` | healthy | MySQL 8.0 with the `leverbox` database |
| `leverbox_phpmyadmin` | running | phpMyAdmin web interface |

**Volumes created:**

| Volume | What is stored |
|---|---|
| `mysql_data` | All MySQL data files — the database survives `docker compose down` |
| `vendor_data` | Composer packages installed for the Laravel backend |
| `node_modules_data` | npm packages installed for the Vue frontend |

**Files written to the host:**

| File | What happened |
|---|---|
| `leverbox-dev/.env` | Created from `.env.example` if it was missing |
| `leverbox-backend/.env` | Created from `.env.example` and APP_KEY was generated |

**Database state:**

All Laravel migrations have been applied. The `leverbox` database contains all
application tables and is ready to use.

**CORS:**

The backend is configured (`config/cors.php`) to accept cross-origin requests
from `http://localhost:5173`, so the Vue frontend can call the Laravel API
directly.

**Verify the connection works:**

```bash
# Backend health
curl http://localhost:8000/up
# → {"timestamp":1234567890}

# API ping endpoint
curl http://localhost:8000/api/ping
# → {"status":"ok"}

# Open the frontend in a browser
open http://localhost:5173
```

---

## 6. Daily use after the first run

After the environment has been set up once, you do not run `setup.sh` again.
Use these commands for everyday work:

```bash
# Start containers (after stopping them or after a system reboot)
./scripts/start.sh

# Stop containers without losing any data
./scripts/stop.sh

# Restart one service (e.g. after changing a PHP config file)
./scripts/restart.sh backend

# Follow logs while you work
./scripts/logs.sh backend
./scripts/logs.sh frontend

# Pull the latest code from all repos, rebuild images, recreate containers
./scripts/update.sh
```

### Running commands inside containers

```bash
# Artisan
docker compose exec backend php artisan make:controller ProductController
docker compose exec backend php artisan migrate
docker compose exec backend php artisan tinker

# Composer
docker compose exec backend composer require spatie/laravel-permission
docker compose exec backend composer update

# npm / Vue
docker compose exec frontend npm run test:unit
docker compose exec frontend npm run lint

# Direct database access
docker compose exec mysql mysql -uleverbox -pleverbox leverbox

# Open a shell
docker compose exec backend bash
docker compose exec frontend sh
```

---

## 7. Script reference

All scripts live in `leverbox-dev/scripts/` and must be run from the
`leverbox-dev/` directory.

| Script | What it does |
|---|---|
| `setup.sh` | Full first-time bootstrap. Idempotent — safe to run again. |
| `start.sh` | Start containers that were stopped. Does not rebuild images. |
| `stop.sh` | Stop all containers without removing data or images. |
| `restart.sh [service]` | Restart all or a single service. |
| `update.sh` | Pull latest code, rebuild images, recreate containers. |
| `destroy.sh` | Remove all containers and images. Prompts before deleting volumes. |
| `logs.sh [service]` | Tail logs for one or all services. |

```bash
# logs.sh examples
./scripts/logs.sh                  # all services
./scripts/logs.sh backend
./scripts/logs.sh frontend
./scripts/logs.sh mysql

# restart.sh examples
./scripts/restart.sh               # all services
./scripts/restart.sh backend
./scripts/restart.sh frontend

# update.sh — force full rebuild without the layer cache
UPDATE_NO_CACHE=1 ./scripts/update.sh
```

---

## 8. Environment variables

`leverbox-dev/.env` is created from `.env.example` on first run. Edit it to
change ports, passwords, or repository URLs.

| Variable | Default | Description |
|---|---|---|
| `BACKEND_REPO_URL` | _(empty)_ | Git URL to clone `leverbox-backend` |
| `FRONTEND_REPO_URL` | _(empty)_ | Git URL to clone `leverbox-frontend` |
| `MYSQL_ROOT_PASSWORD` | `rootpassword` | MySQL root user password |
| `MYSQL_DATABASE` | `leverbox` | Application database name |
| `MYSQL_USER` | `leverbox` | Application database user |
| `MYSQL_PASSWORD` | `leverbox` | Application database password |
| `BACKEND_PORT` | `8000` | Host port → Laravel |
| `FRONTEND_PORT` | `5173` | Host port → Vite |
| `MYSQL_PORT` | `3306` | Host port → MySQL |
| `PMA_PORT` | `8080` | Host port → phpMyAdmin |
| `APP_ENV` | `local` | Laravel environment |
| `APP_DEBUG` | `true` | Laravel debug mode |
| `APP_KEY` | _(empty)_ | Leave blank — generated automatically |
| `VITE_API_URL` | `http://localhost:8000` | Backend URL used by Vue |

> **Port conflicts:** if a port is already taken on your machine (e.g. you
> have a local MySQL on 3306), change the host port in `.env` — for example
> `MYSQL_PORT=3307`. The internal Docker network is not affected.

---

## 9. Troubleshooting

### MySQL does not become healthy within 90 seconds

MySQL initialises its system databases on first run, which can take longer on
slow machines. Check what it is doing:

```bash
./scripts/logs.sh mysql
```

Look for `ready for connections` — that confirms MySQL finished starting.
If you see errors like `InnoDB: Unable to lock ./ibdata1`, another MySQL process
is using port 3306. Set `MYSQL_PORT=3307` in `.env` and restart.

---

### Backend container keeps restarting

The entrypoint exited with an error. Read the logs to find out why:

```bash
./scripts/logs.sh backend
```

Common causes:
- **Composer install failed** — check for network issues or a broken `composer.lock`
- **Migration failed** — usually a schema conflict; check the migration output in the logs
- **APP_KEY is invalid** — delete the `APP_KEY=...` line from `leverbox-backend/.env`
  and restart; the entrypoint will generate a new one

---

### Frontend shows "Cannot find module" errors

The `node_modules` volume may be corrupted or out of date:

```bash
# Remove the volume so it is rebuilt on next start
docker compose down
docker volume rm node_modules_data
./scripts/start.sh
```

---

### A port is already in use

```
Error starting userland proxy: listen tcp4 0.0.0.0:8000: bind: address already in use
```

Change the conflicting port in `.env`:

```bash
# Example — move the backend to port 8001
BACKEND_PORT=8001
```

Then restart:

```bash
./scripts/stop.sh && ./scripts/start.sh
```

---

### Changes to PHP or npm packages are not picked up

Package changes (editing `composer.json` or `package.json`) do not take effect
automatically because `vendor/` and `node_modules/` live in named volumes that
persist across restarts. Run `update.sh` or restart the specific container:

```bash
./scripts/restart.sh backend    # triggers composer install in the entrypoint
./scripts/restart.sh frontend   # triggers npm install in the entrypoint
```

---

### Start completely from scratch

```bash
./scripts/destroy.sh    # type Y at both prompts to remove volumes too
./scripts/setup.sh      # full bootstrap again
```

---

## phpMyAdmin

Navigate to **http://localhost:8080** and log in with:

| Field | Value |
|---|---|
| Server | `mysql` (pre-filled) |
| Username | `leverbox` |
| Password | `leverbox` |

You can also connect to MySQL directly from any GUI client (TablePlus, DBeaver,
DataGrip, etc.) using `localhost:3306` with the same credentials.
