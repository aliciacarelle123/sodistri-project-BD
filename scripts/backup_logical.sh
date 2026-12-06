#!/usr/bin/env bash
set -Eeuo pipefail

CONTAINER_NAME="${PG_CONTAINER:-sodistri_primary}"
DB_NAME="${PGDATABASE:-sodistri}"
DB_USER="${PGUSER:-admin}"
OUTPUT_ROOT="${1:-./backups}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUTPUT_DIR="${OUTPUT_ROOT%/}/${STAMP}"

mkdir -p "$OUTPUT_DIR"

command -v docker >/dev/null 2>&1 || {
  echo "Erreur : Docker est requis pour exécuter cette sauvegarde." >&2
  exit 127
}
docker inspect "$CONTAINER_NAME" >/dev/null 2>&1 || {
  echo "Erreur : conteneur introuvable : $CONTAINER_NAME" >&2
  exit 1
}

printf 'Sauvegarde de %s/%s depuis %s\n' "$DB_NAME" "$DB_USER" "$CONTAINER_NAME"

docker exec "$CONTAINER_NAME" pg_dump \
  --format=custom \
  --no-owner \
  --no-acl \
  --verbose \
  --username="$DB_USER" \
  --dbname="$DB_NAME" > "$OUTPUT_DIR/${DB_NAME}.dump"

docker exec "$CONTAINER_NAME" pg_dumpall \
  --globals-only \
  --username="$DB_USER" > "$OUTPUT_DIR/globals.sql"

cat > "$OUTPUT_DIR/manifest.txt" <<EOF
backup_type=logical_custom_format
created_at_utc=$STAMP
container=$CONTAINER_NAME
database=$DB_NAME
user=$DB_USER
postgres_version=$(docker exec "$CONTAINER_NAME" postgres --version | tr -d '\r')
dump_file=${DB_NAME}.dump
globals_file=globals.sql
EOF

sha256sum "$OUTPUT_DIR/${DB_NAME}.dump" "$OUTPUT_DIR/globals.sql" > "$OUTPUT_DIR/SHA256SUMS"

echo "Sauvegarde créée : $OUTPUT_DIR"
cat "$OUTPUT_DIR/SHA256SUMS"
