-- =====================================================================
-- Fichier : 02b_controles.sql
-- Role    : verifier que les donnees generees sont coherentes
-- Lecture : chaque controle d'anomalie doit renvoyer 0
-- =====================================================================

-- C1. Volumes : au moins 100 lignes par table (hors tables de parametrage)
SELECT 'ligne_vente' AS table_name, count(*) AS nb_lignes,
       CASE WHEN count(*) >= 100 THEN 'OK' ELSE 'TROP PEU' END AS verdict FROM ligne_vente
UNION ALL SELECT 'vente', count(*), CASE WHEN count(*) >= 100 THEN 'OK' ELSE 'TROP PEU' END FROM vente
UNION ALL SELECT 'paiement', count(*), CASE WHEN count(*) >= 100 THEN 'OK' ELSE 'TROP PEU' END FROM paiement
UNION ALL SELECT 'mouvement_stock', count(*), CASE WHEN count(*) >= 100 THEN 'OK' ELSE 'TROP PEU' END FROM mouvement_stock
UNION ALL SELECT 'client', count(*), CASE WHEN count(*) >= 100 THEN 'OK' ELSE 'TROP PEU' END FROM client
UNION ALL SELECT 'produit', count(*), CASE WHEN count(*) >= 100 THEN 'OK' ELSE 'TROP PEU' END FROM produit
UNION ALL SELECT 'stock_agence', count(*), CASE WHEN count(*) >= 100 THEN 'OK' ELSE 'TROP PEU' END FROM stock_agence
UNION ALL SELECT 'employe', count(*), CASE WHEN count(*) >= 100 THEN 'OK' ELSE 'TROP PEU' END FROM employe
UNION ALL SELECT 'fournisseur', count(*), CASE WHEN count(*) >= 100 THEN 'OK' ELSE 'TROP PEU' END FROM fournisseur
UNION ALL SELECT 'approvisionnement', count(*), CASE WHEN count(*) >= 100 THEN 'OK' ELSE 'TROP PEU' END FROM approvisionnement
UNION ALL SELECT 'ligne_approvisionnement', count(*), CASE WHEN count(*) >= 100 THEN 'OK' ELSE 'TROP PEU' END FROM ligne_approvisionnement
UNION ALL SELECT 'conflit_sync', count(*), CASE WHEN count(*) >= 100 THEN 'OK' ELSE 'TROP PEU' END FROM conflit_sync
UNION ALL SELECT 'categorie (parametrage)', count(*), 'parametrage' FROM categorie
UNION ALL SELECT 'agence (parametrage)', count(*), 'parametrage' FROM agence;

-- C2. Montant total d'une vente = somme de ses lignes  (attendu : 0)
SELECT count(*) AS ventes_montant_incoherent
FROM vente v
JOIN (SELECT agence_id, vente_id, sum(quantite * prix_unitaire) AS total
      FROM ligne_vente GROUP BY agence_id, vente_id) s
  ON s.agence_id = v.agence_id AND s.vente_id = v.vente_id
WHERE v.montant_total <> s.total;

-- C3. Vente sans aucune ligne  (attendu : 0)
SELECT count(*) AS ventes_sans_ligne
FROM vente v
WHERE NOT EXISTS (SELECT 1 FROM ligne_vente l
                  WHERE l.agence_id = v.agence_id AND l.vente_id = v.vente_id);

-- C4. Stock courant = somme des mouvements  (attendu : 0)
SELECT count(*) AS stocks_incoherents
FROM stock_agence s
JOIN (SELECT agence_id, produit_id,
             sum(CASE WHEN type = 'sortie' THEN -quantite ELSE quantite END) AS net
      FROM mouvement_stock GROUP BY agence_id, produit_id) m
  ON m.agence_id = s.agence_id AND m.produit_id = s.produit_id
WHERE s.quantite <> m.net;

-- C5. Stock negatif  (attendu : 0, deja garanti par le CHECK)
SELECT count(*) AS stocks_negatifs FROM stock_agence WHERE quantite < 0;

-- C6. Chaque vente payee a un paiement du bon montant  (attendu : 0)
SELECT count(*) AS ventes_payees_mal_reglees
FROM vente v
LEFT JOIN (SELECT agence_id, vente_id, sum(montant) AS paye
           FROM paiement GROUP BY agence_id, vente_id) p
  ON p.agence_id = v.agence_id AND p.vente_id = v.vente_id
WHERE v.statut = 'payee' AND COALESCE(p.paye, 0) <> v.montant_total;

-- C7. Un paiement sur une vente non payee  (attendu : 0)
SELECT count(*) AS paiements_sur_vente_non_payee
FROM paiement p
JOIN vente v ON v.agence_id = p.agence_id AND v.vente_id = p.vente_id
WHERE v.statut <> 'payee';

-- C8. Le vendeur appartient bien a l'agence de la vente  (attendu : 0)
SELECT count(*) AS ventes_vendeur_autre_agence
FROM vente v
JOIN employe e ON e.employe_id = v.employe_id
WHERE e.agence_id <> v.agence_id;

-- C9. Repartition des ventes par agence (Douala 40 %, Yaounde 28 %, ...)
SELECT a.nom, count(*) AS nb_ventes,
       round(100.0 * count(*) / sum(count(*)) OVER (), 1) AS pourcentage
FROM vente v JOIN agence a ON a.agence_id = v.agence_id
GROUP BY a.nom ORDER BY nb_ventes DESC;

-- C10. Repartition des statuts et periode couverte
SELECT statut, count(*) AS nb_ventes,
       min(date_vente)::date AS premiere_vente, max(date_vente)::date AS derniere_vente
FROM vente GROUP BY statut ORDER BY nb_ventes DESC;

-- C11. Chiffre d'affaires (FCFA) des ventes payees, par agence
SELECT a.nom, sum(v.montant_total) AS chiffre_affaires_fcfa
FROM vente v JOIN agence a ON a.agence_id = v.agence_id
WHERE v.statut = 'payee'
GROUP BY a.nom ORDER BY chiffre_affaires_fcfa DESC;

-- C12. Taille des tables (utile pour dimensionner les sauvegardes, etape 7)
SELECT relname AS table_name,
       pg_size_pretty(pg_total_relation_size(relid)) AS taille_totale
FROM pg_catalog.pg_statio_user_tables
ORDER BY pg_total_relation_size(relid) DESC;
