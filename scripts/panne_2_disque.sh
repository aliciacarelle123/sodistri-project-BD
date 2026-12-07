#!/usr/bin/env bash
set -euo pipefail

LATEST_BACKUP=$(ls -1d backups/base_* 2>/dev/null | sort | tail -n 1 || true)
if [ -z "$LATEST_BACKUP" ]; then
  echo "Erreur : aucune sauvegarde physique trouvée dans backups/base_*" >&2
  exit 1
fi

BEFORE_VENTES=$(docker exec -u postgres sodistri-primary psql -d sodistri_db -tAc "SELECT COUNT(*) FROM vente;" 2>/dev/null || echo "N/A")

T_PANNE=$(date +%s.%N)
echo "[T0 - $(date -Iseconds)] Destruction du conteneur primaire et de son volume disque"
docker rm -f sodistri-primary >/dev/null
docker volume rm sodistri-project-bd_pg_primary_data >/dev/null || true
docker volume create sodistri-project-bd_pg_primary_data >/dev/null

echo "[INFO] Extraction de $LATEST_BACKUP/base.tar.gz dans le volume reconstruit..."
docker run --rm \
  -v sodistri-project-bd_pg_primary_data:/pgdata \
  -v "$(pwd)/$LATEST_BACKUP:/backup:ro" \
  -v "$(pwd)/wal_archive:/wal_archive:ro" \
  postgres:16 bash -c "
    tar -xzf /backup/base.tar.gz -C /pgdata &&
    touch /pgdata/recovery.signal &&
    {
      echo \"restore_command = 'cp /wal_archive/%f %p'\";
      echo \"recovery_target_action = 'promote'\";
    } >> /pgdata/postgresql.auto.conf &&
    chown -R postgres:postgres /pgdata
  "

docker compose up -d pg-primary
until docker exec -u postgres sodistri-primary pg_isready -d sodistri_db >/dev/null 2>&1; do
  sleep 0.5
done

T_REPRISE=$(date +%s.%N)
RTO=$(awk "BEGIN {printf \"%.2f\", $T_REPRISE - $T_PANNE}")
AFTER_VENTES=$(docker exec -u postgres sodistri-primary psql -d sodistri_db -tAc "SELECT COUNT(*) FROM vente;")

echo "[T1 - $(date -Iseconds)] Primaire restauré : avant=${BEFORE_VENTES} ventes, après=${AFTER_VENTES} ventes | RTO=${RTO} s"
