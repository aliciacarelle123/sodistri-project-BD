-- Créé uniquement lors de l'initialisation d'un volume primaire vierge.
-- En production, utiliser un secret externe et une règle pg_hba restrictive.

CREATE ROLE replicator WITH REPLICATION LOGIN PASSWORD 'replica_secret';
