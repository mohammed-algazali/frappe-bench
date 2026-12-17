# =============================================================================
# Frappe bench project — dev + prod workflows via Docker Compose
# Run `make help` to list all targets.
#
# Dev  : repo root bind-mounted into a frappe/bench container (hot reload).
# Prod : official frappe_docker-style stack (gunicorn + nginx + workers).
# =============================================================================

SHELL := /bin/bash

DEV  := docker compose -f docker-compose.dev.yml
PROD := docker compose -f docker-compose.prod.yml
BENCH_DIR := /home/frappe/frappe-bench

ADMIN_PASSWORD ?= admin

# Load .env so CUSTOM_IMAGE / CUSTOM_TAG are available to `make image`
ifneq (,$(wildcard .env))
include .env
endif

CUSTOM_IMAGE ?= frappe/erpnext
CUSTOM_TAG ?= version-16

.DEFAULT_GOAL := help
.PHONY: help bootstrap update-apps dev dev-down dev-shell dev-logs dev-ps start new-site \
        install-app console new-app up down logs ps pull new-site-prod \
        install-app-prod backup image nuke

help: ## List all targets
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'

# --- Development -------------------------------------------------------------

bootstrap: ## One-time: start dev stack + init bench (frappe + erpnext + hrms) in container
	$(DEV) up -d --wait
	$(DEV) exec bench bash scripts/bootstrap-dev.sh

update-apps: ## Dev: update Frappe apps on current branches without major upgrades
	$(DEV) up -d --wait
	$(DEV) exec bench bash scripts/update-apps.sh

dev: ## Start dev stack (db + redis + bench container)
	$(DEV) up -d --wait

dev-down: ## Stop dev stack (data volumes are kept)
	$(DEV) down

dev-shell: ## Bash inside the bench container (run bench commands here)
	$(DEV) exec bench bash

dev-logs: ## Follow logs of the bench container
	$(DEV) logs -f bench

dev-ps: ## Show dev stack status
	$(DEV) ps

start: ## Run bench start in the foreground (web 8000, socketio 9000) — Ctrl-C stops
	$(DEV) exec bench bash -c "bench start"

new-site: ## Dev: create a site with ERPNext and HRMS. Usage: make new-site SITE=dev.localhost
	@test -n "$(SITE)" || { echo "Usage: make new-site SITE=dev.localhost"; exit 1; }
	$(DEV) exec bench bash -c 'bench new-site $(SITE) --mariadb-user-host-login-scope=% --db-root-username root --db-root-password "$$DB_ROOT_PASSWORD" --admin-password "$(ADMIN_PASSWORD)" --install-app erpnext && bench --site $(SITE) install-app hrms && bench use $(SITE)'

install-app: ## Dev: install an app on a site. Usage: make install-app SITE=dev.localhost APP=myapp
	@test -n "$(SITE)" -a -n "$(APP)" || { echo "Usage: make install-app SITE=dev.localhost APP=myapp"; exit 1; }
	$(DEV) exec bench bench --site $(SITE) install-app $(APP)

console: ## Dev: open a frappe console. Usage: make console SITE=dev.localhost
	@test -n "$(SITE)" || { echo "Usage: make console SITE=dev.localhost"; exit 1; }
	$(DEV) exec bench bench --site $(SITE) console

new-app: ## Dev: scaffold a custom app. Usage: make new-app APP=myapp (interactive prompts)
	@test -n "$(APP)" || { echo "Usage: make new-app APP=myapp"; exit 1; }
	$(DEV) exec bench bench new-app $(APP)

# --- Production --------------------------------------------------------------

up: ## Start the production stack
	$(PROD) up -d

down: ## Stop the production stack (data volumes are kept)
	$(PROD) down

logs: ## Follow all production logs
	$(PROD) logs -f --tail=100

ps: ## Show production stack status
	$(PROD) ps

pull: ## Pull the latest production images
	$(PROD) pull

new-site-prod: ## Prod: create a site with ERPNext and HRMS. Usage: make new-site-prod SITE=erp.example.com ADMIN_PASSWORD=secret
	@test -n "$(SITE)" || { echo "Usage: make new-site-prod SITE=erp.example.com"; exit 1; }
	$(PROD) exec backend bash -c "wait-for-it -t 120 db:3306 && bench new-site $(SITE) --mariadb-user-host-login-scope=% --db-root-username root --db-root-password \"\$$MYSQL_ROOT_PASSWORD\" --admin-password \"$(ADMIN_PASSWORD)\" --install-app erpnext && bench --site $(SITE) install-app hrms && echo Site $(SITE) created"

install-app-prod: ## Prod: install an app on a site. Usage: make install-app-prod SITE=erp.example.com APP=myapp
	@test -n "$(SITE)" -a -n "$(APP)" || { echo "Usage: make install-app-prod SITE=erp.example.com APP=myapp"; exit 1; }
	$(PROD) exec backend bench --site $(SITE) install-app $(APP)

backup: ## Prod: backup a site (db + files) into ./backups. Usage: make backup SITE=erp.example.com
	@test -n "$(SITE)" || { echo "Usage: make backup SITE=erp.example.com"; exit 1; }
	$(PROD) exec backend bench --site $(SITE) backup --with-files
	mkdir -p backups
	$(PROD) cp backend:$(BENCH_DIR)/sites/$(SITE)/private/backups/. backups/

image: ## Build the custom prod image from apps/ (needed after adding your own apps)
	docker build -f docker/Dockerfile -t "$(CUSTOM_IMAGE):$(CUSTOM_TAG)" .

nuke: ## Danger: stop prod stack AND delete all its data volumes (sites, db)
	$(PROD) down -v
	$(DEV) down -v
