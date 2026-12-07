#!/usr/bin/env bash
set -euo pipefail

LATEST_BACKUP=$(ls -1d backups/base_* 2>/dev/null | sort | tail -n 1 || true)
if [ -z "$LATEST_BACKUP" ]; then
  echo "Erreur : aucune sauvegarde physique trouvée dans backups/base_*" >&2
  exit 1
fi

BEFORE_AG4=$(docker exec -u postgres sodistri-primary psql -d sodistri_db -tAc "SELECT COUNT(*) FROM vente WHERE agence_id = 4;")
TARGET_TIME=$(docker exec -u postgres sodistri-primary psql -d sodistri_db -tAc "SELECT TO_CHAR(clock_timestamp(), 'YYYY-MM-DD HH24:MI:SS.MS OF');")

sleep 1
echo "[ERREUR] Suppression accidentelle : DELETE FROM vente WHERE agence_id = 4;"
docker exec -u postgres sodistri-primary psql -d sodistri_db -c "DELETE FROM vente WHERE agence_id = 4;"
docker exec -u postgres sodistri-primary psql -d sodistri_db -c "SELECT pg_switch_wal();" >/dev/null

T_PANNE=$(date +%s.%N)
docker stop sodistri-primary >/dev/null

docker run --rm \
  -v sodistri-project-bd_pg_primary_data:/pgdata \
  -v "$(pwd)/$LATEST_BACKUP:/backup:ro" \
  -v "$(pwd)/wal_archive:/wal_archive:ro" \
  postgres:16 bash -c "
    rm -rf /pgdata/* &&
    tar -xzf /backup/base.tar.gz -C /pgdata &&
    touch /pgdata/recovery.signal &&
    {
      echo \"restore_command = 'cp /wal_archive/%f %p'\";
      echo \"recovery_target_time = '$TARGET_TIME'\";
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
AFTER_AG4=$(docker exec -u postgres sodistri-primary psql -d sodistri_db -tAc "SELECT COUNT(*) FROM vente WHERE agence_id = 4;")

echo "PITR terminé ($TARGET_TIME) : agence 4 avant=${BEFORE_AG4}, après=${AFTER_AG4} | RTO=${RTO} s"
