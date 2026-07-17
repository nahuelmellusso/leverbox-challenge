#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# stop.sh — stop all containers without removing them or their volumes
# Usage: ./scripts/stop.sh
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

# shellcheck source=_common.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_common.sh"

require_docker
load_env

log_step "Stopping Leverbox containers"
dc stop

log_success "All containers stopped. Run ./scripts/start.sh to restart."
