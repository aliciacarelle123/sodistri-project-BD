# PCA/PRA — réplication PostgreSQL primaire/réplica

## Objectif

Cette configuration met en place une réplication physique PostgreSQL 16 en streaming : `primary` accepte les écritures et `replica` reçoit et rejoue les WAL en mode lecture seule. Elle sert de démonstration pour le PCA/PRA ; les secrets et les règles réseau doivent être durcis avant toute utilisation réelle.

## Démarrage de la démonstration

La configuration est séparée du Compose de développement afin de ne pas mélanger les volumes :

```bash
docker compose -f docker-compose.replication.yml up -d
```

Le primaire écoute sur le port hôte `5434` et le réplica sur `5435`. Le réplica est initialisé par `pg_basebackup` au premier démarrage de son volume, puis démarre avec `standby.signal` et `primary_conninfo`.

Pour repartir de volumes vierges uniquement dans l’environnement de test :

```bash
docker compose -f docker-compose.replication.yml down -v
docker compose -f docker-compose.replication.yml up -d
```

La suppression des volumes détruit les données de démonstration.

## Contrôle de synchronisation

```bash
chmod +x scripts/check_replication.sh
./scripts/check_replication.sh
```

Le contrôle vérifie :

- la présence d’une connexion dans `pg_stat_replication` sur le primaire ;
- `pg_is_in_recovery()` sur le réplica ;
- les positions WAL reçues et rejouées ;
- le retard estimé en octets.

Une réplication saine doit afficher un état `streaming` côté primaire et `in_recovery = true` côté réplica.

## Test fonctionnel

1. Créer une ligne ou exécuter une transaction sur le primaire.
2. Attendre que l’état soit `streaming`.
3. Lire la donnée depuis le réplica.
4. Vérifier que les écritures directes sur le réplica sont refusées.
5. Enregistrer les positions WAL et le délai observé.

Exemples :

```bash
docker exec -it sodistri_primary_repl psql -U admin -d sodistri

docker exec -it sodistri_replica psql -U admin -d sodistri -c \
  "SELECT pg_is_in_recovery(), pg_last_wal_replay_lsn();"
```

## Promotion lors d’une panne

La promotion doit être exécutée seulement après décision d’exploitation, afin d’éviter un split-brain. En démonstration :

```bash
docker exec sodistri_replica pg_ctl promote -D /var/lib/postgresql/data
```

Après promotion, vérifier que `pg_is_in_recovery()` devient `false`, puis reconfigurer l’application vers le nouveau primaire. Le retour de l’ancien primaire nécessite une resynchronisation complète ou `pg_rewind` selon l’état des WAL.

## Limites actuelles

- Docker n’était pas disponible dans l’environnement de développement de cette étape : la configuration n’a pas été exécutée ici.
- Les mots de passe sont des valeurs de démonstration et doivent être remplacés par des secrets externes.
- Le réseau de réplication est ouvert à `0.0.0.0/0` uniquement pour faciliter le laboratoire ; il doit être limité à l’adresse du réplica.
- Il n’y a pas encore de gestionnaire automatique de bascule, de quorum ni de fencing.
- La réplication synchrone n’est pas activée : le RPO peut donc être supérieur à zéro en cas de panne simultanée.
- L’archivage WAL, la sauvegarde physique et le PITR restent à ajouter.
