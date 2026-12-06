# PCA/PRA — sauvegarde et restauration PostgreSQL

## 1. Objectif

Cette procédure protège la base `sodistri` contre une suppression accidentelle ou une corruption logique. Elle utilise le format custom de `pg_dump`, vérifie l’intégrité des fichiers par SHA-256 et permet une restauration contrôlée avec `pg_restore`.

Elle constitue le premier niveau du PRA. Elle ne remplace pas encore la réplication ni la restauration à un instant précis (PITR), qui nécessitent une configuration WAL et deux instances PostgreSQL.

## 2. Pré-requis

- Docker et Docker Compose installés ;
- conteneur du projet démarré avec `docker compose up -d` ;
- scripts exécutés depuis la racine du dépôt ;
- espace de stockage suffisant pour le fichier de sauvegarde.

Les scripts utilisent par défaut :

- conteneur : `sodistri_primary` ;
- base : `sodistri` ;
- utilisateur : `admin`.

Ces valeurs peuvent être remplacées par `PG_CONTAINER`, `PGDATABASE` et `PGUSER`.

## 3. Sauvegarde logique complète

```bash
chmod +x scripts/backup_logical.sh scripts/restore_logical.sh
./scripts/backup_logical.sh ./backups
```

Le script crée un répertoire horodaté contenant :

- `<base>.dump` : schéma et données au format custom PostgreSQL ;
- `globals.sql` : rôles et objets globaux ;
- `manifest.txt` : métadonnées de la sauvegarde ;
- `SHA256SUMS` : sommes de contrôle.

Les sauvegardes ne doivent pas être commitées dans Git. Elles doivent être copiées vers un stockage séparé, avec une politique de rétention documentée.

## 4. Contrôle de l’archive

```bash
cd backups/<horodatage>
sha256sum --check SHA256SUMS
cat manifest.txt
```

Une somme SHA-256 valide prouve que le fichier n’a pas été modifié depuis sa création. Elle ne prouve pas à elle seule que la sauvegarde est restaurable : une restauration de test est obligatoire.

## 5. Restauration contrôlée

La restauration remplace les objets existants de la base cible. Elle doit être effectuée sur une base de test ou pendant une fenêtre d’intervention validée.

```bash
FORCE_RESTORE=1 ./scripts/restore_logical.sh ./backups/<horodatage>
```

Le script :

1. vérifie les sommes SHA-256 ;
2. restaure les rôles globaux présents dans `globals.sql` ;
3. supprime et recrée les objets du dump avec `pg_restore --clean --if-exists` ;
4. arrête l’opération à la première erreur.

Les sauvegardes de production ne doivent jamais être restaurées sans vérification de la base cible, de la fenêtre d’intervention et du volume de données concerné.

## 6. Vérification après restauration

```bash
docker exec -i sodistri_primary psql \
  -v ON_ERROR_STOP=1 -U admin -d sodistri \
  < sql/07_verification_restauration.sql | tee restauration-verification.log
```

Les contrôles à conserver sont :

- nombre de lignes des tables principales ;
- première et dernière vente ;
- chiffre d’affaires total ;
- nombre de ventes sans ligne, qui doit être égal à zéro.

Les résultats doivent être comparés au manifeste ou aux indicateurs enregistrés avant l’incident.

## 7. Scénario de test PRA

1. Charger un jeu de données connu.
2. Exécuter la sauvegarde logique.
3. Enregistrer les volumes et le chiffre d’affaires.
4. Simuler une suppression sur une base de test.
5. Restaurer la dernière sauvegarde.
6. Exécuter `sql/07_verification_restauration.sql`.
7. Mesurer la durée de sauvegarde et de restauration.
8. Calculer le nombre de ventes récupérées et la perte éventuelle.
9. Conserver les commandes, journaux et résultats dans un dossier de preuves hors Git.

## 8. RPO et RTO provisoires

Tant que l’archivage WAL et la réplication ne sont pas configurés :

- le **RPO** est au minimum égal au temps écoulé depuis la dernière sauvegarde ;
- le **RTO** correspond à la durée de préparation d’une base cible, de transfert de l’archive et de restauration ;
- aucune valeur ne doit être annoncée sans mesure sur l’environnement de test.

## 9. Suite nécessaire pour le PRA complet

La suite du projet doit ajouter :

- une instance primaire et une instance réplica ;
- l’archivage et la conservation des WAL ;
- une sauvegarde physique avec `pg_basebackup` ;
- une restauration PITR à un instant donné ;
- une simulation d’arrêt brutal, de perte de volume et de promotion du réplica ;
- les mesures RPO/RTO obtenues lors de ces tests.
