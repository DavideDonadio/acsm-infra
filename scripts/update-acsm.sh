#!/usr/bin/env bash
set -euo pipefail

COMPOSE_DIR="/opt/acsm-docker"
DATA_DIR="/opt/acsm"
BACKUP_DIR="/opt/acsm-backups"
ENV_FILE="${COMPOSE_DIR}/.env"
HEALTH_URL="http://127.0.0.1:8772"

log() {
  echo "[$(date -u '+%Y-%m-%dT%H:%M:%SZ')] $*"
}

url_for_version() {
  local ver="$1"
  echo "https://dl.emperorservers.com/acsm/v${ver}/acsm_v${ver}_linux-arm64.zip"
}

version_exists() {
  curl -fsSLI "$(url_for_version "$1")" >/dev/null 2>&1
}

wait_for_health() {
  for _ in $(seq 1 15); do
    if curl -fsS -o /dev/null "${HEALTH_URL}"; then
      return 0
    fi
    sleep 2
  done
  return 1
}

if [[ -f "${ENV_FILE}" ]]; then
  # shellcheck disable=SC1090
  source "${ENV_FILE}"
fi
CURRENT_VERSION="${ACSM_VERSION:-$(docker inspect -f '{{.Config.Image}}' acsm 2>/dev/null | cut -d: -f2 || echo '2.5.0')}"

TARGET_VERSION="${1:-}"

if [[ -z "${TARGET_VERSION}" ]]; then
  IFS='.' read -r major minor patch <<< "${CURRENT_VERSION}"
  candidates=(
    "${major}.${minor}.$((patch + 1))"
    "${major}.$((minor + 1)).0"
    "$((major + 1)).0.0"
  )
  for cand in "${candidates[@]}"; do
    if version_exists "${cand}"; then
      TARGET_VERSION="${cand}"
      break
    fi
  done
fi

if [[ -z "${TARGET_VERSION}" ]]; then
  log "ACSM is up to date (v${CURRENT_VERSION})."
  exit 0
fi

if [[ "${TARGET_VERSION}" == "${CURRENT_VERSION}" ]]; then
  log "ACSM is already at v${TARGET_VERSION}."
  exit 0
fi

if ! version_exists "${TARGET_VERSION}"; then
  log "ERROR: Download not found for ACSM v${TARGET_VERSION}."
  exit 1
fi

log "Updating ACSM from v${CURRENT_VERSION} to v${TARGET_VERSION}..."

mkdir -p "${BACKUP_DIR}"
backup_file="${BACKUP_DIR}/acsm-${CURRENT_VERSION}-$(date -u '+%Y%m%d%H%M%S').tar.gz"
tar -czf "${backup_file}" -C "${DATA_DIR}" config.yml ACSM.License server_manager.db
ls -1t "${BACKUP_DIR}"/acsm-*.tar.gz 2>/dev/null | tail -n +4 | xargs -r rm -f
log "Backup saved to ${backup_file}."

echo "ACSM_VERSION=${TARGET_VERSION}" > "${ENV_FILE}"
if docker compose -f "${COMPOSE_DIR}/docker-compose.yml" up -d --build && wait_for_health; then
  log "ACSM successfully updated to v${TARGET_VERSION}."
  exit 0
fi

log "ERROR: Healthcheck failed on v${TARGET_VERSION}; rolling back to v${CURRENT_VERSION}..."
echo "ACSM_VERSION=${CURRENT_VERSION}" > "${ENV_FILE}"
docker compose -f "${COMPOSE_DIR}/docker-compose.yml" up -d
exit 1
