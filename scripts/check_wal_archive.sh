#!/usr/bin/env bash
set -Eeuo pipefail

CONTAINER_NAME="${PG_CONTAINER:-sodistri_pitr_primary}"
DB_USER="${PGUSER:-admin}"
DB_NAME="${PGDATABASE:-sodistri}"

command -v docker >/dev/null 2>&1 || { echo "Docker est requis." >&2; exit 127; }
docker inspect "$CONTAINER_NAME" >/dev/null 2>&1 || { echo "Conteneur introuvable : $CONTAINER_NAME" >&2; exit 1; }

echo '--- Statistiques de l’archiveur ---'
docker exec "$CONTAINER_NAME" psql \
  --username="$DB_USER" --dbname="$DB_NAME" --set=ON_ERROR_STOP=1 \
  --command="SELECT archived_count, failed_count, last_archived_wal, last_archived_time, stats_reset FROM pg_stat_archiver;"

echo '--- Déclenchement d’un changement de WAL ---'
docker exec "$CONTAINER_NAME" psql \
  --username="$DB_USER" --dbname="$DB_NAME" --set=ON_ERROR_STOP=1 \
  --command="SELECT pg_switch_wal() AS switched_to;"

echo 'Attente de l’archivage du segment...'
sleep 2

docker exec "$CONTAINER_NAME" bash -ceu 'find /wal_archive -maxdepth 1 -type f -printf "%f %s bytes\\n" | sort | tail -20'
