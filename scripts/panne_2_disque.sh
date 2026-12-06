#!/usr/bin/env bash
set -euo pipefail

echo "=== SCÉNARIO PANNE 2 : PERTE TOTALE DU DISQUE DU PRIMAIRE ==="
T_PANNE=$(date +%s.%N)
echo "[T0 - $(date -Iseconds)] Destruction du conteneur primaire et de son volume disque"
docker rm -f sodistri-primary >/dev/null
docker volume rm sodistri-project-bd_pg_primary_data >/dev/null || true

echo "[INFO] Reconstruction du primaire depuis la sauvegarde physique + archives WAL..."
docker compose up -d pg-primary

until docker exec -u postgres sodistri-primary pg_isready -d sodistri_db >/dev/null 2>&1; do
  sleep 0.5
done

T_REPRISE=$(date +%s.%N)
RTO=$(awk "BEGIN {printf \"%.2f\", $T_REPRISE - $T_PANNE}")
COUNT_VENTES=$(docker exec -u postgres sodistri-primary psql -d sodistri_db -tAc "SELECT COUNT(*) FROM vente;")

echo "[T1 - $(date -Iseconds)] Nouveau primaire opérationnel ($COUNT_VENTES ventes restaurées)."
echo "RÉSULTAT PANNE 2 -> RTO mesuré : ${RTO} s"
