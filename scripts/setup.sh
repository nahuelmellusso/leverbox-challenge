#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# setup.sh — bootstrap the entire Leverbox development environment
#
# Idempotent: safe to run multiple times. Already-completed steps are skipped.
# Usage: ./scripts/setup.sh
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

# shellcheck source=_common.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_common.sh"

# ── Step 1: Prerequisites ─────────────────────────────────────────────────────
log_step "Checking prerequisites"
require_docker
log_success "Docker $(docker --version | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1) · Compose $(docker compose version --short)"

# ── Step 2: Environment file ──────────────────────────────────────────────────
log_step "Loading environment"

cd "$ROOT_DIR"

if [ ! -f .env ]; then
    log_info "No .env found — creating from .env.example"
    cp .env.example .env
    log_warn "Review $ROOT_DIR/.env and set BACKEND_REPO_URL / FRONTEND_REPO_URL if needed."
fi

load_env

# ── Step 3: Clone application repositories ────────────────────────────────────
log_step "Checking application repositories"

clone_or_skip() {
    local name="$1" dir="$2" url="$3"

    if [ -d "$dir" ]; then
        log_success "$name already present at $dir — skipping clone"
        return
    fi

    if [ -z "${url:-}" ]; then
        log_warn "$name directory not found and repo URL is not set."
        log_warn "Set ${name^^}_REPO_URL in .env or clone manually to: $dir"
        return
    fi

    log_info "Cloning $name from $url..."
    git clone "$url" "$dir"
    log_success "$name cloned to $dir"
}

clone_or_skip "leverbox-backend"  "$BACKEND_DIR"  "${BACKEND_REPO_URL:-}"
clone_or_skip "leverbox-frontend" "$FRONTEND_DIR" "${FRONTEND_REPO_URL:-}"

# ── Step 4: Copy application .env files ───────────────────────────────────────
log_step "Bootstrapping application environment files"

if [ -f "$BACKEND_DIR/.env.example" ] && [ ! -f "$BACKEND_DIR/.env" ]; then
    cp "$BACKEND_DIR/.env.example" "$BACKEND_DIR/.env"
    log_success "Created leverbox-backend/.env"
else
    log_success "leverbox-backend/.env already present"
fi

# ── Step 5: Build Docker images ───────────────────────────────────────────────
log_step "Building Docker images"
dc build --parallel

# ── Step 6: Start all containers ──────────────────────────────────────────────
log_step "Starting containers"
dc up -d

# ── Step 7: Wait for MySQL ────────────────────────────────────────────────────
log_step "Waiting for MySQL"

TIMEOUT=90
ELAPSED=0
printf "  Polling"
until dc exec -T mysql mysqladmin ping -h localhost --silent 2>/dev/null; do
    if [ "$ELAPSED" -ge "$TIMEOUT" ]; then
        echo ""
        log_error "MySQL did not become healthy within ${TIMEOUT}s. Check: dc logs mysql"
    fi
    printf "."
    sleep 3
    ELAPSED=$((ELAPSED + 3))
done
echo ""
log_success "MySQL is healthy"

# ── Step 8: Wait for the backend (entrypoint runs composer + migrations) ───────
log_step "Waiting for Laravel backend"
log_info "This may take a minute on first run (composer install is downloading packages)..."

TIMEOUT=180
ELAPSED=0
printf "  Polling"
until dc exec -T backend curl -sf http://localhost:8000/up >/dev/null 2>&1; do
    if [ "$ELAPSED" -ge "$TIMEOUT" ]; then
        echo ""
        log_warn "Backend health check timed out after ${TIMEOUT}s."
        log_warn "It may still be starting. Check: ./scripts/logs.sh backend"
        break
    fi
    printf "."
    sleep 5
    ELAPSED=$((ELAPSED + 5))
done
echo ""
log_success "Backend is responding"

# ── Done ──────────────────────────────────────────────────────────────────────
echo ""
log_banner "Leverbox is ready!"
echo -e "  ${CYAN}Backend  (Laravel)${NC}  →  http://localhost:${BACKEND_PORT:-8000}"
echo -e "  ${CYAN}Frontend (Vue)${NC}      →  http://localhost:${FRONTEND_PORT:-5173}"
echo -e "  ${CYAN}phpMyAdmin${NC}          →  http://localhost:${PMA_PORT:-8080}"
echo -e "  ${CYAN}MySQL${NC}               →  localhost:${MYSQL_PORT:-3306}"
echo ""
echo -e "  ${YELLOW}./scripts/logs.sh backend${NC}   — follow backend logs"
echo -e "  ${YELLOW}./scripts/stop.sh${NC}            — stop all containers"
echo -e "  ${YELLOW}./scripts/destroy.sh${NC}         — tear everything down"
echo ""
