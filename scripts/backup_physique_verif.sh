#!/usr/bin/env bash
set -euo pipefail

TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
BACKUP_DIR="/var/lib/postgresql/backups/base_${TIMESTAMP}"

echo "=== [$(date -Iseconds)] Démarrage sauvegarde physique complète ==="
START_TS=$(date +%s)

docker exec -u postgres sodistri-primary pg_basebackup \
  -D "$BACKUP_DIR" -Ft -z -Xs -P

docker exec -u postgres sodistri-primary bash -c "
  mkdir -p ${BACKUP_DIR}_verify &&
  tar -xzf ${BACKUP_DIR}/base.tar.gz -C ${BACKUP_DIR}_verify &&
  tar -xzf ${BACKUP_DIR}/pg_wal.tar.gz -C ${BACKUP_DIR}_verify/pg_wal &&
  cp ${BACKUP_DIR}/backup_manifest ${BACKUP_DIR}_verify/backup_manifest &&
  pg_verifybackup ${BACKUP_DIR}_verify &&
  rm -rf ${BACKUP_DIR}_verify
"

END_TS=$(date +%s)
echo "=== Sauvegarde validée avec succès en $((END_TS - START_TS)) secondes : $BACKUP_DIR ==="
