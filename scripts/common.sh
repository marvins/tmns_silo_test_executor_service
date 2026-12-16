#!/usr/bin/env bash
#
############################# INTELLECTUAL PROPERTY RIGHTS #############################
##                                                                                    ##
##                           Copyright (c) 2026 Terminus LLC                          ##
##                                All Rights Reserved.                                ##
##                                                                                    ##
##          Use of this source code is governed by LICENSE in the repo root.          ##
##                                                                                    ##
############################# INTELLECTUAL PROPERTY RIGHTS #############################
#
#    File:    common.sh
#    Author:  Marvin Smith
#    Date:    12/13/2026
#
#    Purpose:  Shared configuration, helpers, and stage functions for an
#              app's CI scripts (build.sh, publish.sh, container_build.sh,
#              container_publish.sh). Sourced — never executed directly.

# ---- Paths -------------------------------------------------------------
# BASH_SOURCE-derived so the scripts work from any CWD and never depend on
# where the caller invoked them. APP_DIR is the repo root (parent of scripts/).
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(dirname "$SCRIPT_DIR")"

#------------------------------------------#
#-                Load Env                -#
#------------------------------------------#
# load_env FILE — set KEY=VAL pairs only for vars not already set, so
# precedence is: exported env > app .env > repository .env > built-in defaults.
load_env() {
    local file="$1" key val
    [[ -f "$file" ]] || return 0
    while IFS='=' read -r key val; do
        key="${key//[[:space:]]/}"
        [[ -z "$key" || "$key" == \#* ]] && continue
        val="${val%\"}"; val="${val#\"}"; val="${val%\'}"; val="${val#\'}"
        [[ -z "${!key:-}" ]] && export "$key=$val"
    done < "$file"
    return 0
}
load_env "$APP_DIR/.env"
load_env "$APP_DIR/../../.env"

# ---- Configuration ------------------------------------------------------
# APP_ID comes from pyproject.toml — the same single source of truth as the
# wheel name, so these scripts are identical across every app.
APP_ID="$(grep -E '^name' "$APP_DIR/pyproject.toml" | head -1 \
           | sed -E 's/.*"([^"]+)".*/\1/')"

# Container runtime: podman on the lab hosts, docker on dev machines
# (Docker Desktop). Either works; override with CONTAINER_TOOL=docker.
CONTAINER_TOOL="${CONTAINER_TOOL:-podman}"

# Publish targets — the Nexus Docker registry connector (8082) and the
# hosted PyPI repo path. Both are plain HTTP on the lab LAN.
REGISTRY="${REGISTRY:-rpi5:8082}"
NEXUS_PYPI_URL="${NEXUS_PYPI_URL:-http://rpi5:8081/repository/pypi-internal/}"

# pip extra index (non-secret) so runtime images can resolve internal
# wheels such as tmns-silo-types from the hosted Nexus PyPI repository.
NEXUS_PYPI_SIMPLE_URL="${NEXUS_PYPI_SIMPLE_URL:-${NEXUS_PYPI_URL%/}/simple}"
NEXUS_PYPI_TRUSTED_HOST="${NEXUS_PYPI_SIMPLE_URL#*://}"
NEXUS_PYPI_TRUSTED_HOST="${NEXUS_PYPI_TRUSTED_HOST%%[:/]*}"

# Credentials for twine upload + registry login. Empty means "fall back to
# ~/.netrc" for twine and "skip login" for the registry push.
NEXUS_USER="${NEXUS_USER:-}"
NEXUS_PASSWORD="${NEXUS_PASSWORD:-}"

# ---- Derived values ------------------------------------------------------
# Version comes from pyproject.toml — single source of truth, so the script
# never needs editing on a version bump.
VERSION="$(grep -E '^version' "$APP_DIR/pyproject.toml" | head -1 \
            | sed -E 's/.*"([^"]+)".*/\1/')"

# Provenance passed into the wheel builder; the build hook embeds it in
# <package>/_build_info.py because the container build context excludes .git.
BUILD_DATE="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
GIT_COMMIT="unknown"
GIT_BRANCH="unknown"
GIT_DIRTY="unknown"
if command -v git >/dev/null 2>&1 \
    && git -C "$APP_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    GIT_COMMIT="$(git -C "$APP_DIR" rev-parse HEAD)"
    GIT_BRANCH="$(git -C "$APP_DIR" rev-parse --abbrev-ref HEAD)"
    GIT_DIRTY="false"
    [[ -z "$(git -C "$APP_DIR" status --porcelain)" ]] || GIT_DIRTY="true"
fi

# The builder image is local-only (never pushed); the app image is tagged
# with the full registry path so `push` needs no extra arguments.
BUILDER_IMAGE="${APP_ID}-build:local"
APP_IMAGE="${REGISTRY}/${APP_ID}"

# Per-stage logs land here — gitignored, survives the run for debugging.
OUTPUT_DIR="$APP_DIR/output"

#------------------------------------------#
#-                  Log                   -#
#------------------------------------------#
log() { printf '[%s] %s\n' "$APP_ID" "$*"; }

script_banner() {
    local text="$1" width=46 pad left right
    pad=$(( width - ${#text} ))
    left=$(( pad / 2 ))
    right=$(( pad - left ))
    printf '#------------------------------------------------#\n'
    printf '#-%*s%s%*s-#\n' "$left" '' "$text" "$right" ''
    printf '#------------------------------------------------#\n\n'
}
#------------------------------------------#
#-                  Die                   -#
#------------------------------------------#
die() { log "error: $*" >&2; exit 1; }

require_container_tool() {
    command -v "$CONTAINER_TOOL" >/dev/null \
        || die "$CONTAINER_TOOL not found (set CONTAINER_TOOL=docker?)"
}

# ---- Stage: build the wheel ---------------------------------------------
# Containerfile.build produces a throwaway "builder" image whose entrypoint
# is `python -m build`. Running it with dist/ bind-mounted at /out writes
# the wheel back to the host — no local python/toolchain needed.
#------------------------------------------#
#-               Step Wheel               -#
#------------------------------------------#
step_wheel() {
    log "building builder image"
    "$CONTAINER_TOOL" build -f "$APP_DIR/container/Containerfile.build" \
        -t "$BUILDER_IMAGE" "$APP_DIR"

    log "cleaning dist/ and building wheel"
    rm -rf -- "$APP_DIR/dist"
    mkdir -p "$APP_DIR/dist"
    "$CONTAINER_TOOL" run --rm \
        -e "TMNS_GIT_COMMIT=$GIT_COMMIT" \
        -e "TMNS_GIT_BRANCH=$GIT_BRANCH" \
        -e "TMNS_GIT_DIRTY=$GIT_DIRTY" \
        -e "TMNS_BUILD_DATE=$BUILD_DATE" \
        -v "$APP_DIR/dist:/out" "$BUILDER_IMAGE"
}

# ---- Stage: push the wheel to Nexus PyPI ---------------------------------
# Reuses the builder image (twine is installed there) with a different
# entrypoint. Selects only this version's pure-Python wheel, never dist/*.
# Credential order: NEXUS_USER/NEXUS_PASSWORD flags → mounted ~/.netrc.
# The netrc file can't be reached from inside a container unless mounted,
# so it is bind-mounted read-only when env creds are absent.
#------------------------------------------#
#-            Step Push Wheel             -#
#------------------------------------------#
step_push_wheel() {
    local wheel_file="${APP_ID//-/_}-${VERSION}-py3-none-any.whl"
    local twine_args=( upload --non-interactive --disable-progress-bar
                       --repository-url "$NEXUS_PYPI_URL" )
    local mounts=( -v "$APP_DIR/dist:/dist" )
    local auth_source
    if [[ -n "$NEXUS_USER" && -n "$NEXUS_PASSWORD" ]]; then
        twine_args+=( -u "$NEXUS_USER" -p "$NEXUS_PASSWORD" )
        auth_source="env credentials"
    elif [[ -f "$HOME/.netrc" ]]; then
        mounts+=( -v "$HOME/.netrc:/root/.netrc:ro" )
        auth_source="~/.netrc"
    else
        die "credentials required: NEXUS_USER/NEXUS_PASSWORD, .env, or ~/.netrc"
    fi
    log "uploading wheel ${wheel_file} → ${NEXUS_PYPI_URL} (${auth_source})"
    "$CONTAINER_TOOL" run --rm "${mounts[@]}" \
        --entrypoint twine "$BUILDER_IMAGE" \
        "${twine_args[@]}" "/dist/${wheel_file}"
    log "wheel uploaded: ${wheel_file}"
}

# ---- Stage: build the runtime image --------------------------------------
# Containerfile.runtime installs only this version's wheel into UBI.
# The build passes the version from pyproject.toml after refreshing dist/.
#------------------------------------------#
#-               Step Image               -#
#------------------------------------------#
step_image() {
    log "building runtime image $APP_IMAGE:$VERSION"
    "$CONTAINER_TOOL" build -f "$APP_DIR/container/Containerfile.runtime" \
        --build-arg "APP_VERSION=${VERSION}" \
        --build-arg "NEXUS_PYPI_SIMPLE_URL=${NEXUS_PYPI_SIMPLE_URL}" \
        --build-arg "NEXUS_PYPI_TRUSTED_HOST=${NEXUS_PYPI_TRUSTED_HOST}" \
        -t "$APP_IMAGE:$VERSION" -t "$APP_IMAGE:latest" "$APP_DIR"
}

# ---- Stage: smoke test ---------------------------------------------------
# Cheapest possible liveness check: the image must answer --version.
#------------------------------------------#
#-               Step Smoke               -#
#------------------------------------------#
step_smoke() {
    log "smoke test ($APP_IMAGE:$VERSION --version)"
    "$CONTAINER_TOOL" run --rm "$APP_IMAGE:$VERSION" --version
}

# ---- Stage: push the image to the Nexus registry -------------------------
# Registry is plain HTTP, so the runtime must trust it:
#   podman → --tls-verify=false + insecure=true in registries.conf
#   docker → registry listed in daemon.json "insecure-registries"
# Nexus admin creds double as registry creds; login is skipped when unset
# (e.g. netrc-only runs still push if the host is already logged in).
#------------------------------------------#
#-            Step Push Image             -#
#------------------------------------------#
step_push_image() {
    if [[ -n "$NEXUS_USER" && -n "$NEXUS_PASSWORD" ]]; then
        local tls_flag=()
        [[ "$CONTAINER_TOOL" == podman ]] && tls_flag=( --tls-verify=false )
        printf '%s' "$NEXUS_PASSWORD" | "$CONTAINER_TOOL" login "${tls_flag[@]}" "$REGISTRY" \
            -u "$NEXUS_USER" --password-stdin >/dev/null \
            || log "warn: registry login failed — push may fail"
    fi
    log "pushing image $APP_IMAGE:$VERSION"
    "$CONTAINER_TOOL" push "$APP_IMAGE:$VERSION"
    log "pushed image $APP_IMAGE:$VERSION"
    log "pushing image $APP_IMAGE:latest"
    "$CONTAINER_TOOL" push "$APP_IMAGE:latest"
    log "pushed image $APP_IMAGE:latest"
}
