-- =====================================================================
-- Projet 10 : Sodistri Littoral (PCA/PRA)
-- Fichier  : 05_optimisation.sql
-- Role     : analyser 5 requetes avant/apres creation d'index
-- Prerequis: 01_tables.sql et 02_donnees.sql executes
--
-- Utilisation : executer le script dans psql et conserver la sortie dans
-- un fichier pour le rapport d'optimisation :
--   psql ... -f 05_optimisation.sql | tee optimisation.log
--
-- Les temps exacts dependent de la machine et doivent etre reportes dans
-- le tableau du rapport avec les sorties EXPLAIN ANALYZE.
-- =====================================================================

\timing on
\set ON_ERROR_STOP on

ANALYZE;

-- ---------------------------------------------------------------------
-- ETAT INITIAL : plans avant indexation
-- ---------------------------------------------------------------------
SELECT 'AVANT INDEX - Q1 ventes par agence et periode' AS analyse;
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT agence_id, date_trunc('month', date_vente)::date AS mois,
       sum(montant_total) AS ca
FROM vente
WHERE agence_id = 2
  AND date_vente >= now() - interval '12 months'
  AND statut = 'payee'
GROUP BY agence_id, date_trunc('month', date_vente);

SELECT 'AVANT INDEX - Q2 lignes par produit' AS analyse;
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT l.produit_id, sum(l.quantite) AS quantite,
       sum(l.quantite * l.prix_unitaire) AS ca
FROM ligne_vente l
JOIN vente v ON v.agence_id = l.agence_id AND v.vente_id = l.vente_id
WHERE l.produit_id = 42
  AND v.statut = 'payee'
GROUP BY l.produit_id;

SELECT 'AVANT INDEX - Q3 mouvements stock d une agence' AS analyse;
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT produit_id, type, quantite, date_mouvement
FROM mouvement_stock
WHERE agence_id = 3
  AND date_mouvement >= now() - interval '90 days'
ORDER BY date_mouvement DESC;

SELECT 'AVANT INDEX - Q4 ventes recentes par client' AS analyse;
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT v.vente_id, v.date_vente, v.montant_total
FROM vente v
WHERE v.client_id = (SELECT client_id FROM client ORDER BY client_id LIMIT 1)
  AND v.date_vente >= now() - interval '180 days'
ORDER BY v.date_vente DESC;

SELECT 'AVANT INDEX - Q5 approvisionnements par fournisseur et statut' AS analyse;
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT a.appro_id, a.date_commande, a.date_reception, a.statut
FROM approvisionnement a
WHERE a.fournisseur_id = 25
  AND a.statut = 'recue'
ORDER BY a.date_commande DESC;

-- ---------------------------------------------------------------------
-- INDEX : choix et justification
-- ---------------------------------------------------------------------
-- Q1 : filtre agence/statut puis intervalle temporel.
CREATE INDEX IF NOT EXISTS idx_vente_agence_statut_date
    ON vente (agence_id, statut, date_vente);

-- Q2 : jointure composite vers l'entete et filtre produit.
CREATE INDEX IF NOT EXISTS idx_ligne_vente_produit_vente
    ON ligne_vente (produit_id, agence_id, vente_id);

-- Q3 : lecture locale des mouvements dans l'ordre temporel.
CREATE INDEX IF NOT EXISTS idx_mouvement_agence_date
    ON mouvement_stock (agence_id, date_mouvement DESC);

-- Q4 : recherche d'un client et parcours des ventes recentes.
CREATE INDEX IF NOT EXISTS idx_vente_client_date
    ON vente (client_id, date_vente DESC);

-- Q5 : recherche des commandes d'un fournisseur par statut et date.
CREATE INDEX IF NOT EXISTS idx_appro_fournisseur_statut_date
    ON approvisionnement (fournisseur_id, statut, date_commande DESC);

ANALYZE vente;
ANALYZE ligne_vente;
ANALYZE mouvement_stock;
ANALYZE approvisionnement;

-- ---------------------------------------------------------------------
-- ETAT OPTIMISE : mêmes plans après indexation
-- ---------------------------------------------------------------------
SELECT 'APRES INDEX - Q1 ventes par agence et periode' AS analyse;
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT agence_id, date_trunc('month', date_vente)::date AS mois,
       sum(montant_total) AS ca
FROM vente
WHERE agence_id = 2
  AND date_vente >= now() - interval '12 months'
  AND statut = 'payee'
GROUP BY agence_id, date_trunc('month', date_vente);

SELECT 'APRES INDEX - Q2 lignes par produit' AS analyse;
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT l.produit_id, sum(l.quantite) AS quantite,
       sum(l.quantite * l.prix_unitaire) AS ca
FROM ligne_vente l
JOIN vente v ON v.agence_id = l.agence_id AND v.vente_id = l.vente_id
WHERE l.produit_id = 42
  AND v.statut = 'payee'
GROUP BY l.produit_id;

SELECT 'APRES INDEX - Q3 mouvements stock d une agence' AS analyse;
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT produit_id, type, quantite, date_mouvement
FROM mouvement_stock
WHERE agence_id = 3
  AND date_mouvement >= now() - interval '90 days'
ORDER BY date_mouvement DESC;

SELECT 'APRES INDEX - Q4 ventes recentes par client' AS analyse;
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT v.vente_id, v.date_vente, v.montant_total
FROM vente v
WHERE v.client_id = (SELECT client_id FROM client ORDER BY client_id LIMIT 1)
  AND v.date_vente >= now() - interval '180 days'
ORDER BY v.date_vente DESC;

SELECT 'APRES INDEX - Q5 approvisionnements par fournisseur et statut' AS analyse;
EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT a.appro_id, a.date_commande, a.date_reception, a.statut
FROM approvisionnement a
WHERE a.fournisseur_id = 25
  AND a.statut = 'recue'
ORDER BY a.date_commande DESC;

-- Inventaire des index ajoutés par ce script.
SELECT schemaname, tablename, indexname, indexdef
FROM pg_indexes
WHERE indexname IN (
    'idx_vente_agence_statut_date',
    'idx_ligne_vente_produit_vente',
    'idx_mouvement_agence_date',
    'idx_vente_client_date',
    'idx_appro_fournisseur_statut_date'
)
ORDER BY tablename, indexname;
