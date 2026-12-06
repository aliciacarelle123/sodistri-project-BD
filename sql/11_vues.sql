-- ============================================================================
-- 11_vues.sql : Vues métiers consolidées (Siège) et vues restreintes (Agences)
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
    p.reference,
    p.designation,
    s.quantite_dispo,
    p.seuil_alerte,
    (p.seuil_alerte - s.quantite_dispo) AS quantite_a_commander
FROM stock_agence s
JOIN agence a ON a.agence_id = s.agence_id
JOIN produit p ON p.produit_id = s.produit_id
WHERE s.quantite_dispo <= p.seuil_alerte;

CREATE OR REPLACE VIEW v_risque_credit_clients AS
SELECT 
    c.client_id,
    c.nom AS client,
    a.nom AS agence_rattachement,
    c.plafond_credit,
    c.encours_actuel,
    ROUND((c.encours_actuel / NULLIF(c.plafond_credit, 0)) * 100, 2) AS taux_utilisation_pct
FROM client c
JOIN agence a ON a.agence_id = c.agence_rattachement_id
WHERE c.plafond_credit > 0;
