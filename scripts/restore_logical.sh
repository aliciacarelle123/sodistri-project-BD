#!/usr/bin/env bash
set -Eeuo pipefail

CONTAINER_NAME="${PG_CONTAINER:-sodistri_primary}"
DB_NAME="${PGDATABASE:-sodistri}"
DB_USER="${PGUSER:-admin}"
BACKUP_DIR="${1:-}"

if [[ -z "$BACKUP_DIR" || ! -d "$BACKUP_DIR" ]]; then
  echo "Usage : $0 <répertoire-de-sauvegarde>" >&2
  exit 2
fi

DUMP_FILE="$BACKUP_DIR/${DB_NAME}.dump"
GLOBALS_FILE="$BACKUP_DIR/globals.sql"
CHECKSUM_FILE="$BACKUP_DIR/SHA256SUMS"

[[ -f "$DUMP_FILE" ]] || { echo "Dump introuvable : $DUMP_FILE" >&2; exit 1; }
[[ -f "$CHECKSUM_FILE" ]] || { echo "Fichier de checksum introuvable : $CHECKSUM_FILE" >&2; exit 1; }

command -v docker >/dev/null 2>&1 || {
  echo "Erreur : Docker est requis pour exécuter cette restauration." >&2
  exit 127
}
docker inspect "$CONTAINER_NAME" >/dev/null 2>&1 || {
  echo "Erreur : conteneur introuvable : $CONTAINER_NAME" >&2
  exit 1
}

(
  cd "$BACKUP_DIR"
  sha256sum --check SHA256SUMS
)

if [[ "${FORCE_RESTORE:-0}" != "1" ]]; then
  echo "Cette opération remplace les objets existants dans $DB_NAME."
  echo "Pour confirmer explicitement : FORCE_RESTORE=1 $0 $BACKUP_DIR" >&2
  exit 3
fi

if [[ -f "$GLOBALS_FILE" ]]; then
  docker exec -i "$CONTAINER_NAME" psql \
    --username="$DB_USER" \
    --dbname=postgres \
    --set=ON_ERROR_STOP=1 < "$GLOBALS_FILE"
fi

docker exec -i "$CONTAINER_NAME" pg_restore \
  --clean \
  --if-exists \
  --no-owner \
  --no-acl \
  --exit-on-error \
  --username="$DB_USER" \
  --dbname="$DB_NAME" < "$DUMP_FILE"

echo "Restauration terminée dans $DB_NAME."
