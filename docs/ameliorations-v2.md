# Synthèse des améliorations techniques

Cette page résume les améliorations ajoutées au projet. Le détail des commandes, des exemples SQL, des tests et des résultats attendus se trouve dans le [guide détaillé des améliorations](./guide-ameliorations.md).

## Ajouts réalisés

- `sql/08_integrite_metier.sql` : triggers d'intégrité métier et fonction transactionnelle de stock ;
- `sql/08b_test_integrite_metier.sql` : tests négatifs des nouvelles protections ;
- `sql/09_simulation_conflit.sql` : simulation d'un conflit agence/siège avec résolution ;
- `sql/10_roles.sql` : rôles fonctionnels PostgreSQL ;
- `scripts/run_tests.sh` : exécution globale des contrôles et démonstrations ;
- documentation inline ajoutée directement dans les fichiers SQL et Bash.

Les mots de passe déjà présents dans les configurations Docker n'ont pas été modifiés.
