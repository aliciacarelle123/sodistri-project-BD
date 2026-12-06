# Sodistri Littoral — Base de données distribuée et PCA/PRA

Projet d’évaluation en groupe — **Base de données relationnelles, langage SQL et structure de données II**
Organisation fictive : **Sodistri Littoral**, réseau de distribution multi-sites au Cameroun.

> Toutes les données du projet sont fictives et générées par script. Aucune donnée personnelle réelle ne doit être utilisée.

## 1. Contexte et problématique

Sodistri Littoral exploite un siège à Douala et trois agences à Yaoundé, Bafoussam et Kribi. Les agences peuvent subir des coupures d’électricité et des interruptions de connexion. Le projet vise à assurer la disponibilité, la cohérence et la reprise des données de ventes, stocks, clients, employés et approvisionnements malgré ces incidents.

La problématique retenue est :

> Comment assurer la disponibilité et la cohérence des données d’un réseau d’agences face aux coupures de courant, aux pannes de connexion et aux défaillances matérielles, avec des moyens financiers limités ?

## 2. Technologies

- PostgreSQL 16
- Docker et Docker Compose
- SQL et outils PostgreSQL (`psql`, `pg_dump`, `pg_restore`, `EXPLAIN ANALYZE`)
- Git et GitHub

Le choix de PostgreSQL est motivé par son support des contraintes relationnelles, des transactions, du partitionnement, de la réplication, de l’archivage WAL et de la restauration à un instant donné.

## 3. Structure du dépôt

```text
.
├── docker-compose.yml
├── docker-compose.replication.yml   # Primaire + réplica en streaming
├── docker-compose.pitr.yml          # Laboratoire archivage WAL/PITR
├── docker/
│   └── replication/                 # pg_hba.conf et rôle de réplication
├── README.md
├── docs/
│   ├── conception.md               # MLD, normalisation et dictionnaire
│   ├── pca-pra-sauvegarde-restauration.md
│   ├── pca-pra-replication.md
│   ├── pca-pra-pitr.md
│   └── mcd.mmd                     # Diagramme conceptuel Mermaid
│   ├── mcd.mmd                     # Diagramme conceptuel Mermaid
│   ├── ameliorations-v2.md         # Synthèse des améliorations
│   └── guide-ameliorations.md      # Guide détaillé et commandes
├── scripts/
│   ├── backup_logical.sh            # Sauvegarde pg_dump + checksum
│   ├── backup_physical.sh           # Sauvegarde pg_basebackup
│   ├── check_replication.sh         # Contrôle primaire/réplica
│   ├── check_wal_archive.sh         # Contrôle de l’archivage WAL
│   ├── prepare_pitr_restore.sh      # Prépare une restauration à une cible
│   └── restore_logical.sh           # Restauration pg_restore contrôlée
└── sql/
    ├── 01_tables.sql                 # Schéma, clés et contraintes
    ├── 01b_test_contraintes.sql      # Tests d’intégrité dans une transaction annulée
    ├── 02_donnees.sql                # Jeu de données fictif reproductible
    ├── 02b_controles.sql             # Contrôles de cohérence et statistiques
    ├── 03_requetes_metier.sql        # 15 requêtes avancées documentées
    ├── 04_transactions.sql           # Scénarios COMMIT/ROLLBACK et concurrence
    ├── 05_optimisation.sql           # EXPLAIN ANALYZE avant/après indexation
    ├── 06_partitionnement.sql        # Expérience de partitionnement par agence
    ├── 07_verification_restauration.sql # Contrôles après restauration
    ├── 08_integrite_metier.sql      # Triggers et fonction de stock
    ├── 08b_test_integrite_metier.sql # Tests négatifs des protections
    ├── 09_simulation_conflit.sql    # Démonstration agence/siège
    └── 10_roles.sql                  # Rôles et droits PostgreSQL
```

Les scripts complémentaires sont décrits dans `docs/ameliorations-v2.md` et `docs/guide-ameliorations.md`. Le second document contient le détail des commandes, des exemples SQL et des résultats attendus.

## 4. Prérequis

Installer :

- Docker Desktop ou Docker Engine avec le plugin Compose ;
- Git ;
- environ 4 Go de mémoire disponible pour la génération du jeu de données volumineux ;
- éventuellement DBeaver ou un autre client PostgreSQL pour les démonstrations.

## 5. Démarrage de PostgreSQL

Depuis la racine du dépôt :

```bash
docker compose up -d
```

Vérifier que le conteneur est prêt :

```bash
docker compose ps
docker compose logs primary
```

Paramètres actuels de connexion :

| Paramètre | Valeur |
|---|---|
| Hôte | `localhost` |
| Port hôte | `5433` |
| Base | `sodistri` |
| Utilisateur | `admin` |
| Mot de passe | `secret` |

Connexion avec `psql` depuis le conteneur :

```bash
docker exec -it sodistri_primary psql -U admin -d sodistri
```

Connexion depuis un client installé sur la machine :

```bash
psql "postgresql://admin:secret@localhost:5433/sodistri"
```

