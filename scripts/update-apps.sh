#!/usr/bin/env bash
# Update Frappe apps on their current branches, then update sites and assets.
# Require stable version-N branches and leave Bench's --force option unused.
set -euo pipefail

cd /home/frappe/frappe-bench

BENCH_BIN=""
for candidate in env/bin/bench /home/frappe/.local/bin/bench; do
	if [ -x "$candidate" ]; then
		BENCH_BIN="$candidate"
		break
	fi
done

if [ -z "$BENCH_BIN" ]; then
	echo "Bench is not initialized. Run 'make bootstrap' first." >&2
	exit 1
fi

FRAPPE_BRANCH="${FRAPPE_VERSION:-version-16}"
ERP_BRANCH="${ERPNEXT_VERSION:-version-16}"

for app in frappe erpnext hrms; do
	case "$app" in
		frappe) expected_branch="$FRAPPE_BRANCH" ;;
		*) expected_branch="$ERP_BRANCH" ;;
	esac

	if [ ! -d "apps/${app}/.git" ]; then
		echo "${app} is missing its Git checkout. Run 'make bootstrap' first." >&2
		exit 1
	fi

	local_changes="$(git -C "apps/${app}" status --short)"
	if [ -n "$local_changes" ]; then
		echo "${app} has local changes; commit or stash them before updating:" >&2
		printf '%s\n' "$local_changes" >&2
		exit 1
	fi

	if [[ ! "$expected_branch" =~ ^version-[0-9]+$ ]]; then
		echo "${app} must use a version-N branch for major-version-safe updates (got ${expected_branch})." >&2
		exit 1
	fi

	actual_branch="$(git -C "apps/${app}" branch --show-current)"
	if [ "$actual_branch" != "$expected_branch" ]; then
		echo "${app} is on ${actual_branch:-a detached HEAD}; expected ${expected_branch}. Refusing to update." >&2
		exit 1
	fi
done

# Bench backs up sites, pulls only the core apps on their configured major
# branches, updates requirements, runs migrations and rebuilds assets. Do not
# pass --force: major upgrades must remain an explicit operation.
exec "$BENCH_BIN" update --pull --apps frappe,erpnext,hrms --requirements --patch --build
