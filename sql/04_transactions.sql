-- =====================================================================
-- Projet 10 : Sodistri Littoral (PCA/PRA)
-- Fichier  : 04_transactions.sql
-- Role     : demonstrations de transactions et de concurrence
-- Prerequis: 01_tables.sql et 02_donnees.sql executes
-- Execution: psql -v ON_ERROR_STOP=1 -f 04_transactions.sql
--
-- Les scenarios 1 et 2 sont sans effet permanent. Le scenario 3 modifie
-- une ligne de reference puis la remet dans sa valeur initiale dans la
-- meme transaction : il montre COMMIT sans degrader les donnees.
-- =====================================================================

\set ON_ERROR_STOP on

-- ---------------------------------------------------------------------
-- SCENARIO 1 : controle de stock annule (ROLLBACK)
-- Besoin : verifier un stock et simuler une sortie avant validation.
-- Le verrou FOR UPDATE protege la ligne jusqu'a la fin de la transaction.
-- ---------------------------------------------------------------------
BEGIN;
SELECT agence_id, produit_id, quantite
FROM stock_agence
ORDER BY agence_id, produit_id
LIMIT 1
FOR UPDATE;

-- Simulation d'une sortie de 1 unite : elle est volontairement annulee.
UPDATE stock_agence
SET quantite = quantite - 1,
    updated_at = now()
WHERE (agence_id, produit_id) = (
    SELECT agence_id, produit_id
    FROM stock_agence
    ORDER BY agence_id, produit_id
    LIMIT 1
)
AND quantite >= 1;

SELECT 'Avant ROLLBACK' AS etape, count(*) AS lignes_modifiees
FROM stock_agence
WHERE quantite >= 0;
ROLLBACK;

-- ---------------------------------------------------------------------
-- SCENARIO 2 : creation d'une vente de test puis annulation (ROLLBACK)
-- Besoin : garantir qu'une vente incomplete ne laisse aucune trace.
-- Les UUID generes restent dans la transaction puis sont annules.
-- ---------------------------------------------------------------------
BEGIN;
WITH contexte AS (
    SELECT s.agence_id, s.produit_id, e.employe_id, s.quantite, p.prix_unitaire
    FROM stock_agence s
    JOIN produit p ON p.produit_id = s.produit_id
    JOIN employe e ON e.agence_id = s.agence_id AND e.role = 'vendeur'
    WHERE s.quantite >= 1
    ORDER BY s.agence_id, s.produit_id, e.employe_id
    LIMIT 1
), nouvelle_vente AS (
    INSERT INTO vente (agence_id, client_id, employe_id, montant_total, statut, origine)
    SELECT agence_id, NULL, employe_id, prix_unitaire, 'en_cours', 'locale'
    FROM contexte
    RETURNING agence_id, vente_id, montant_total
)
INSERT INTO ligne_vente (agence_id, vente_id, numero_ligne, produit_id, quantite, prix_unitaire)
SELECT n.agence_id, n.vente_id, 1, c.produit_id, 1, c.prix_unitaire
FROM nouvelle_vente n
JOIN contexte c ON c.agence_id = n.agence_id;

-- Une annulation applicative revient sur toute la transaction.
ROLLBACK;

-- ---------------------------------------------------------------------
-- SCENARIO 3 : mise a jour valide puis COMMIT
-- Besoin : enregistrer une modification de configuration de stock.
-- La valeur originale est memorisee et restauree avant COMMIT afin que
-- ce script de demonstration soit rejouable sans changer le jeu de test.
-- ---------------------------------------------------------------------
BEGIN;
WITH cible AS (
    SELECT agence_id, produit_id, seuil_alerte
    FROM stock_agence
    ORDER BY agence_id, produit_id
    LIMIT 1
)
UPDATE stock_agence s
SET seuil_alerte = s.seuil_alerte + 1,
    updated_at = now()
FROM cible c
WHERE s.agence_id = c.agence_id AND s.produit_id = c.produit_id;

-- Validation metier, puis retour a la valeur initiale dans la meme unite.
WITH cible AS (
    SELECT agence_id, produit_id, seuil_alerte
    FROM stock_agence
    ORDER BY agence_id, produit_id
    LIMIT 1
)
UPDATE stock_agence s
SET seuil_alerte = greatest(0, s.seuil_alerte - 1),
    updated_at = now()
FROM cible c
WHERE s.agence_id = c.agence_id AND s.produit_id = c.produit_id;
COMMIT;

-- ---------------------------------------------------------------------
-- SCENARIO 4 (optionnel) : point de sauvegarde dans une transaction
-- Besoin : corriger une operation intermediaire sans annuler toute la vente.
-- ---------------------------------------------------------------------
BEGIN;
SAVEPOINT avant_test;
SELECT count(*) AS ventes_payees FROM vente WHERE statut = 'payee';

-- Une operation invalide simulee est annulee au niveau du SAVEPOINT.
UPDATE vente
SET statut = 'statut_invalide'
WHERE false;
ROLLBACK TO SAVEPOINT avant_test;
COMMIT;

-- =====================================================================
-- CONCURRENCE A TESTER DANS DEUX SESSIONS PSQL
-- Session A :
--   BEGIN;
--   SELECT * FROM stock_agence WHERE agence_id=1 AND produit_id=1 FOR UPDATE;
--   -- attendre ici
--   COMMIT;
--
-- Session B, pendant l'attente de A :
--   BEGIN;
--   SELECT * FROM stock_agence WHERE agence_id=1 AND produit_id=1 FOR UPDATE;
--   -- la session B attend le COMMIT de A (verrou ligne)
--   COMMIT;
--
-- Ce test démontre que FOR UPDATE serialise deux sorties concurrentes.
-- Pour le reproduire avec une autre ligne, remplacer agence_id/produit_id.
