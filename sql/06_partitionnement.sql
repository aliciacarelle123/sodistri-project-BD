-- =====================================================================
-- Projet 10 : Sodistri Littoral (PCA/PRA)
-- Fichier  : 06_partitionnement.sql
-- Role     : experimenter le partitionnement des ventes par agence
-- Prerequis: 01_tables.sql et 02_donnees.sql executes
--
-- Le modele existant reste intact. Cette experience cree une table
-- partitionnee de demonstration, la remplit depuis vente, puis compare
-- des plans locaux et consolides.
-- =====================================================================

\set ON_ERROR_STOP on
\timing on

DROP TABLE IF EXISTS vente_partitionnee CASCADE;

-- La cle agence_id est la cle de partitionnement.
CREATE TABLE vente_partitionnee (
    agence_id     INT NOT NULL,
    vente_id      UUID NOT NULL,
    client_id      UUID,
    employe_id     INT NOT NULL,
    date_vente     TIMESTAMPTZ NOT NULL,
    montant_total  NUMERIC(14,2) NOT NULL,
    statut         VARCHAR(20) NOT NULL,
    origine        VARCHAR(12) NOT NULL,
    PRIMARY KEY (agence_id, vente_id)
) PARTITION BY LIST (agence_id);

-- Une partition par site : les lectures locales peuvent eviter les autres.
CREATE TABLE vente_partitionnee_siege
    PARTITION OF vente_partitionnee FOR VALUES IN (1);
CREATE TABLE vente_partitionnee_yaounde
    PARTITION OF vente_partitionnee FOR VALUES IN (2);
CREATE TABLE vente_partitionnee_bafoussam
    PARTITION OF vente_partitionnee FOR VALUES IN (3);
CREATE TABLE vente_partitionnee_kribi
    PARTITION OF vente_partitionnee FOR VALUES IN (4);

-- Partition de securite pour qu'une future agence ne bloque pas le chargement.
CREATE TABLE vente_partitionnee_autres
    PARTITION OF vente_partitionnee DEFAULT;

INSERT INTO vente_partitionnee
    (agence_id, vente_id, client_id, employe_id, date_vente,
     montant_total, statut, origine)
SELECT agence_id, vente_id, client_id, employe_id, date_vente,
       montant_total, statut, origine
FROM vente;

CREATE INDEX idx_vp_agence_date
    ON vente_partitionnee (agence_id, date_vente);
CREATE INDEX idx_vp_statut_date
    ON vente_partitionnee (statut, date_vente);

ANALYZE vente_partitionnee;

-- P1. Requete locale : le plan doit privilegier une seule partition.
SELECT 'P1 - ventes locales de Yaounde' AS analyse;
EXPLAIN (ANALYZE, BUFFERS, VERBOSE, FORMAT TEXT)
SELECT date_trunc('month', date_vente)::date AS mois,
       count(*) AS nb_ventes,
       sum(montant_total) AS ca
FROM vente_partitionnee
WHERE agence_id = 2
  AND statut = 'payee'
GROUP BY date_trunc('month', date_vente)
ORDER BY mois;

-- P2. Requete consolidee : PostgreSQL parcourt les partitions necessaires.
SELECT 'P2 - CA consolide du reseau' AS analyse;
EXPLAIN (ANALYZE, BUFFERS, VERBOSE, FORMAT TEXT)
SELECT agence_id,
       sum(montant_total) AS ca
FROM vente_partitionnee
WHERE statut = 'payee'
GROUP BY agence_id
ORDER BY agence_id;

-- P3. Verification des partitions et des volumes.
SELECT tableoid::regclass AS partition,
       count(*) AS nb_lignes,
       min(date_vente)::date AS premiere_vente,
       max(date_vente)::date AS derniere_vente
FROM vente_partitionnee
GROUP BY tableoid
ORDER BY partition::text;

-- P4. Controle d'egalite entre la table originale et l'experience.
SELECT
    (SELECT count(*) FROM vente) AS ventes_originales,
    (SELECT count(*) FROM vente_partitionnee) AS ventes_partitionnees,
    (SELECT coalesce(sum(montant_total), 0) FROM vente) AS ca_original,
    (SELECT coalesce(sum(montant_total), 0) FROM vente_partitionnee) AS ca_partitionne;

-- Nettoyage optionnel apres capture des plans et resultats :
-- DROP TABLE vente_partitionnee CASCADE;
