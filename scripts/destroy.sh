#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
# destroy.sh — completely tear down the Leverbox development environment
#
# Removes:
#   • All containers managed by this compose project
#   • All images built by this compose project
#   • The leverbox_net Docker network
#   • Named volumes (optional — requires explicit confirmation because this
#     permanently deletes the MySQL database)
#
# Usage: ./scripts/destroy.sh
# ─────────────────────────────────────────────────────────────────────────────
set -euo pipefail

# shellcheck source=_common.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/_common.sh"

require_docker
load_env

# ── Safety confirmation ───────────────────────────────────────────────────────
echo ""
echo -e "${RED}${BOLD}WARNING: This will remove all Leverbox containers and images.${NC}"
echo ""
read -r -p "  Are you sure? [y/N] " CONFIRM
if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
    log_info "Aborted."
    exit 0
fi

# ── Volume confirmation ───────────────────────────────────────────────────────
echo ""
echo -e "${RED}${BOLD}WARNING: Deleting volumes will permanently erase the database.${NC}"
read -r -p "  Also delete named volumes (mysql_data, vendor_data, node_modules_data)? [y/N] " DEL_VOLUMES

# ── Tear down ─────────────────────────────────────────────────────────────────
log_step "Tearing down Leverbox environment"

if [[ "$DEL_VOLUMES" =~ ^[Yy]$ ]]; then
    log_warn "Removing containers, images, networks, and volumes..."
    dc down --rmi all --volumes --remove-orphans
    log_success "Everything removed, including database volumes."
else
    log_info "Removing containers, images, and networks (volumes preserved)..."
    dc down --rmi all --remove-orphans
    log_success "Containers and images removed. Database volume intact."
    log_info "To remove volumes later: docker volume rm mysql_data vendor_data node_modules_data"
fi
