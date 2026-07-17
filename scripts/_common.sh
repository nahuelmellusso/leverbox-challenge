#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# _common.sh — shared helpers sourced by every leverbox-dev script
# Not meant to be executed directly.
# ─────────────────────────────────────────────────────────────────────────────

# ── Terminal colours ──────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

# ── Canonical paths ───────────────────────────────────────────────────────────
# SCRIPT_DIR  = directory of the sourcing script  (…/leverbox-dev/scripts)
# ROOT_DIR    = leverbox-dev repo root            (…/leverbox-dev)
# PARENT_DIR  = directory that contains all repos (…/)
# BACKEND_DIR = path to the Laravel repo
# FRONTEND_DIR= path to the Vue repo
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[1]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
PARENT_DIR="$(dirname "$ROOT_DIR")"
BACKEND_DIR="$PARENT_DIR/leverbox-backend"
FRONTEND_DIR="$PARENT_DIR/leverbox-frontend"

# ── Logging helpers ───────────────────────────────────────────────────────────
log_info()    { echo -e "${BLUE}[info]${NC}  $*"; }
log_success() { echo -e "${GREEN}[ok]${NC}    $*"; }
log_warn()    { echo -e "${YELLOW}[warn]${NC}  $*"; }
log_error()   { echo -e "${RED}[error]${NC} $*" >&2; exit 1; }
log_step()    { echo -e "\n${BOLD}${CYAN}▶  $*${NC}"; }

log_banner() {
    echo -e "${GREEN}${BOLD}"
    echo "  ╔══════════════════════════════════════════╗"
    printf "  ║  %-40s  ║\n" "$1"
    echo "  ╚══════════════════════════════════════════╝"
    echo -e "${NC}"
}

# ── Load .env into the environment ───────────────────────────────────────────
# set -a / set +a auto-exports every variable defined inside the block so
# docker compose can pick them up without a separate `export`.
load_env() {
    if [ -f "$ROOT_DIR/.env" ]; then
        set -a
        # shellcheck source=/dev/null
        source "$ROOT_DIR/.env"
        set +a
    fi
}

# ── Docker Compose wrapper ────────────────────────────────────────────────────
# Always runs from ROOT_DIR so compose finds docker-compose.yml and .env.
dc() {
    cd "$ROOT_DIR" && docker compose "$@"
}

# ── Require Docker + Compose ──────────────────────────────────────────────────
require_docker() {
    command -v docker >/dev/null 2>&1 \
        || log_error "Docker is not installed. Install it from https://docs.docker.com/get-docker/"
    docker info >/dev/null 2>&1 \
        || log_error "Docker daemon is not running. Start Docker Desktop or the Docker service."
    docker compose version >/dev/null 2>&1 \
        || log_error "Docker Compose V2 is required. Upgrade Docker to ≥ 20.10 or install the Compose plugin."
}
