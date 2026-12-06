# Améliorations techniques ajoutées

Les ajouts suivants complètent le projet sans modifier les mots de passe déjà utilisés dans les fichiers Docker.

## Intégrité métier

`sql/08_integrite_metier.sql` installe des triggers qui vérifient l'agence du vendeur, la présence de lignes et le total d'une vente, ainsi que la cohérence des paiements. Les contrôles différés sont évalués au `COMMIT`, ce qui permet de créer une vente, ses lignes et son paiement dans une même transaction.

## Gestion transactionnelle du stock

La fonction `enregistrer_mouvement_stock(...)` verrouille le stock avec `FOR UPDATE`, vérifie la quantité disponible, met à jour `stock_agence` et écrit le mouvement dans la même transaction.

Exemple :

```sql
SELECT enregistrer_mouvement_stock(2, 1, 'sortie', 3, 'vente', 'demo-001');
```

Une erreur annule la transaction appelante et aucune mise à jour partielle ne reste en base.

`sql/08b_test_integrite_metier.sql` vérifie automatiquement trois refus attendus :

- employé rattaché à une autre agence ;
- sortie supérieure au stock disponible ;
- vente sans ligne.

Les erreurs sont interceptées dans des sous-transactions et les données de test ne sont pas conservées.

## Synchronisation et conflits

`sql/09_simulation_conflit.sql` simule deux versions différentes d'un client, crée une entrée dans `conflit_sync`, applique une résolution avec priorité au siège, puis annule la démonstration avec `ROLLBACK`.

## Tests globaux

Depuis la racine :

```bash
chmod +x scripts/run_tests.sh
./scripts/run_tests.sh ./results
```

Les résultats sont écrits dans `results/`. Les contrôles critiques `C2` à `C8` du fichier `controles.log` doivent être égaux à zéro. La sauvegarde/restauration reste séparée car elle modifie la base cible et nécessite une confirmation explicite.

## Rôles PostgreSQL

`sql/10_roles.sql` crée quatre rôles fonctionnels sans login :

- `sodistri_lecture` : consultation ;
- `sodistri_agence` : consultation et opérations métier ;
- `sodistri_direction` : consultation globale ;
- `sodistri_admin` : administration fonctionnelle.

Les mots de passe de `docker-compose.yml` et de la réplication ne sont pas modifiés. L'isolation stricte des lignes par agence nécessiterait une étape complémentaire avec la sécurité au niveau des lignes (RLS) et un contexte d'agence applicatif.

## Ordre conseillé

```bash
docker exec -i sodistri_primary psql -v ON_ERROR_STOP=1 -U admin -d sodistri \
  < sql/08_integrite_metier.sql

docker exec -i sodistri_primary psql -v ON_ERROR_STOP=1 -U admin -d sodistri \
  < sql/10_roles.sql

./scripts/run_tests.sh ./results
```
