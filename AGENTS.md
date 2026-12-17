# Agent guide

## Project shape

- This repository is the Frappe bench project. The development and production
  stacks are defined in `docker-compose.dev.yml` and `docker-compose.prod.yml`;
  common workflows are exposed through the root `Makefile`.
- `apps/arabic_translations` and `apps/better_theme` are project-owned Frappe
  apps. Frappe, ERPNext, and HRMS are fetched by the bootstrap workflow and are
  not source directories to edit here.
- Read the relevant app README before changing app-specific behavior:
  `apps/arabic_translations/README.md` and `apps/better_theme/README.md`.

## Working conventions

- Prefer the documented `make` targets for bench and Docker operations. Run
  `make help` to see available targets. Bench commands belong inside the dev
  container, usually via `make dev-shell`.
- Keep changes focused. Preserve existing naming, formatting, and framework
  conventions in the files being changed. For the Python apps, their
  `pyproject.toml` files specify Ruff formatting and lint settings.
- Do not read, print, or commit `.env` secrets. Use `.env.example` for
  configuration names and defaults. Never put credentials or site-specific
  data in tracked files.
- Treat `env/`, `logs/`, `config/`, `node_modules/`, and per-site files under
  `sites/` as generated runtime data. `sites/common_site_config.json` is the
  intentional tracked exception. Do not commit generated Frappe/ERPNext source
  under `apps/frappe/` or `apps/erpnext/`.
- For Arabic translation edits, change canonical catalogs only under
  `apps/arabic_translations/arabic_translations/locale/source/`. Regenerate
  derived catalogs with the scripts documented in that app's README; avoid
  hand-editing generated overlay or bundle output. Preserve placeholders and
  validate catalogs with the documented checker when making translation
  changes.
- For theme changes, keep the shared design tokens and their mappings
  consistent across the CSS files in `apps/better_theme/better_theme/public/css/`.
  The theme targets Frappe v16; consult its README before changing version
  assumptions or asset loading behavior.
- Keep changes to `docker-compose*.yml`, `Makefile`, bootstrap scripts, and
  shared site configuration aligned with the documented dev and production
  workflows in the root README.

## Verification

- For translation catalog changes, use the commands in the Arabic translations
  README, including `python scripts/check_catalogs.py` from that app directory.
- For Python or CSS changes, use the relevant app's documented tooling and
  verify the affected Frappe behavior in the development bench when practical.
- Do not run destructive data/volume commands such as `make nuke` unless the
  user explicitly requests them. Backups and site data are operational state.
