# =============================================================================
# Custom production image with HRMS and the project apps from ./apps, in addition
# to frappe and erpnext.
#
# Build this image before starting the production stack. It supplies HRMS and
# the project-owned apps installed on newly created sites.
#
# Build:   make image
# Result:  $CUSTOM_IMAGE:$CUSTOM_TAG (set in .env, used by docker-compose.prod.yml)
# =============================================================================

ARG CUSTOM_TAG=version-16
FROM frappe/erpnext:${CUSTOM_TAG}
ARG CUSTOM_TAG

# HRMS is a default app for sites created by this project. It is fetched here
# because upstream app sources are generated and are not committed in apps/.
RUN bench get-app hrms https://github.com/frappe/hrms.git --branch "${CUSTOM_TAG}"

# Bring in the whole apps/ folder (frappe, erpnext and your custom apps).
# .dockerignore excludes env/, sites/, node_modules and other runtime junk.
COPY --chown=frappe:frappe apps/ /home/frappe/frappe-bench/apps/

USER frappe
WORKDIR /home/frappe/frappe-bench

# Install every app that has a python package definition, then rebuild the
# assets so the custom apps' JS/CSS is included in the image.
RUN set -e; \
    for d in apps/*/; do \
        if [ -f "${d}setup.py" ] || [ -f "${d}pyproject.toml" ]; then \
            echo "==> Installing ${d}"; \
            env/bin/pip install --no-deps -e "${d}"; \
        fi; \
    done; \
    env/bin/pip check; \
    bench build
