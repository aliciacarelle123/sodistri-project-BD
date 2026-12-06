#!/usr/bin/env bash
set -Eeuo pipefail

CONTAINER_NAME="${PG_CONTAINER:-sodistri_pitr_primary}"
OUTPUT_ROOT="${1:-./backups/physical}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
OUTPUT_DIR="${OUTPUT_ROOT%/}/${STAMP}"
CONTAINER_TMP="/tmp/pg_basebackup_${STAMP}"

mkdir -p "$OUTPUT_DIR"
command -v docker >/dev/null 2>&1 || { echo "Docker est requis." >&2; exit 127; }
docker inspect "$CONTAINER_NAME" >/dev/null 2>&1 || { echo "Conteneur introuvable : $CONTAINER_NAME" >&2; exit 1; }

cleanup() { docker exec "$CONTAINER_NAME" rm -rf "$CONTAINER_TMP" >/dev/null 2>&1 || true; }
trap cleanup EXIT

docker exec "$CONTAINER_NAME" rm -rf "$CONTAINER_TMP"
docker exec "$CONTAINER_NAME" mkdir -p "$CONTAINER_TMP"
docker exec "$CONTAINER_NAME" pg_basebackup \
  --pgdata="$CONTAINER_TMP" \
  --format=plain \
  --wal-method=stream \
  --checkpoint=fast \
  --progress \
  --username=admin

docker exec "$CONTAINER_NAME" tar -C "$CONTAINER_TMP" -czf - . > "$OUTPUT_DIR/base.tar.gz"
sha256sum "$OUTPUT_DIR/base.tar.gz" > "$OUTPUT_DIR/SHA256SUMS"
cat > "$OUTPUT_DIR/manifest.txt" <<EOF
backup_type=physical_pg_basebackup
created_at_utc=$STAMP
container=$CONTAINER_NAME
wal_method=stream
archive_mode=on_expected
archive_file=base.tar.gz
EOF

echo "Sauvegarde physique créée : $OUTPUT_DIR"
cat "$OUTPUT_DIR/SHA256SUMS"
