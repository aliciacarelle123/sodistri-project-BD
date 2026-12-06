-- =====================================================================
-- Projet 10 : Sodistri Littoral (PCA/PRA)
-- Fichier  : 08b_test_integrite_metier.sql
-- Role     : verifier que les nouvelles protections refusent les erreurs
-- Prerequis: 01_tables.sql, 02_donnees.sql et 08_integrite_metier.sql
-- =====================================================================

\set ON_ERROR_STOP on

-- Chaque bloc DO intercepte l'erreur dans une sous-transaction PL/pgSQL.
-- Aucune donnée de test ne reste dans la base après l'exécution.

DO $$
DECLARE
    -- On choisit deux agences différentes et un employé de la seconde.
    -- L'insertion doit être bloquée par le trigger de rattachement.
    v_agence_vente integer;
    v_agence_autre integer;
    v_employe_autre integer;
    v_produit integer;
    v_vente uuid;
    v_rejete boolean := false;
BEGIN
    SELECT min(agence_id), max(agence_id), min(produit_id)
      INTO v_agence_vente, v_agence_autre, v_produit
    FROM stock_agence;
    SELECT min(employe_id) INTO v_employe_autre
    FROM employe WHERE agence_id = v_agence_autre;

    BEGIN
        -- Vente volontairement associée à l'employé de la mauvaise agence.
        INSERT INTO vente (agence_id, employe_id, montant_total, statut)
        VALUES (v_agence_vente, v_employe_autre, 0, 'en_cours');
    EXCEPTION WHEN others THEN
        -- Toute exception signifie que la règle a bien bloqué l'opération.
        v_rejete := true;
    END;

    IF NOT v_rejete THEN
        RAISE EXCEPTION 'TEST ECHEC : employe d''une autre agence accepte';
    END IF;
    RAISE NOTICE 'TEST OK : employe d''une autre agence refuse';
END;
$$;

DO $$
DECLARE
    -- On utilise une ligne de stock existante pour isoler le test
    -- de quantité disponible de toute erreur de clé étrangère.
    v_agence integer;
    v_produit integer;
    v_rejete boolean := false;
BEGIN
    SELECT agence_id, produit_id INTO v_agence, v_produit
    FROM stock_agence
    ORDER BY agence_id, produit_id
    LIMIT 1;

    BEGIN
        -- Cette sortie maximale est forcément supérieure au stock courant.
        PERFORM enregistrer_mouvement_stock(
            v_agence, v_produit, 'sortie', 2147483647, 'test', 'integrite');
    EXCEPTION WHEN others THEN
        v_rejete := true;
    END;

    IF NOT v_rejete THEN
        RAISE EXCEPTION 'TEST ECHEC : sortie superieure au stock acceptee';
    END IF;
    RAISE NOTICE 'TEST OK : sortie superieure au stock refusee';
END;
$$;

DO $$
DECLARE
    -- Une vente sans ligne doit être rejetée par le trigger différé.
    v_agence integer;
    v_employe integer;
    v_rejete boolean := false;
BEGIN
    SELECT agence_id, employe_id INTO v_agence, v_employe
    FROM employe
    ORDER BY employe_id
    LIMIT 1;

    BEGIN
        -- On crée volontairement un en-tête sans aucun détail de vente.
        INSERT INTO vente (agence_id, employe_id, montant_total, statut)
        VALUES (v_agence, v_employe, 12345, 'en_cours');
        -- Force l'exécution immédiate du trigger différé dans ce test.
        SET CONSTRAINTS ALL IMMEDIATE;
    EXCEPTION WHEN others THEN
        v_rejete := true;
    END;

    IF NOT v_rejete THEN
        RAISE EXCEPTION 'TEST ECHEC : vente sans ligne acceptee';
    END IF;
    RAISE NOTICE 'TEST OK : vente sans ligne refusee';
END;
$$;

SELECT 'tests_integrite_metier_termines' AS statut,
       '3 refus attendus valides' AS resultat;
