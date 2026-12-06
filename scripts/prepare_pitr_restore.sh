#!/usr/bin/env bash
set -Eeuo pipefail

BACKUP_DIR="${1:-}"
TARGET_TIME="${2:-}"
RESTORE_DIR="${3:-./pitr-restore/data}"

if [[ -z "$BACKUP_DIR" || -z "$TARGET_TIME" ]]; then
  echo "Usage : $0 <répertoire-pg_basebackup> <cible-UTC> [répertoire-restauration]" >&2
  echo "Exemple : $0 ./backups/physical/20261206T160000Z '2026-12-06 15:59:00+00' ./pitr-restore/data" >&2
  exit 2
fi

ARCHIVE="$BACKUP_DIR/base.tar.gz"
CHECKSUMS="$BACKUP_DIR/SHA256SUMS"
[[ -f "$ARCHIVE" ]] || { echo "Archive introuvable : $ARCHIVE" >&2; exit 1; }
[[ -f "$CHECKSUMS" ]] || { echo "SHA256SUMS introuvable : $CHECKSUMS" >&2; exit 1; }
(cd "$BACKUP_DIR" && sha256sum --check SHA256SUMS)

if [[ -e "$RESTORE_DIR/PG_VERSION" ]]; then
  echo "Le répertoire de restauration existe déjà et contient PG_VERSION : $RESTORE_DIR" >&2
  echo "Choisir un répertoire vide pour éviter d’écraser une restauration précédente." >&2
  exit 3
fi

mkdir -p "$RESTORE_DIR"
tar -xzf "$ARCHIVE" -C "$RESTORE_DIR"

cat > "$RESTORE_DIR/postgresql.auto.conf" <<'EOF'
# Généré par prepare_pitr_restore.sh pour un laboratoire PITR.
# Le répertoire /wal_archive doit être monté dans le serveur de restauration.
restore_command = 'cp /wal_archive/%f %p'
EOF
cat >> "$RESTORE_DIR/postgresql.auto.conf" <<EOF
recovery_target_time = '$TARGET_TIME'
recovery_target_action = 'promote'
EOF

touch "$RESTORE_DIR/recovery.signal"
cat > "$RESTORE_DIR/PITR-README.txt" <<EOF
Restauration préparée.
Cible UTC : $TARGET_TIME
Monter ce répertoire comme PGDATA d'un serveur PostgreSQL 16 vierge.
Monter l'archive WAL comme /wal_archive en lecture seule.
Démarrer PostgreSQL : il rejouera les WAL jusqu'à la cible puis se promouvra.
Vérifier ensuite SELECT pg_is_in_recovery(); et les données restaurées.
EOF

echo "Restauration PITR préparée dans : $RESTORE_DIR"
