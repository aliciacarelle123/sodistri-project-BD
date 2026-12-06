-- =====================================================================
-- Projet 10 : Sodistri Littoral (PCA/PRA)
-- Fichier  : 03_requetes_metier.sql
-- Role     : catalogue de 15 requetes SQL avancees documentees
-- Prerequis: 01_tables.sql et 02_donnees.sql executes
-- =====================================================================

-- Q01. Chiffre d'affaires mensuel par agence.
-- Besoin : comparer l'activite commerciale des sites dans le temps.
SELECT a.nom AS agence,
       date_trunc('month', v.date_vente)::date AS mois,
       count(*) AS nb_ventes,
       sum(v.montant_total) AS chiffre_affaires_fcfa
FROM vente v
JOIN agence a ON a.agence_id = v.agence_id
WHERE v.statut = 'payee'
GROUP BY a.agence_id, a.nom, date_trunc('month', v.date_vente)
ORDER BY mois, chiffre_affaires_fcfa DESC;

-- Q02. Top 20 des produits par chiffre d'affaires.
-- Besoin : identifier les produits qui contribuent le plus au CA.
SELECT p.produit_id, p.libelle,
       c.libelle AS categorie,
       sum(l.quantite * l.prix_unitaire) AS ca_fcfa,
       sum(l.quantite) AS quantite_vendue
FROM ligne_vente l
JOIN vente v ON v.agence_id = l.agence_id AND v.vente_id = l.vente_id
JOIN produit p ON p.produit_id = l.produit_id
JOIN categorie c ON c.categorie_id = p.categorie_id
WHERE v.statut = 'payee'
GROUP BY p.produit_id, p.libelle, c.libelle
ORDER BY ca_fcfa DESC
LIMIT 20;

-- Q03. Clients dont les achats depassent la moyenne des clients actifs.
-- Besoin : cibler les clients a forte valeur.
WITH depenses AS (
    SELECT c.client_id, c.nom,
           sum(v.montant_total) AS total_depense
    FROM client c
    JOIN vente v ON v.client_id = c.client_id AND v.statut = 'payee'
    GROUP BY c.client_id, c.nom
)
SELECT client_id, nom, total_depense
FROM depenses
WHERE total_depense > (SELECT avg(total_depense) FROM depenses)
ORDER BY total_depense DESC;

-- Q04. Produits sous le seuil d'alerte dans chaque agence.
-- Besoin : preparer les reapprovisionnements urgents.
SELECT a.nom AS agence, p.libelle AS produit,
       s.quantite, s.seuil_alerte,
       s.seuil_alerte - s.quantite AS quantite_a_couvrir
FROM stock_agence s
JOIN agence a ON a.agence_id = s.agence_id
JOIN produit p ON p.produit_id = s.produit_id
WHERE s.quantite <= s.seuil_alerte
ORDER BY quantite_a_couvrir DESC, agence, produit;

-- Q05. Performance des vendeurs par agence, avec classement.
-- Besoin : comparer la contribution des employes sans melanger les agences.
WITH ca_vendeurs AS (
    SELECT e.agence_id, e.employe_id,
           e.nom || ' ' || e.prenom AS vendeur,
           count(v.vente_id) AS nb_ventes,
           coalesce(sum(v.montant_total) FILTER (WHERE v.statut = 'payee'), 0) AS ca
    FROM employe e
    LEFT JOIN vente v ON v.employe_id = e.employe_id
    WHERE e.role = 'vendeur'
    GROUP BY e.agence_id, e.employe_id, vendeur
)
SELECT a.nom AS agence, c.vendeur, c.nb_ventes, c.ca,
       dense_rank() OVER (PARTITION BY c.agence_id ORDER BY c.ca DESC) AS rang_agence
FROM ca_vendeurs c
JOIN agence a ON a.agence_id = c.agence_id
ORDER BY a.nom, rang_agence;

-- Q06. Repartition du chiffre d'affaires par mode de paiement.
-- Besoin : mesurer la dependance aux especes et au mobile money.
SELECT p.mode,
       count(DISTINCT p.vente_id) AS nb_ventes,
       sum(p.montant) AS montant_fcfa,
       round(100.0 * sum(p.montant) / sum(sum(p.montant)) OVER (), 2) AS part_pct
FROM paiement p
GROUP BY p.mode
ORDER BY montant_fcfa DESC;

-- Q07. Fournisseurs classes par montant d'approvisionnement recu.
-- Besoin : piloter la relation fournisseurs et les achats.
SELECT f.nom AS fournisseur,
       count(DISTINCT a.appro_id) AS nb_commandes,
       sum(l.quantite * l.cout_unitaire) AS montant_achats_fcfa,
       round(avg(l.cout_unitaire), 2) AS cout_unitaire_moyen
FROM fournisseur f
JOIN approvisionnement a ON a.fournisseur_id = f.fournisseur_id
JOIN ligne_approvisionnement l ON l.appro_id = a.appro_id
WHERE a.statut = 'recue'
GROUP BY f.fournisseur_id, f.nom
HAVING sum(l.quantite * l.cout_unitaire) > 0
ORDER BY montant_achats_fcfa DESC;

-- Q08. Taux de ventes annulees par agence.
-- Besoin : detecter un eventuel probleme operationnel local.
SELECT a.nom AS agence,
       count(*) AS total_ventes,
       count(*) FILTER (WHERE v.statut = 'annulee') AS ventes_annulees,
       round(100.0 * count(*) FILTER (WHERE v.statut = 'annulee') / count(*), 2) AS taux_annulation_pct
