#!/usr/bin/env bash
set -Eeuo pipefail

PRIMARY_CONTAINER="${PRIMARY_CONTAINER:-sodistri_primary_repl}"
REPLICA_CONTAINER="${REPLICA_CONTAINER:-sodistri_replica}"
DB_USER="${PGUSER:-admin}"
DB_NAME="${PGDATABASE:-sodistri}"

command -v docker >/dev/null 2>&1 || {
  echo "Erreur : Docker est requis pour ce contrôle." >&2
  exit 127
}

for container in "$PRIMARY_CONTAINER" "$REPLICA_CONTAINER"; do
  docker inspect "$container" >/dev/null 2>&1 || {
    echo "Erreur : conteneur introuvable : $container" >&2
    exit 1
  }
done

echo '--- Primaire : connexions de réplication ---'
docker exec "$PRIMARY_CONTAINER" psql \
  --username="$DB_USER" --dbname="$DB_NAME" --set=ON_ERROR_STOP=1 \
  --command="SELECT application_name, client_addr, state, sync_state, sent_lsn, write_lsn, flush_lsn, replay_lsn FROM pg_stat_replication;"

echo '--- Réplica : état WAL reçu/rejoué ---'
docker exec "$REPLICA_CONTAINER" psql \
  --username="$DB_USER" --dbname="$DB_NAME" --set=ON_ERROR_STOP=1 \
  --command="SELECT pg_is_in_recovery() AS in_recovery, pg_last_wal_receive_lsn() AS received_lsn, pg_last_wal_replay_lsn() AS replayed_lsn, pg_last_xact_replay_timestamp() AS last_replay;"

echo '--- Réplica : retard estimé ---'
docker exec "$PRIMARY_CONTAINER" psql \
  --username="$DB_USER" --dbname="$DB_NAME" --set=ON_ERROR_STOP=1 \
  --command="SELECT application_name, client_addr, state, pg_size_pretty(pg_wal_lsn_diff(sent_lsn, replay_lsn)) AS replay_lag_bytes FROM pg_stat_replication;"