## 6. Ordre d’exécution des scripts

Les scripts doivent être exécutés dans l’ordre suivant.

### Étape 1 — Créer le schéma

```bash
docker exec -i sodistri_primary psql -v ON_ERROR_STOP=1 -U admin -d sodistri \
  < sql/01_tables.sql
```

### Étape 2 — Tester les contraintes

Ce script affiche volontairement des erreurs pour les opérations invalides. Chaque test est protégé par un point de sauvegarde et la transaction finale est annulée : la base reste donc propre.

```bash
docker exec -i sodistri_primary psql -U admin -d sodistri \
  < sql/01b_test_contraintes.sql
```

### Étape 3 — Générer et charger les données fictives

```bash
time docker exec -i sodistri_primary psql -v ON_ERROR_STOP=1 -U admin -d sodistri \
  < sql/02_donnees.sql
```

La génération produit notamment 100 000 ventes et plusieurs centaines de milliers de lignes associées. Sa durée dépend des ressources de la machine.

### Étape 4 — Exécuter le catalogue de requêtes avancées

```bash
docker exec -i sodistri_primary psql -U admin -d sodistri \
  < sql/03_requetes_metier.sql
```

Le catalogue contient 15 besoins métier documentés : chiffre d’affaires, produits, clients, stocks, vendeurs, paiements, fournisseurs, conflits et cohérence.

### Étape 5 — Démontrer les transactions

```bash
docker exec -i sodistri_primary psql -v ON_ERROR_STOP=1 -U admin -d sodistri \
  < sql/04_transactions.sql
```

Le script présente des scénarios avec `ROLLBACK`, `COMMIT`, `SAVEPOINT` et verrouillage `SELECT ... FOR UPDATE`. Le scénario à deux sessions est décrit à la fin du fichier.

### Étape 6 — Analyser et optimiser les requêtes

```bash
docker exec -i sodistri_primary psql -v ON_ERROR_STOP=1 -U admin -d sodistri \
  < sql/05_optimisation.sql | tee optimisation.log
```

Le script analyse cinq requêtes avec `EXPLAIN (ANALYZE, BUFFERS)` avant et après la création de cinq index. Les temps réellement mesurés doivent être reportés dans le rapport d’optimisation.

### Étape 7 — Expérimenter le partitionnement par agence

```bash
docker exec -i sodistri_primary psql -v ON_ERROR_STOP=1 -U admin -d sodistri \
  < sql/06_partitionnement.sql | tee partitionnement.log
```

Le script crée une table de démonstration `vente_partitionnee`, sans modifier la table métier `vente`. Elle est partitionnée par liste sur `agence_id`, avec une partition pour Douala, Yaoundé, Bafoussam et Kribi. Les plans `EXPLAIN ANALYZE` comparent une requête locale et une requête consolidée. Les volumes et le chiffre d’affaires de la table originale et de la table partitionnée sont également contrôlés.

### Étape 8 — Sauvegarder et restaurer la base

```bash
chmod +x scripts/backup_logical.sh scripts/restore_logical.sh
./scripts/backup_logical.sh ./backups
sha256sum --check ./backups/<horodatage>/SHA256SUMS
FORCE_RESTORE=1 ./scripts/restore_logical.sh ./backups/<horodatage>
```

La procédure complète est décrite dans `docs/pca-pra-sauvegarde-restauration.md`. Les sauvegardes sont horodatées, vérifiées par SHA-256 et restaurées avec `pg_restore`. Elles ne doivent jamais être ajoutées à Git.

### Étape 9 — Démarrer et contrôler la réplication

```bash
docker compose -f docker-compose.replication.yml up -d
chmod +x scripts/check_replication.sh
./scripts/check_replication.sh
```

La procédure est détaillée dans `docs/pca-pra-replication.md`. Le réplica est initialisé avec `pg_basebackup`, puis reçoit les WAL en streaming. Le script de contrôle vérifie `pg_stat_replication`, `pg_is_in_recovery()` et le retard de replay. Cette configuration est isolée du Compose de développement et doit être testée sur une machine disposant de Docker.

### Étape 10 — Archiver les WAL et préparer un PITR

```bash
docker compose -f docker-compose.pitr.yml up -d
chmod +x scripts/check_wal_archive.sh scripts/backup_physical.sh scripts/prepare_pitr_restore.sh
./scripts/check_wal_archive.sh
./scripts/backup_physical.sh ./backups/physical
./scripts/prepare_pitr_restore.sh ./backups/physical/<horodatage> \
  '2026-12-06 15:59:00+00' ./pitr-restore/data
```

La procédure est détaillée dans `docs/pca-pra-pitr.md`. Elle couvre l’archivage WAL, la sauvegarde physique avec `pg_basebackup` et la préparation d’une restauration à une heure cible. L’exécution réelle et les mesures RPO/RTO doivent être réalisées avec Docker.

### Étape 11 — Exécuter les contrôles

```bash
docker exec -i sodistri_primary psql -U admin -d sodistri \
  < sql/02b_controles.sql
```

