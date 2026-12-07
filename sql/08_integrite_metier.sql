-- =====================================================================
-- Projet 10 : Sodistri Littoral (PCA/PRA)
-- Fichier  : 08_integrite_metier.sql
-- Role     : renforcer les regles metier au niveau PostgreSQL
-- Prerequis: 01_tables.sql et 02_donnees.sql executes
-- =====================================================================

\set ON_ERROR_STOP on

-- ---------------------------------------------------------------------
-- 1. Vente : l'employe doit appartenir a l'agence de la vente.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_verifier_agence_employe_vente()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    -- Une vente ne peut être saisie que par un employé rattaché
    -- à la même agence. Cette règle évite les erreurs de rattachement.
    IF NOT EXISTS (
        SELECT 1
        FROM employe e
        WHERE e.employe_id = NEW.employe_id
          AND e.agence_id = NEW.agence_id
    ) THEN
        RAISE EXCEPTION
            'Employe % rattache a une autre agence que la vente %',
            NEW.employe_id, NEW.agence_id
            USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_vente_agence_employe ON vente;
CREATE TRIGGER trg_vente_agence_employe
BEFORE INSERT OR UPDATE OF agence_id, employe_id ON vente
FOR EACH ROW EXECUTE FUNCTION fn_verifier_agence_employe_vente();

-- ---------------------------------------------------------------------
-- 2. Vente : une vente doit avoir au moins une ligne et son total doit
--    correspondre aux lignes au moment du COMMIT.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_verifier_vente_complete()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    -- Pour un trigger DELETE, NEW est NULL : on utilise donc OLD.
    v_agence_id integer := COALESCE(NEW.agence_id, OLD.agence_id);
    v_vente_id uuid := COALESCE(NEW.vente_id, OLD.vente_id);
    v_montant_total numeric(14,2);
    v_lignes integer;
    v_total numeric(14,2);
BEGIN
    -- Le montant enregistré dans l'en-tête est comparé au détail.
    -- Si la vente n'existe plus, le trigger n'a plus rien à contrôler.
    SELECT montant_total INTO v_montant_total
    FROM vente
    WHERE agence_id = v_agence_id AND vente_id = v_vente_id;

    IF v_montant_total IS NULL THEN
        IF TG_OP = 'DELETE' THEN
            RETURN OLD;
        END IF;
        RETURN NEW;
    END IF;

    -- Le total est recalculé à partir du prix historique de chaque ligne.
    SELECT count(*), COALESCE(sum(l.quantite * l.prix_unitaire), 0)::numeric(14,2)
      INTO v_lignes, v_total
    FROM ligne_vente l
    WHERE l.agence_id = v_agence_id
      AND l.vente_id = v_vente_id;

    IF v_lignes = 0 THEN
        RAISE EXCEPTION 'La vente %/% doit contenir au moins une ligne',
            v_agence_id, v_vente_id USING ERRCODE = '23514';
    END IF;

    IF v_montant_total <> v_total THEN
        RAISE EXCEPTION
            'Total incoherent pour la vente %/% : attendu %, obtenu %',
            v_agence_id, v_vente_id, v_total, v_montant_total
            USING ERRCODE = '23514';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_vente_complete ON vente;
CREATE CONSTRAINT TRIGGER trg_vente_complete
AFTER INSERT OR UPDATE OF montant_total, statut ON vente
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION fn_verifier_vente_complete();

DROP TRIGGER IF EXISTS trg_ligne_vente_complete ON ligne_vente;
CREATE CONSTRAINT TRIGGER trg_ligne_vente_complete
AFTER INSERT OR UPDATE OR DELETE ON ligne_vente
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION fn_verifier_vente_complete();

-- ---------------------------------------------------------------------
-- 3. Paiements : une vente payee doit etre reglee exactement, et une
--    vente annulee ne peut pas recevoir de paiement.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_verifier_paiements_vente()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    -- L'ancienne version est utilisée lors d'une suppression de paiement.
    v_agence integer := COALESCE(NEW.agence_id, OLD.agence_id);
    v_vente uuid := COALESCE(NEW.vente_id, OLD.vente_id);
    v_statut varchar(20);
    v_total numeric(14,2);
    v_paye numeric(14,2);
