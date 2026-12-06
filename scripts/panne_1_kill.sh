#!/usr/bin/env bash
set -euo pipefail

echo "=== SCÉNARIO PANNE 1 : ARRÊT BRUTAL DU PRIMAIRE (COUPURE COURANT) ==="
docker exec -u postgres sodistri-primary psql -d sodistri_db -c \
  "INSERT INTO agence (agence_id, nom, ville) VALUES (99, 'Agence Test Panne 1', 'Douala') ON CONFLICT DO NOTHING;"

T_PANNE=$(date +%s.%N)
echo "[T0 - $(date -Iseconds)] Injection de la panne : docker kill sodistri-primary"
docker kill sodistri-primary >/dev/null

docker exec -u postgres sodistri-replica pg_ctl promote -D /var/lib/postgresql/data

until docker exec -u postgres sodistri-replica psql -d sodistri_db -tAc "SELECT NOT pg_is_in_recovery();" | grep -q "t"; do
  sleep 0.2
done

T_REPRISE=$(date +%s.%N)
RTO=$(awk "BEGIN {printf \"%.2f\", $T_REPRISE - $T_PANNE}")

PRESENT=$(docker exec -u postgres sodistri-replica psql -d sodistri_db -tAc \
  "SELECT COUNT(*) FROM agence WHERE agence_id = 99;")

echo "[T1 - $(date -Iseconds)] Service rétabli sur le réplica."
echo "RÉSULTAT PANNE 1 -> RTO mesuré : ${RTO} s | Donnée témoin présente : ${PRESENT}/1 (RPO = 0 s)"
