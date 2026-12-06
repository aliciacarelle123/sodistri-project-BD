#!/usr/bin/env bash
set -euo pipefail

echo "=== SCÉNARIO PANNE 3 : SUPPRESSION ACCIDENTELLE & PITR ==="
BEFORE_COUNT=$(docker exec -u postgres sodistri-primary psql -d sodistri_db -tAc "SELECT COUNT(*) FROM vente;")
TARGET_TIME=$(docker exec -u postgres sodistri-primary psql -d sodistri_db -tAc "SELECT TO_CHAR(NOW(), 'YYYY-MM-DD HH24:MI:SS.MS OF');")

echo "Avant erreur : $BEFORE_COUNT ventes. Point de restauration cible : $TARGET_TIME"
sleep 2

echo "[T0] Exécution d'une suppression accidentelle : DELETE FROM vente WHERE agence_id = 4;"
docker exec -u postgres sodistri-primary psql -d sodistri_db -c "DELETE FROM vente WHERE agence_id = 4;"
docker exec -u postgres sodistri-primary psql -d sodistri_db -c "SELECT pg_switch_wal();" >/dev/null

AFTER_DELETE=$(docker exec -u postgres sodistri-primary psql -d sodistri_db -tAc "SELECT COUNT(*) FROM vente;")
echo "Après erreur : $AFTER_DELETE ventes restantes."
echo "Point cible enregistré pour recovery_target_time = '$TARGET_TIME'"
