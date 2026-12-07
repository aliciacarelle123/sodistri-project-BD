-- ============================================================================
-- 13_sync_agence.sql : Resynchronisation d'une agence après coupure réseau
-- ============================================================================

CREATE TABLE IF NOT EXISTS journal_conflits_sync (
    conflit_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    agence_id INT NOT NULL REFERENCES agence(agence_id),
    type_entite VARCHAR(30) NOT NULL,
    entite_id UUID NOT NULL,
    description TEXT NOT NULL,
    resolution VARCHAR(120) NOT NULL,
    date_detection TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

BEGIN;

CREATE TEMP TABLE staging_ventes_offline (
    vente_id UUID,
    agence_id INT,
    client_id UUID,
    employe_id INT,
    date_vente TIMESTAMPTZ,
    montant_total NUMERIC(12,2),
    produit_id INT,
    quantite INT
);

INSERT INTO staging_ventes_offline
SELECT
    gen_random_uuid(),
    4,
    (SELECT client_id FROM client LIMIT 1),
    (SELECT employe_id FROM employe WHERE agence_id = 4 LIMIT 1),
    NOW() - INTERVAL '1 hour',
    150000,
    1,
    999999;

INSERT INTO vente (vente_id, agence_id, client_id, employe_id, date_vente, montant_total, statut)
SELECT DISTINCT vente_id, agence_id, client_id, employe_id, date_vente, montant_total, 'payee'
FROM staging_ventes_offline
ON CONFLICT (agence_id, vente_id) DO NOTHING;

INSERT INTO journal_conflits_sync (agence_id, type_entite, entite_id, description, resolution)
SELECT
    s.agence_id,
    'STOCK_AGENCE',
    s.vente_id,
    FORMAT('Vente offline de %s unités du produit %s alors que le stock disponible est de %s.',
           s.quantite, s.produit_id, st.quantite),
    'Vente conservée ; conflit journalisé pour régularisation stock / transfert.'
FROM staging_ventes_offline s
JOIN stock_agence st ON st.agence_id = s.agence_id AND st.produit_id = s.produit_id
WHERE st.quantite < s.quantite;

SELECT * FROM journal_conflits_sync ORDER BY date_detection DESC LIMIT 5;

ROLLBACK;
