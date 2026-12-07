-- ============================================================================
-- 08c_test_stock_vente.sql : verifie qu'une ligne de vente retire exactement
-- la quantite vendue du stock (et cree un seul mouvement). Tout est annule
-- a la fin (ROLLBACK) : la base reste inchangee.
-- Attendu : apres = avant - 2, mouvements = 1.
-- ============================================================================
SELECT v.agence_id, l.produit_id
FROM vente v JOIN ligne_vente l USING (agence_id, vente_id)
LIMIT 1 \gset

SELECT quantite AS avant
FROM stock_agence
WHERE agence_id = :agence_id AND produit_id = :produit_id \gset

BEGIN;

INSERT INTO vente (vente_id, agence_id, client_id, employe_id, date_vente, montant_total, statut)
SELECT gen_random_uuid(), :agence_id, client_id, employe_id, now(), 1000, 'payee'
FROM vente WHERE agence_id = :agence_id LIMIT 1
RETURNING vente_id \gset

INSERT INTO ligne_vente (vente_id, agence_id, numero_ligne, produit_id, quantite, prix_unitaire)
VALUES (:'vente_id', :agence_id, 1, :produit_id, 2, 500);

SELECT :avant AS avant,
       quantite AS apres,
       (SELECT count(*) FROM mouvement_stock WHERE reference_id = :'vente_id') AS mouvements
FROM stock_agence
WHERE agence_id = :agence_id AND produit_id = :produit_id;

ROLLBACK;
