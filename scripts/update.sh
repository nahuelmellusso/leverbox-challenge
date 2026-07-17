#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# update.sh — pull the latest code and rebuild/restart containers
#
# Order of operations:
#   1. git pull in leverbox-backend
#   2. git pull in leverbox-frontend
#   3. git pull in leverbox-dev (self-update)
#   4. Rebuild images (--no-cache optional via UPDATE_NO_CACHE=1)
#   5. Recreate containers with the new images
#
# Usage:
#   ./scripts/update.sh               — normal update
#   UPDATE_NO_CACHE=1 ./scripts/update.sh  — force full image rebuild
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

# shellcheck source=_common.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_common.sh"

require_docker
load_env

# ── 1. Pull application repositories ─────────────────────────────────────────
pull_repo() {
    local name="$1" dir="$2"
    if [ -d "$dir/.git" ]; then
        log_step "Pulling $name"
        git -C "$dir" pull --ff-only
        log_success "$name updated"
    else
        log_warn "$dir is not a git repository — skipping pull"
    fi
}

pull_repo "leverbox-backend"  "$BACKEND_DIR"
pull_repo "leverbox-frontend" "$FRONTEND_DIR"
pull_repo "leverbox-dev"      "$ROOT_DIR"

# ── 2. Rebuild images ─────────────────────────────────────────────────────────
log_step "Rebuilding Docker images"

BUILD_ARGS="--parallel"
if [ "${UPDATE_NO_CACHE:-0}" = "1" ]; then
    BUILD_ARGS="$BUILD_ARGS --no-cache"
    log_info "Building without cache (UPDATE_NO_CACHE=1)"
fi

# shellcheck disable=SC2086
dc build $BUILD_ARGS

# ── 3. Recreate containers ────────────────────────────────────────────────────
log_step "Recreating containers"
dc up -d --force-recreate

log_success "Update complete. Use ./scripts/logs.sh to follow output."
