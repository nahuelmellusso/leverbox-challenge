#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# start.sh — start all containers (assumes images are already built)
# Usage: ./scripts/start.sh
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

# shellcheck source=_common.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_common.sh"

require_docker
load_env

log_step "Starting Leverbox containers"
dc up -d

echo ""
echo -e "  ${CYAN}Backend${NC}    →  http://localhost:${BACKEND_PORT:-8000}"
echo -e "  ${CYAN}Frontend${NC}   →  http://localhost:${FRONTEND_PORT:-5173}"
echo -e "  ${CYAN}phpMyAdmin${NC} →  http://localhost:${PMA_PORT:-8080}"
echo ""
log_success "All containers started. Use ./scripts/logs.sh to follow output."
