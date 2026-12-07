#!/usr/bin/env bash
set -euo pipefail

echo "=== SCÉNARIO PANNE 1 : ARRÊT BRUTAL DU PRIMAIRE (COUPURE COURANT) ==="
docker exec -u postgres sodistri-primary psql -d sodistri_db -c \
  "CREATE TABLE IF NOT EXISTS test_temoin_p1 (id INT PRIMARY KEY, ts TIMESTAMPTZ DEFAULT NOW());
   TRUNCATE test_temoin_p1;
   INSERT INTO test_temoin_p1 (id) VALUES (1), (2), (3);"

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
  "SELECT COUNT(*) FROM test_temoin_p1;")

echo "[T1 - $(date -Iseconds)] Service rétabli sur le réplica."
echo "RÉSULTAT PANNE 1 -> RTO mesuré : ${RTO} s | Lignes témoins présentes sur le réplica : ${PRESENT}/3"
