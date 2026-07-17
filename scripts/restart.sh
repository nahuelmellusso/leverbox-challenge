#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# restart.sh — restart all containers (or a specific service)
# Usage:
#   ./scripts/restart.sh              — restart every service
#   ./scripts/restart.sh backend      — restart only the backend
#   ./scripts/restart.sh frontend     — restart only the frontend
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

# shellcheck source=_common.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_common.sh"

require_docker
load_env

SERVICE="${1:-}"

if [ -n "$SERVICE" ]; then
    log_step "Restarting service: $SERVICE"
    dc restart "$SERVICE"
    log_success "$SERVICE restarted."
else
    log_step "Restarting all containers"
    dc restart
    log_success "All containers restarted."
fi