BEGIN
    -- Les paiements sont contrôlés sur la vente complète, et pas
    -- uniquement sur la ligne de paiement qui vient d'être modifiée.
    SELECT statut, montant_total INTO v_statut, v_total
    FROM vente
    WHERE agence_id = v_agence AND vente_id = v_vente;

    IF v_statut IS NULL THEN
        IF TG_OP = 'DELETE' THEN
            RETURN OLD;
        END IF;
        RETURN NEW;
    END IF;

    SELECT COALESCE(sum(montant), 0)::numeric(14,2) INTO v_paye
    FROM paiement
    WHERE agence_id = v_agence AND vente_id = v_vente;

    IF v_statut = 'annulee' AND v_paye > 0 THEN
        RAISE EXCEPTION 'Une vente annulee ne peut pas avoir de paiement (%/%)',
            v_agence, v_vente USING ERRCODE = '23514';
    END IF;

    IF v_statut = 'payee' AND v_paye <> v_total THEN
        RAISE EXCEPTION
            'Paiement incomplet pour la vente %/% : attendu %, obtenu %',
            v_agence, v_vente, v_total, v_paye USING ERRCODE = '23514';
    END IF;

    IF v_paye > v_total THEN
        RAISE EXCEPTION
            'Paiement excedentaire pour la vente %/% : total %, paiements %',
            v_agence, v_vente, v_total, v_paye USING ERRCODE = '23514';
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_paiement_coherent ON paiement;
CREATE CONSTRAINT TRIGGER trg_paiement_coherent
AFTER INSERT OR UPDATE OR DELETE ON paiement
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION fn_verifier_paiements_vente();

DROP TRIGGER IF EXISTS trg_vente_paiement_coherent ON vente;
CREATE CONSTRAINT TRIGGER trg_vente_paiement_coherent
AFTER UPDATE OF statut, montant_total ON vente
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION fn_verifier_paiements_vente();

