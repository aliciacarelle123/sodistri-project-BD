# Support de Soutenance (15 Diapositives Max — 15 min Oral + 5 min Démo)
1. **Slide 1 :** Page de titre — Projet 10 : Continuité de service multi-sites pour Sodistri Littoral (Groupe de 5).
2. **Slide 2 :** Contexte métier et problématique (Douala, Yaoundé, Bafoussam, Kribi : coupures, budget limité, perte de données).
3. **Slide 3 :** Objectifs mesurables (SLA RPO/RTO cibles) et périmètre retenu.
4. **Slide 4 :** Justification du choix de PostgreSQL 16 (Open-Source, Streaming Replication, PITR, Partitionnement).
5. **Slide 5 :** Architecture logique des données (MCD/MLD 14 tables en 3FN, clés UUID + composites).
6. **Slide 6 :** Intégrité métier et sécurité (Contraintes, Triggers stock/audit, Rôles `GRANT`/`REVOKE` et Row-Level Security).
7. **Slide 7 :** Exploitation avancée (Aperçu des 15 requêtes métier, CTE, fonctions de fenêtre, vues consolidées).
8. **Slide 8 :** Optimisation des performances (Partitionnement par agence, index B+ et gains `EXPLAIN ANALYZE` chiffrés).
9. **Slide 9 :** Architecture haute disponibilité unifiée (Primaire Douala + Archivage WAL + Réplica chaud + Instance Agence).
10. **Slide 10 :** Stratégie de sauvegarde 3-2-1 adaptée (`pg_basebackup` + WAL continu + vérification `pg_verifybackup`).
11. **Slide 11 :** Simulation des 3 scénarios de pannes (Arrêt brutal, Perte disque, Suppression accidentelle + PITR).
12. **Slide 12 :** Tableau comparatif des RPO et RTO mesurés (Résultats réels vs Cibles).
13. **Slide 13 :** Résilience hors-ligne (Mode déconnecté en agence, resynchronisation transactionnelle et gestion des conflits).
14. **Slide 14 :** Bilan critique, limites et perspectives (Ce qui fonctionne, difficultés rencontrées, évolutions).
15. **Slide 15 :** Conclusion et lancement de la démonstration en direct (5 min : bascule réplica / PITR / synchro).
