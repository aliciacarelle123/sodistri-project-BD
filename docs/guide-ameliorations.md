# Guide des améliorations techniques — Sodistri Littoral

Ce document décrit les cinq améliorations ajoutées au projet sans modifier les mots de passe déjà présents dans les configurations Docker.

## 1. Pré-requis

Le conteneur PostgreSQL principal doit être démarré et les données doivent déjà être chargées :

```bash
docker compose up -d

docker exec -i sodistri_primary psql \
  -v ON_ERROR_STOP=1 -U admin -d sodistri < sql/01_tables.sql

docker exec -i sodistri_primary psql \
  -v ON_ERROR_STOP=1 -U admin -d sodistri < sql/02_donnees.sql
```

Les améliorations sont installées après `02_donnees.sql` afin de ne pas perturber la génération initiale des données fictives.

## 2. Intégrité métier

### Fichier concerné

```text
sql/08_integrite_metier.sql
```

### Protections installées

Le script installe plusieurs fonctions et triggers PostgreSQL :

- `fn_verifier_agence_employe_vente()` : empêche un employé de saisir une vente pour une autre agence ;
- `fn_verifier_vente_complete()` : vérifie qu’une vente possède des lignes et que son montant correspond aux lignes ;
- `fn_verifier_paiements_vente()` : vérifie le montant payé, les ventes annulées et les paiements excédentaires ;
- `enregistrer_mouvement_stock(...)` : procède à une mise à jour transactionnelle du stock.

Les contrôles liés à une vente sont différés jusqu’au `COMMIT`. Cela permet de créer une vente, ses lignes et son paiement dans la même transaction sans être bloqué par un état intermédiaire.

### Installation

```bash
docker exec -i sodistri_primary psql \
  -v ON_ERROR_STOP=1 -U admin -d sodistri \
  < sql/08_integrite_metier.sql
```

### Exemple de vente valide

```sql
BEGIN;

WITH contexte AS (
    SELECT s.agence_id, s.produit_id, e.employe_id,
           p.prix_unitaire
    FROM stock_agence s
    JOIN produit p ON p.produit_id = s.produit_id
    JOIN employe e ON e.agence_id = s.agence_id
                        AND e.role = 'vendeur'
    ORDER BY s.agence_id, s.produit_id, e.employe_id
    LIMIT 1
), nouvelle_vente AS (
    INSERT INTO vente (agence_id, employe_id, montant_total, statut)
    SELECT agence_id, employe_id, prix_unitaire, 'en_cours'
    FROM contexte
    RETURNING agence_id, vente_id
)
INSERT INTO ligne_vente (
    agence_id, vente_id, numero_ligne, produit_id,
    quantite, prix_unitaire
)
SELECT n.agence_id, n.vente_id, 1, c.produit_id, 1, c.prix_unitaire
FROM nouvelle_vente n
JOIN contexte c ON c.agence_id = n.agence_id;

COMMIT;
```

### Test d’une erreur

Une vente saisie avec un employé d’une autre agence est refusée immédiatement. Une vente sans ligne est refusée au moment du contrôle différé ou du `COMMIT`.

```bash
docker exec -i sodistri_primary psql \
  -v ON_ERROR_STOP=1 -U admin -d sodistri \
  < sql/08b_test_integrite_metier.sql
```

Les messages attendus contiennent notamment :

```text
TEST OK : employe d'une autre agence refuse
TEST OK : sortie superieure au stock refusee
TEST OK : vente sans ligne refusee
```

## 3. Gestion transactionnelle du stock

### Fonction disponible

```sql
enregistrer_mouvement_stock(
    p_agence_id,
    p_produit_id,
    p_type,
    p_quantite,
    p_reference_type,
    p_reference_id
)
```

### Fonctionnement

La fonction :

1. vérifie le type et la quantité ;
2. verrouille la ligne de stock avec `FOR UPDATE` ;
3. calcule le nouveau stock ;
4. refuse une sortie qui rendrait le stock négatif ;
5. met à jour `stock_agence` ;
6. insère le mouvement dans `mouvement_stock` ;
7. retourne l’UUID du mouvement créé.

### Exemple d’entrée de stock