-- ---------------------------------------------------------------------
-- 4. Procedure transactionnelle de mouvement de stock.
--    Les types entree, transfert et ajustement ajoutent la quantite.
--    Une sortie retire la quantite et ne peut pas rendre le stock negatif.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION enregistrer_mouvement_stock(
    p_agence_id integer,
    p_produit_id integer,
    p_type varchar(12),
    p_quantite integer,
    p_reference_type varchar(20) DEFAULT NULL,
    p_reference_id varchar(40) DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
AS $$
DECLARE
    -- L'UUID est créé ici afin de pouvoir le retourner à l'appelant.
    v_stock integer;
    v_mouvement_id uuid := gen_random_uuid();
    v_delta integer;
BEGIN
    -- Les vérifications sont faites avant toute écriture pour éviter
    -- qu'une erreur ne laisse une mise à jour partielle.
    IF p_type NOT IN ('entree', 'sortie', 'transfert', 'ajustement') THEN
        RAISE EXCEPTION 'Type de mouvement invalide : %', p_type
            USING ERRCODE = '22P02';
    END IF;
    IF p_quantite IS NULL OR p_quantite <= 0 THEN
        RAISE EXCEPTION 'La quantite doit etre strictement positive'
            USING ERRCODE = '22003';
    END IF;

    -- FOR UPDATE sérialise deux sorties concurrentes du même stock.
    SELECT quantite INTO v_stock
    FROM stock_agence
    WHERE agence_id = p_agence_id AND produit_id = p_produit_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Stock introuvable pour agence % et produit %',
            p_agence_id, p_produit_id USING ERRCODE = '23503';
    END IF;

    v_delta := CASE WHEN p_type = 'sortie' THEN -p_quantite ELSE p_quantite END;
    IF v_stock + v_delta < 0 THEN
        RAISE EXCEPTION
            'Stock insuffisant pour agence %, produit % : stock %, sortie %',
            p_agence_id, p_produit_id, v_stock, p_quantite
            USING ERRCODE = '23514';
    END IF;

    -- Le stock courant et le journal sont modifiés dans la même transaction.
    UPDATE stock_agence
    SET quantite = quantite + v_delta, updated_at = now()
    WHERE agence_id = p_agence_id AND produit_id = p_produit_id;

    INSERT INTO mouvement_stock (
        mouvement_id, agence_id, produit_id, type, quantite,
        reference_type, reference_id
    ) VALUES (
        v_mouvement_id, p_agence_id, p_produit_id, p_type, p_quantite,
        p_reference_type, p_reference_id
    );

    RETURN v_mouvement_id;
END;
$$;

COMMENT ON FUNCTION enregistrer_mouvement_stock(integer, integer, varchar, integer, varchar, varchar)
IS 'Enregistre atomiquement un mouvement et met a jour le stock avec verrouillage FOR UPDATE';

-- ---------------------------------------------------------------------
-- 5. Tests negatifs rapides. Ils sont commentes pour ne pas interrompre
--    une installation. Voir sql/01b_test_contraintes.sql pour le modele.
-- ---------------------------------------------------------------------
SELECT 'integrite_metier_installee' AS controle,
       count(*) AS fonctions_attendues
FROM pg_proc
WHERE proname IN (
    'fn_verifier_agence_employe_vente',
    'fn_verifier_vente_complete',
    'fn_verifier_paiements_vente',
    'enregistrer_mouvement_stock'
);

-- ============================================================================
-- Complément B6 : Décrémentation automatique du stock et audit à chaque vente
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_maj_stock_apres_vente()
RETURNS TRIGGER AS $$
DECLARE
    v_agence_id INT;
BEGIN
    SELECT agence_id INTO v_agence_id
    FROM vente
    WHERE vente_id = NEW.vente_id;

    UPDATE stock_agence
    SET quantite_dispo = quantite_dispo - NEW.quantite,
        date_maj = NOW()
    WHERE agence_id = v_agence_id AND produit_id = NEW.produit_id;

    INSERT INTO mouvement_stock (agence_id, produit_id, type_mouvement, quantite, date_mouvement, reference_doc)
    VALUES (v_agence_id, NEW.produit_id, 'VENTE', -NEW.quantite, NOW(), NEW.vente_id::TEXT);

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_ligne_vente_stock ON ligne_vente;
CREATE TRIGGER trg_ligne_vente_stock
AFTER INSERT ON ligne_vente
FOR EACH ROW
EXECUTE FUNCTION fn_maj_stock_apres_vente();

-- ============================================================================
-- Correctif C1 : Mise à jour stock et mouvement lors d'une insertion ligne_vente
-- Colonnes réelles : stock_agence(quantite, updated_at),
-- mouvement_stock(type, quantite, reference_type, reference_id)
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_maj_stock_apres_vente()
RETURNS TRIGGER AS $$
DECLARE
    v_agence_id INT;
BEGIN
    IF COALESCE(current_setting('sodistri.skip_stock_trigger', true), 'off') = 'on' THEN
        RETURN NEW;
    END IF;

    SELECT agence_id INTO v_agence_id
    FROM vente
    WHERE vente_id = NEW.vente_id;

    UPDATE stock_agence
    SET quantite = quantite - NEW.quantite,
        updated_at = NOW()
    WHERE agence_id = v_agence_id AND produit_id = NEW.produit_id;

IF COALESCE(current_setting('sodistri.skip_stock_trigger', true), 'off') = 'on' THEN
        RETURN NEW;
    END IF;

    SELECT agence_id INTO v_agence_id
    FROM vente
    WHERE vente_id = NEW.vente_id;

    UPDATE stock_agence
    SET quantite = quantite - NEW.quantite,
        updated_at = NOW()
    WHERE agence_id = v_agence_id AND produit_id = NEW.produit_id;

    INSERT INTO mouvement_stock (agence_id, produit_id, type, quantite, reference_type, reference_id)
    VALUES (v_agence_id, NEW.produit_id, 'sortie', NEW.quantite, 'vente', NEW.vente_id::TEXT);

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_ligne_vente_stock ON ligne_vente;
CREATE TRIGGER trg_ligne_vente_stock
AFTER INSERT ON ligne_vente
FOR EACH ROW
EXECUTE FUNCTION fn_maj_stock_apres_vente();