Les contrôles d’anomalie `C2` à `C8` doivent renvoyer `0`. Les requêtes `C9` à `C12` servent à analyser la répartition des ventes, le chiffre d’affaires et la taille des tables.

### Étape 11 — Installer les améliorations métier

Après le chargement des données, installer les protections métier et les rôles :

```bash
docker exec -i sodistri_primary psql -v ON_ERROR_STOP=1 -U admin -d sodistri \
  < sql/08_integrite_metier.sql
docker exec -i sodistri_primary psql -v ON_ERROR_STOP=1 -U admin -d sodistri \
  < sql/10_roles.sql
```

La simulation de conflit agence/siège est sans effet permanent :

```bash
docker exec -i sodistri_primary psql -v ON_ERROR_STOP=1 -U admin -d sodistri \
  < sql/09_simulation_conflit.sql
```

Pour lancer les démonstrations et conserver les sorties :

```bash
chmod +x scripts/run_tests.sh
./scripts/run_tests.sh ./results
```

## 7. Réinitialiser la base

Le script `02_donnees.sql` vide les tables avant de regénérer les données. Pour repartir d’un conteneur et d’un volume vierges :

```bash
docker compose down -v
docker compose up -d
```

> La commande `down -v` supprime définitivement les données du volume Docker local. Elle ne doit être utilisée que pour un environnement de test.

## 8. Modèle de données actuel

Le schéma comprend notamment :

- les agences et les employés ;
- les clients, fournisseurs, catégories et produits ;
- le stock par agence et le journal des mouvements ;
- les ventes, lignes de vente et paiements ;
- les approvisionnements et leurs lignes ;
- les conflits de synchronisation entre une agence et le siège.

Les identifiants UUID des clients, ventes et mouvements permettent de créer des enregistrements hors connexion avec un risque réduit de collision lors de la resynchronisation.

## 9. Feuille de route du projet

Les travaux prévus conformément au sujet d’évaluation sont :

1. compléter le MCD, le MLD et le dictionnaire de données ;
2. ajouter au moins 15 requêtes métier avancées documentées — réalisé dans `sql/03_requetes_metier.sql` ;
3. démontrer des transactions, des `COMMIT`/`ROLLBACK` et un scénario de concurrence — réalisé dans `sql/04_transactions.sql` ;
4. ajouter des index et comparer les plans `EXPLAIN ANALYZE` avant/après optimisation — script initial dans `sql/05_optimisation.sql` ;
5. expérimenter le partitionnement des ventes par agence — script livré dans `sql/06_partitionnement.sql` ;
6. mettre en place deux instances PostgreSQL avec réplication primaire/réplica — configuration Docker et contrôle livrés ; test réel et bascule à valider ;
7. définir et tester les sauvegardes complètes, incrémentales ou différentielles et l’archivage WAL — sauvegardes logique/physique et configuration WAL livrées ; test réel à valider ;
8. simuler un arrêt brutal, une perte de disque et une suppression accidentelle ;
9. tester une restauration classique et une restauration à un instant donné — restauration logique livrée ; préparation PITR livrée ; test réel à valider ;
10. documenter la resynchronisation d’une agence déconnectée et la résolution des conflits ;
11. créer des profils PostgreSQL avec des droits distincts ;
12. rédiger le PCA/PRA, le rapport final et le support de soutenance.

## 10. PCA/PRA : indicateurs à mesurer

Les tests devront documenter au minimum :

- **RPO** : quantité maximale de données acceptable à perdre ;
- **RTO** : durée maximale acceptable avant reprise du service ;
- durée de sauvegarde ;
- taille de la sauvegarde ;
- durée de restauration ;
- dernier point de récupération disponible ;
- nombre de transactions ou ventes récupérées après chaque incident.

Les preuves de test seront conservées dans un dossier dédié avec les journaux, résultats SQL et captures nécessaires.

## 11. Sécurité et données

Les données de ce dépôt sont fictives. Les mots de passe présents dans `docker-compose.yml` sont réservés au développement local et ne doivent jamais être réutilisés en production.

Les secrets de production, fichiers `.env`, sauvegardes et données personnelles réelles ne doivent pas être commités dans GitHub.

## 12. Contribution et traçabilité

Chaque membre doit travailler sur une branche ou des commits identifiables et décrire sa contribution. Avant toute fusion :

```bash
git status
git log --oneline --decorate --all
```

Les modifications doivent être testées localement avant leur publication sur GitHub.

## 13. Déclaration d’utilisation de l’IA

L’utilisation éventuelle d’un outil d’intelligence artificielle doit être déclarée dans le rapport final, en précisant :

- l’outil utilisé ;
- les tâches pour lesquelles il a servi d’assistance ;
- les vérifications réalisées par le groupe ;
- la responsabilité du groupe sur chaque script et résultat.

## 14. Arrêt de l’environnement

```bash
docker compose down
```

Cette commande arrête les conteneurs sans supprimer le volume de données. Pour supprimer également le volume de test, utiliser `docker compose down -v` avec précaution.
