#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# logs.sh — tail logs for one or all services
#
# Usage:
#   ./scripts/logs.sh                  — tail all services
#   ./scripts/logs.sh backend          — tail only the Laravel container
#   ./scripts/logs.sh frontend         — tail only the Vite container
#   ./scripts/logs.sh mysql            — tail only MySQL
#   ./scripts/logs.sh phpmyadmin       — tail only phpMyAdmin
#
# Options (pass as trailing args after the service name):
#   --no-follow                        — dump logs and exit (no -f)
#   --tail=50                          — show last N lines
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

# shellcheck source=_common.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_common.sh"

require_docker
load_env

VALID_SERVICES=("backend" "frontend" "mysql" "phpmyadmin")
SERVICE="${1:-}"
shift || true  # remaining args are passed through to `docker compose logs`

if [ -z "$SERVICE" ]; then
    dc logs -f "$@"
    exit 0
fi

# Validate service name
MATCHED=false
for s in "${VALID_SERVICES[@]}"; do
    [ "$SERVICE" = "$s" ] && MATCHED=true && break
done

if [ "$MATCHED" = false ]; then
    echo -e "${RED}Unknown service:${NC} $SERVICE"
    echo ""
    echo "Valid services: ${VALID_SERVICES[*]}"
    echo "Usage: $0 [service] [--no-follow] [--tail=N]"
    exit 1
fi

dc logs -f "$SERVICE" "$@"
