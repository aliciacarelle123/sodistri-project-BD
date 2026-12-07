-- ============================================================================
-- 11_vues.sql : Vues métiers consolidées (Siège) et alertes de stock
-- ============================================================================

CREATE OR REPLACE VIEW v_ca_mensuel_agence AS
SELECT
    a.agence_id,
    a.nom AS nom_agence,
    a.ville,
    DATE_TRUNC('month', v.date_vente)::DATE AS mois,
    COUNT(v.vente_id) AS nb_ventes,
    SUM(v.montant_total) AS chiffre_affaires_total,
    ROUND(AVG(v.montant_total), 2) AS panier_moyen
FROM agence a
LEFT JOIN vente v ON v.agence_id = a.agence_id
GROUP BY a.agence_id, a.nom, a.ville, DATE_TRUNC('month', v.date_vente);

CREATE OR REPLACE VIEW v_alertes_stock_critique AS
SELECT
    a.agence_id,
    a.nom AS agence,
    p.produit_id,
    p.libelle AS produit,
    s.quantite AS quantite_dispo,
    s.seuil_alerte,
    GREATEST(s.seuil_alerte - s.quantite, 0) AS quantite_a_commander
FROM stock_agence s
JOIN agence a ON a.agence_id = s.agence_id
JOIN produit p ON p.produit_id = s.produit_id
WHERE s.quantite <= s.seuil_alerte;

CREATE OR REPLACE VIEW v_activite_clients_agence AS
SELECT
    c.client_id,
    c.nom AS client,
    a.nom AS agence_creation,
    COUNT(v.vente_id) AS nb_commandes,
    COALESCE(SUM(v.montant_total), 0) AS total_achats
FROM client c
LEFT JOIN agence a ON a.agence_id = c.agence_creation_id
LEFT JOIN vente v ON v.client_id = c.client_id
GROUP BY c.client_id, c.nom, a.nom;
