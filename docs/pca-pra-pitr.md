# PCA/PRA — archivage WAL et restauration PITR

## Objectif

Cette procédure complète la sauvegarde logique et la réplication en ajoutant une sauvegarde physique PostgreSQL et l’archivage des journaux WAL. Elle permet de préparer une restauration à un instant précis, appelée PITR (*Point-in-Time Recovery*).

La configuration est destinée au laboratoire. Les secrets, volumes, droits système et politique de rétention doivent être adaptés avant une utilisation réelle.

## 1. Démarrer le laboratoire

```bash
docker compose -f docker-compose.pitr.yml up -d
```

Le serveur écoute sur le port hôte `5436`. L’archivage est activé avec `archive_mode=on`, `archive_command` et un volume séparé monté dans `/wal_archive`.

Pour repartir d’un laboratoire vierge :

```bash
docker compose -f docker-compose.pitr.yml down -v
docker compose -f docker-compose.pitr.yml up -d
```

La commande `down -v` supprime les données et les WAL archivés du laboratoire.

## 2. Contrôler l’archivage WAL

```bash
chmod +x scripts/check_wal_archive.sh
./scripts/check_wal_archive.sh
```

Le script lit `pg_stat_archiver`, force un changement de segment avec `pg_switch_wal()` et liste les fichiers présents dans `/wal_archive`. En cas d’échec, vérifier `failed_count`, les permissions du volume et le journal PostgreSQL.

## 3. Créer une sauvegarde physique

```bash
chmod +x scripts/backup_physical.sh
./scripts/backup_physical.sh ./backups/physical
```

Le script utilise `pg_basebackup` avec `--wal-method=stream`, compresse le répertoire de base et écrit un manifeste ainsi qu’une somme SHA-256. Cette sauvegarde doit être réalisée régulièrement et conservée sur un stockage séparé de la base et de l’archive WAL.

## 4. Préparer une restauration PITR

Choisir une heure UTC antérieure à l’incident et postérieure à la sauvegarde de base :

```bash
chmod +x scripts/prepare_pitr_restore.sh
./scripts/prepare_pitr_restore.sh \
  ./backups/physical/<horodatage> \
  '2026-12-06 15:59:00+00' \
  ./pitr-restore/data
```

Le script :

1. vérifie la somme SHA-256 de la sauvegarde physique ;
2. extrait la base dans un répertoire vierge ;
3. crée `recovery.signal` ;
4. configure `restore_command` pour lire `/wal_archive` ;
5. configure `recovery_target_time` et la promotion automatique.

Le répertoire `./pitr-restore/data` doit être monté comme `PGDATA` d’un PostgreSQL 16 de restauration et l’archive WAL doit être montée comme `/wal_archive`. Au démarrage, PostgreSQL rejoue les WAL jusqu’à l’heure cible puis se promeut.

Après démarrage, vérifier :

```sql
SELECT pg_is_in_recovery();
SELECT min(date_vente), max(date_vente), count(*) FROM vente;
```

`pg_is_in_recovery()` doit devenir `false` après la promotion. Les indicateurs de volume, chiffre d’affaires et nombre de ventes doivent être comparés à l’état attendu avant incident.

## 5. Scénario de mesure RPO/RTO

1. Noter l’heure de la sauvegarde physique.
2. Créer une donnée témoin et noter son heure de validation.
3. Forcer l’archivage d’un WAL.
4. Simuler une suppression ou un arrêt brutal.
5. Choisir une cible PITR juste avant l’incident.
6. Préparer et démarrer la restauration.
7. Mesurer le temps entre le début de la restauration et la disponibilité en lecture/écriture : c’est le RTO mesuré.
8. Mesurer la dernière transaction récupérée et la quantité de données manquantes : c’est le RPO observé.
9. Conserver les journaux, commandes, tailles et horodatages hors Git.

## 6. Limites et sécurité

- Docker n’était pas disponible pendant la préparation de cette étape : l’exécution doit être validée sur une machine Docker.
- `archive_command` copie vers un volume local ; ce n’est pas une protection contre la perte de l’hôte. Utiliser un stockage distant ou un outil d’archivage fiable en production.
- Le script de démonstration utilise des mots de passe de développement.
- L’archive WAL doit être conservée au moins assez longtemps pour couvrir la dernière sauvegarde de base et la fenêtre de restauration visée.
- Ne jamais restaurer par-dessus la seule copie de production ; utiliser un serveur et des volumes dédiés.
