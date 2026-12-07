-- =====================================================================
-- Projet 10 : Sodistri Littoral (PCA/PRA)
-- Fichier  : 10_roles.sql
-- Role     : creer des roles fonctionnels PostgreSQL
-- Remarque : les mots de passe Docker existants ne sont pas modifies.
-- Execution: avec un compte administrateur de la base
-- =====================================================================

\set ON_ERROR_STOP on

DO $$
BEGIN
    -- Les rôles sont créés en NOLOGIN : ils servent de groupes de droits.
    -- L'utilisateur admin du compose reste inchangé.
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'sodistri_lecture') THEN
        CREATE ROLE sodistri_lecture NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'sodistri_agence') THEN
        CREATE ROLE sodistri_agence NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'sodistri_direction') THEN
        CREATE ROLE sodistri_direction NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'sodistri_admin') THEN
        CREATE ROLE sodistri_admin NOLOGIN;
    END IF;
END;
$$;

-- CONNECT permet d'ouvrir une session sur la base.
GRANT CONNECT ON DATABASE sodistri_db TO sodistri_lecture, sodistri_agence,
    sodistri_direction, sodistri_admin;
GRANT USAGE ON SCHEMA public TO sodistri_lecture, sodistri_agence,
    sodistri_direction, sodistri_admin;

-- Consultation globale : ces rôles peuvent lire les tables existantes.
GRANT SELECT ON ALL TABLES IN SCHEMA public TO sodistri_lecture;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO sodistri_agence;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO sodistri_direction;

-- Une agence peut utiliser les opérations métier et les séquences nécessaires.
-- La restriction stricte par agence nécessiterait ensuite la RLS.
GRANT INSERT, UPDATE ON vente, ligne_vente, paiement, mouvement_stock,
    stock_agence, client, conflit_sync TO sodistri_agence;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO sodistri_agence;
GRANT EXECUTE ON FUNCTION enregistrer_mouvement_stock(integer, integer, varchar, integer, varchar, varchar)
    TO sodistri_agence;

-- La direction peut consulter et produire les rapports, sans modifier le schéma.
GRANT SELECT ON ALL TABLES IN SCHEMA public TO sodistri_direction;

-- Le rôle administrateur fonctionnel reçoit les droits DML complets,
-- mais le rôle PostgreSQL superutilisateur n'est pas modifié.
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO sodistri_admin;
GRANT USAGE, SELECT, UPDATE ON ALL SEQUENCES IN SCHEMA public TO sodistri_admin;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO sodistri_admin;

-- Les objets créés plus tard conservent ces droits de base.
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT SELECT ON TABLES TO sodistri_lecture;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT SELECT ON TABLES TO sodistri_agence, sodistri_direction;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO sodistri_admin;

SELECT rolname, rolsuper, rolcreaterole, rolcanlogin
FROM pg_roles
WHERE rolname IN ('sodistri_lecture', 'sodistri_agence',
                  'sodistri_direction', 'sodistri_admin')
ORDER BY rolname;

-- ============================================================================
-- Complément B4 : Utilisateurs de connexion, REVOKE explicite et RLS par agence
-- ============================================================================

REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC;
REVOKE DELETE, TRUNCATE ON vente, ligne_vente, paiement, mouvement_stock FROM sodistri_agence;

DO $$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'user_direction') THEN
        CREATE USER user_direction WITH PASSWORD 'DirSodistri2026!';
    END IF;
    IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'user_gerant_dla') THEN
        CREATE USER user_gerant_dla WITH PASSWORD 'DlaSodistri2026!';
    END IF;
END $$;

GRANT sodistri_direction TO user_direction;
GRANT sodistri_agence TO user_gerant_dla;

ALTER TABLE vente ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS pol_vente_direction ON vente;
CREATE POLICY pol_vente_direction ON vente
    FOR SELECT TO sodistri_direction USING (true);

DROP POLICY IF EXISTS pol_vente_gerant_dla ON vente;
CREATE POLICY pol_vente_gerant_dla ON vente
    FOR ALL TO user_gerant_dla
    USING (agence_id = 1)
    WITH CHECK (agence_id = 1);
-- ============================================================================
-- Correctif C3 : RLS cohérente pour admin, direction et agence via paramètre de session
-- Usage côté session agence : SET sodistri.agence_id = '1';
-- ============================================================================
ALTER TABLE vente ENABLE ROW LEVEL SECURITY;
ALTER TABLE paiement ENABLE ROW LEVEL SECURITY;
ALTER TABLE stock_agence ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS pol_vente_direction ON vente;
DROP POLICY IF EXISTS pol_vente_gerant_dla ON vente;
DROP POLICY IF EXISTS pol_vente_acces ON vente;
CREATE POLICY pol_vente_acces ON vente
    FOR ALL
    USING (
        pg_has_role(current_user, 'sodistri_admin', 'member')
        OR pg_has_role(current_user, 'sodistri_direction', 'member')
        OR (
            pg_has_role(current_user, 'sodistri_agence', 'member')
            AND agence_id = NULLIF(current_setting('sodistri.agence_id', true), '')::INT
        )
    )
    WITH CHECK (
        pg_has_role(current_user, 'sodistri_admin', 'member')
        OR (
            pg_has_role(current_user, 'sodistri_agence', 'member')
            AND agence_id = NULLIF(current_setting('sodistri.agence_id', true), '')::INT
        )
    );

DROP POLICY IF EXISTS pol_paiement_acces ON paiement;
CREATE POLICY pol_paiement_acces ON paiement
    FOR ALL
    USING (
        pg_has_role(current_user, 'sodistri_admin', 'member')
        OR pg_has_role(current_user, 'sodistri_direction', 'member')
        OR (
            pg_has_role(current_user, 'sodistri_agence', 'member')
            AND EXISTS (
                SELECT 1 FROM vente v
                WHERE v.vente_id = paiement.vente_id
                  AND v.agence_id = NULLIF(current_setting('sodistri.agence_id', true), '')::INT
            )
        )
    );

DROP POLICY IF EXISTS pol_stock_agence_acces ON stock_agence;
CREATE POLICY pol_stock_agence_acces ON stock_agence
    FOR ALL
    USING (
        pg_has_role(current_user, 'sodistri_admin', 'member')
        OR pg_has_role(current_user, 'sodistri_direction', 'member')
        OR (
            pg_has_role(current_user, 'sodistri_agence', 'member')
            AND agence_id = NULLIF(current_setting('sodistri.agence_id', true), '')::INT
        )
    );
