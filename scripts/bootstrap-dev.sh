#!/usr/bin/env bash
# =============================================================================
# One-time bench bootstrap. Runs INSIDE the dev container (see `make bootstrap`).
#
# Idempotent: safe to re-run, it skips any step that is already done.
#   1. bench init            -> clones frappe into apps/, creates env/, Procfile
#   2. bench set-config      -> points the bench at the compose services (db, redis)
#   3. bench get-app         -> clones ERPNext and HRMS into apps/
#   4. register local apps   -> installs and registers project-owned apps
#   5. Procfile fix          -> binds bench serve to 0.0.0.0 so the published
#                               port (8000) is reachable from your machine
# =============================================================================
set -euo pipefail

cd /home/frappe/frappe-bench

FRAPPE_BRANCH="${FRAPPE_VERSION:-version-16}"
ERPNEXT_BRANCH="${ERPNEXT_VERSION:-version-16}"

# --- 1) bench init -----------------------------------------------------------
if [ ! -d apps/frappe ]; then
    echo "==> Initializing bench (frappe@${FRAPPE_BRANCH}) — this takes a few minutes ..."
    bench init \
        --frappe-path https://github.com/frappe/frappe.git \
        --frappe-branch "${FRAPPE_BRANCH}" \
        --skip-redis-config-generation \
        --ignore-exist \
        .
else
    echo "==> apps/frappe already present, skipping bench init"
fi

# --- 2) point the bench at the compose services -------------------------------
# sites/common_site_config.json is committed with these values already;
# set-config is idempotent and keeps everything in sync after updates.
bench set-config -g db_host db
bench set-config -gp db_port 3306
bench set-config -g redis_cache "redis://redis-cache:6379"
bench set-config -g redis_queue "redis://redis-queue:6379"
bench set-config -g redis_socketio "redis://redis-queue:6379"
bench set-config -gp socketio_port 9000

# --- 3) ERPNext ----------------------------------------------------------------
if [ ! -d apps/erpnext ]; then
    echo "==> Fetching erpnext@${ERPNEXT_BRANCH} ..."
    bench get-app erpnext https://github.com/frappe/erpnext.git --branch "${ERPNEXT_BRANCH}"
else
    echo "==> apps/erpnext already present, skipping get-app"
fi

# --- 4) HRMS -------------------------------------------------------------------
if [ ! -d apps/hrms ]; then
    echo "==> Fetching hrms@${ERPNEXT_BRANCH} ..."
    bench get-app hrms https://github.com/frappe/hrms.git --branch "${ERPNEXT_BRANCH}"
else
    echo "==> apps/hrms already present, skipping get-app"
fi

# --- 5) register project-owned apps --------------------------------------------
# These app sources are committed in apps/, so install them from their local
# paths and register them with the bench instead of cloning them from Git.
for app in arabic_translations better_theme; do
    echo "==> Installing ${app} ..."
    bench pip install -e "apps/${app}"
    if ! grep -Fxq "${app}" sites/apps.txt; then
        echo "==> Registering ${app} ..."
        printf '%s\n' "${app}" >> sites/apps.txt
    fi
done

# --- 6) make `bench start` reachable from outside the container ----------------
if [ -f Procfile ]; then
    if ! grep -q 'host 0.0.0.0' Procfile; then
        sed -i 's|^web: bench serve --port 8000$|web: bench serve --port 8000 --host 0.0.0.0|' Procfile || true
        # fallback pattern in case the generated line differs slightly
        if ! grep -q 'host 0.0.0.0' Procfile; then
            sed -i 's|^web: bench serve|web: bench serve --host 0.0.0.0|' Procfile || true
        fi
    fi
    echo "==> Procfile web entry: $(grep '^web:' Procfile || echo 'not found')"
else
    echo "==> WARNING: no Procfile found; run 'bench start' with: bench serve --port 8000 --host 0.0.0.0"
fi

echo ""
echo "==> Bootstrap complete."
echo "    Next:  make new-site SITE=dev.localhost   (creates a site + installs erpnext and hrms)"
echo "           make start                          (runs bench start)"