FROM agence a
JOIN vente v ON v.agence_id = a.agence_id
GROUP BY a.agence_id, a.nom
ORDER BY taux_annulation_pct DESC;

-- Q09. Evolution mensuelle et moyenne mobile du chiffre d'affaires.
-- Besoin : lisser les variations pour le pilotage de la demande.
WITH ca_mensuel AS (
    SELECT date_trunc('month', date_vente)::date AS mois,
           sum(montant_total) AS ca
    FROM vente
    WHERE statut = 'payee'
    GROUP BY date_trunc('month', date_vente)
)
SELECT mois, ca,
       round(avg(ca) OVER (ORDER BY mois ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 2) AS moyenne_mobile_3_mois
FROM ca_mensuel
ORDER BY mois;

-- Q10. Agences dont le CA est superieur au CA moyen du reseau.
-- Besoin : identifier les sites au-dessus de la performance moyenne.
WITH ca_agence AS (
    SELECT agence_id, sum(montant_total) AS ca
    FROM vente
    WHERE statut = 'payee'
    GROUP BY agence_id
)
SELECT a.nom, c.ca
FROM ca_agence c
JOIN agence a ON a.agence_id = c.agence_id
WHERE c.ca > (SELECT avg(ca) FROM ca_agence)
ORDER BY c.ca DESC;

-- Q11. Produits inactifs encore vendus sur la periode.
-- Besoin : reperer les incoherences entre catalogue et ventes.
SELECT p.produit_id, p.libelle, count(*) AS nb_lignes,
       sum(l.quantite) AS quantite_vendue
FROM produit p
JOIN ligne_vente l ON l.produit_id = p.produit_id
JOIN vente v ON v.agence_id = l.agence_id AND v.vente_id = l.vente_id
WHERE NOT p.actif AND v.statut <> 'annulee'
GROUP BY p.produit_id, p.libelle
ORDER BY quantite_vendue DESC;

-- Q12. Repartition et age des conflits de synchronisation non resolus.
-- Besoin : prioriser le traitement des agences qui restent divergentes.
SELECT a.nom AS agence,
       c.table_concernee,
       count(*) AS nb_conflits,
       min(c.date_detection)::date AS plus_ancien,
       current_date - min(c.date_detection)::date AS age_jours
FROM conflit_sync c
JOIN agence a ON a.agence_id = c.agence_id
WHERE c.resolution = 'en_attente'
GROUP BY a.nom, c.table_concernee
HAVING count(*) >= 1
ORDER BY age_jours DESC, nb_conflits DESC;

-- Q13. Dernier mouvement de chaque produit dans chaque agence.
-- Besoin : auditer le dernier evenement stock connu.
WITH mouvements_classes AS (
    SELECT m.*,
           row_number() OVER (
             PARTITION BY m.agence_id, m.produit_id
             ORDER BY m.date_mouvement DESC, m.mouvement_id DESC
           ) AS position
    FROM mouvement_stock m
)
SELECT a.nom AS agence, p.libelle AS produit,
       m.type, m.quantite, m.date_mouvement
FROM mouvements_classes m
JOIN agence a ON a.agence_id = m.agence_id
JOIN produit p ON p.produit_id = m.produit_id
WHERE m.position = 1
ORDER BY a.nom, p.libelle;

-- Q14. Ventes dont le montant depasse la moyenne de leur agence.
-- Besoin : detecter les ventes atypiques pour controle ou fidelisation.
-- Q14 (Corrigée) : Ventes supérieures à la moyenne de leur agence respective
WITH ventes_avec_moyenne AS (
    SELECT 
        v.agence_id,
        a.nom AS agence,
        v.vente_id,
        v.date_vente,
        v.montant_total,
        ROUND(AVG(v.montant_total) OVER (PARTITION BY v.agence_id), 2) AS moyenne_agence
    FROM vente v
    JOIN agence a ON a.agence_id = v.agence_id
)
SELECT 
    agence_id,
    agence,
    vente_id,
    date_vente,
    montant_total,
    moyenne_agence,
    ROUND(montant_total - moyenne_agence, 2) AS ecart_moyenne
FROM ventes_avec_moyenne
WHERE montant_total > moyenne_agence
ORDER BY agence_id, ecart_moyenne DESC;

-- Q15. Controle consolide du stock : ecart entre stock materialise et journal.
-- Besoin : detecter les anomalies de coherence avant une synchronisation.
WITH journal AS (
    SELECT agence_id, produit_id,
           sum(CASE WHEN type = 'sortie' THEN -quantite ELSE quantite END) AS stock_calcule
    FROM mouvement_stock
    GROUP BY agence_id, produit_id
)
SELECT a.nom AS agence, p.libelle AS produit,
       s.quantite AS stock_table,
       coalesce(j.stock_calcule, 0) AS stock_journal,
       s.quantite - coalesce(j.stock_calcule, 0) AS ecart
FROM stock_agence s
JOIN agence a ON a.agence_id = s.agence_id
JOIN produit p ON p.produit_id = s.produit_id
LEFT JOIN journal j ON j.agence_id = s.agence_id AND j.produit_id = s.produit_id
WHERE s.quantite <> coalesce(j.stock_calcule, 0)
ORDER BY abs(s.quantite - coalesce(j.stock_calcule, 0)) DESC;