```sql
BEGIN;

SELECT enregistrer_mouvement_stock(
    2,
    1,
    'entree',
    20,
    'approvisionnement',
    'appro-demo-001'
);

COMMIT;
```

### Exemple de sortie de stock

```sql
BEGIN;

SELECT enregistrer_mouvement_stock(
    2,
    1,
    'sortie',
    3,
    'vente',
    'vente-demo-001'
);

COMMIT;
```

En cas d’erreur, il faut annuler la transaction :

```sql
ROLLBACK;
```

## 4. Simulation d’un conflit de synchronisation

### Fichier concerné

```text
sql/09_simulation_conflit.sql
```

### Scénario

Le script simule deux versions différentes d’un même client :

- l’agence modifie le nom localement alors qu’elle est déconnectée ;
- le siège modifie également le nom ;
- les deux versions sont comparées ;
- le conflit est ajouté dans `conflit_sync` ;
- la version du siège est choisie ;
- la transaction est finalement annulée avec `ROLLBACK`.

Le `ROLLBACK` est volontaire : il permet de démontrer toute la procédure sans modifier les données permanentes du projet.

### Exécution

```bash
docker exec -i sodistri_primary psql \
  -v ON_ERROR_STOP=1 -U admin -d sodistri \
  < sql/09_simulation_conflit.sql
```

Le résultat attendu contient une étape de détection :

```text
conflit_detecte
```

Puis une résolution :

```text
siege
```

Enfin :

```text
simulation_conflit_terminee
ROLLBACK : les donnees de demonstration restent inchangees
```

## 5. Rôles PostgreSQL

### Fichier concerné

```text
sql/10_roles.sql
```

### Rôles créés

| Rôle | Fonction |
|---|---|
| `sodistri_lecture` | Consultation des données |
| `sodistri_agence` | Consultation et opérations métier |
| `sodistri_direction` | Consultation globale pour le pilotage |
| `sodistri_admin` | Administration fonctionnelle et droits DML |

Ces rôles sont des rôles de groupe `NOLOGIN`. Ils ne remplacent pas l’utilisateur `admin` du Docker Compose et ne modifient aucun mot de passe existant.

### Installation

```bash
docker exec -i sodistri_primary psql \
  -v ON_ERROR_STOP=1 -U admin -d sodistri \
  < sql/10_roles.sql
```

### Vérification

```sql
SELECT rolname, rolsuper, rolcreaterole, rolcanlogin
FROM pg_roles
WHERE rolname LIKE 'sodistri_%'
ORDER BY rolname;
```

Les rôles fonctionnels sont volontairement généraux. Une isolation stricte des lignes par agence nécessiterait l’ajout de la sécurité au niveau des lignes PostgreSQL (`Row-Level Security`) et un contexte d’agence fourni par l’application.

## 6. Exécution globale

Le script global rassemble les validations non destructives :

```bash
chmod +x scripts/run_tests.sh
./scripts/run_tests.sh ./results
```

Les fichiers suivants sont produits :

```text
results/
├── controles.log
├── requetes_metier.log
├── transactions.log
├── optimisation.log
├── partitionnement.log
├── integrite_metier.log
├── tests_integrite_metier.log
├── roles.log
├── simulation_conflit.log
└── README.txt
```

Le script ne lance pas automatiquement la restauration, car celle-ci remplace les objets de la base cible et nécessite une confirmation explicite.

## 7. Ordre recommandé pour la démonstration

1. Démarrer le conteneur PostgreSQL.
2. Charger le schéma et les données fictives.
3. Installer `08_integrite_metier.sql`.
4. Installer `10_roles.sql`.
5. Exécuter `08b_test_integrite_metier.sql`.
6. Exécuter `09_simulation_conflit.sql`.
7. Lancer `scripts/run_tests.sh`.
8. Présenter les logs conservés dans `results/`.

## 8. Limites connues

Ces améliorations ne mettent pas encore en place :

- l’isolation RLS complète par agence ;
- la restauration PITR ;
- l’archivage WAL ;
- la bascule automatique du réplica ;
- la résolution automatique des conflits en production.

Ces éléments restent des évolutions du PCA/PRA complet et sont déjà identifiés dans la documentation existante.
