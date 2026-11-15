# =============================================================================
# Custom production image that contains YOUR apps from ./apps in addition to
# frappe and erpnext.
#
# You only need this once you create a custom app (make new-app APP=myapp).
# Until then docker-compose.prod.yml uses the official frappe/erpnext image.
#
# Build:   make image
# Result:  $CUSTOM_IMAGE:$CUSTOM_TAG (set in .env, used by docker-compose.prod.yml)
# =============================================================================

ARG CUSTOM_TAG=version-16
FROM frappe/erpnext:${CUSTOM_TAG}

# Bring in the whole apps/ folder (frappe, erpnext and your custom apps).
# .dockerignore excludes env/, sites/, node_modules and other runtime junk.
COPY --chown=frappe:frappe apps/ /home/frappe/frappe-bench/apps/

USER frappe
WORKDIR /home/frappe/frappe-bench

# Install every app that has a python package definition, then rebuild the
# assets so the new apps' JS/CSS is included in the image.
RUN set -e; \
    for d in apps/*/; do \
        if [ -f "${d}setup.py" ] || [ -f "${d}pyproject.toml" ]; then \
            echo "==> Installing ${d}"; \
            env/bin/pip install --no-deps -e "${d}"; \
        fi; \
    done; \
    env/bin/pip check; \
    bench build
