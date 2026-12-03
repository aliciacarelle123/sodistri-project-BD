-- =====================================================================
-- Projet 10 : Sodistri Littoral (PCA/PRA)
-- Fichier  : 02_donnees.sql
-- Role     : generer un jeu de donnees FICTIF et reproductible
-- Prerequis: 01_tables.sql deja execute
-- Duree    : de 30 secondes a 2 minutes selon l'ordinateur
-- Rejouable: oui, le script vide d'abord les tables
--
-- Volumes (modifiables : chercher les nombres dans generate_series) :
--   agence 4 | categorie 15 | fournisseur 120 | employe 120
--   client 2 000 | produit 300 | approvisionnement 800
--   vente 100 000 | ligne_vente ~300 000 | paiement ~90 000
--   mouvement_stock ~285 000 | stock_agence 1 200 | conflit_sync 150
--
-- Toutes les donnees sont fictives : noms combines au hasard, numeros
-- de telephone factices (+237 600/601 ...), courriels en @sodistri.test.
-- =====================================================================

-- Graine du generateur aleatoire : le meme script donne les memes volumes
-- et la meme repartition (identifiants UUID derives de md5, donc stables)
SELECT setseed(0.42);

-- ---------------------------------------------------------------------
-- 0. Remise a zero
-- ---------------------------------------------------------------------
TRUNCATE TABLE conflit_sync, mouvement_stock, ligne_approvisionnement,
               approvisionnement, paiement, ligne_vente, vente, stock_agence,
               produit, categorie, fournisseur, client, employe, agence
    RESTART IDENTITY CASCADE;

-- ---------------------------------------------------------------------
-- 1. Agences (siege + 3 agences) : table de parametrage, 4 lignes
-- ---------------------------------------------------------------------
INSERT INTO agence (nom, ville, type, telephone) VALUES
    ('Sodistri Siege Douala',  'Douala',     'siege',  '+237 600 000 001'),
    ('Sodistri Agence Yaounde',  'Yaounde',    'agence', '+237 600 000 002'),
    ('Sodistri Agence Bafoussam', 'Bafoussam', 'agence', '+237 600 000 003'),
    ('Sodistri Agence Kribi',    'Kribi',      'agence', '+237 600 000 004');

-- ---------------------------------------------------------------------
-- 2. Categories : table de parametrage, 15 lignes
--    (l'ordre est lie a la liste des types de produits plus bas)
-- ---------------------------------------------------------------------
INSERT INTO categorie (libelle) VALUES
    ('Riz et cereales'), ('Huiles et graisses'), ('Sucre et sel'),
    ('Produits laitiers'), ('Hygiene et savons'), ('Biscuits et confiserie'),
    ('Boissons et jus'), ('Eau minerale'), ('Pates et farines'),
    ('Conserves'), ('Entretien menager'), ('Cafe, the et chocolat'),
    ('Epices et condiments'), ('Produits bebe'), ('Papeterie');

-- ---------------------------------------------------------------------
-- 3. Fournisseurs : 120
-- ---------------------------------------------------------------------
INSERT INTO fournisseur (nom, ville, telephone)
SELECT
    (ARRAY['Ets','SARL','Groupe','Compagnie'])[1 + floor(random()*4)::int] || ' ' ||
    (ARRAY['Mbarga','Tchoumi','Nkoulou','Fotso','Kamga','Ngassa','Essomba','Ndzana','Tagne','Nana',
           'Ewane','Biyiha','Mvondo','Atangana','Kouam','Djoumessi','Tchamba','Manga','Eboa','Njoya'])
           [1 + floor(random()*20)::int] || ' ' ||
    (ARRAY['Distribution','Import-Export','Commerce General','Alimentation'])[1 + floor(random()*4)::int],
    (ARRAY['Douala','Yaounde','Bafoussam','Kribi','Garoua','Bamenda','Limbe','Edea'])[1 + floor(random()*8)::int],
    '+237 600 ' || lpad(floor(random()*1000000)::int::text, 6, '0')
FROM generate_series(1, 120);

-- ---------------------------------------------------------------------
-- 4. Employes : 120 (agences 1 a 4 : un responsable chacune ;
--    2 personnes au siege : direction et administrateur de base de donnees)
-- ---------------------------------------------------------------------
INSERT INTO employe (agence_id, nom, prenom, role, email, date_embauche)
SELECT agence_id, nom, prenom, role,
       lower(prenom || '.' || nom || '.' || i) || '@sodistri.test',
       date_embauche
FROM (
    SELECT i,
           CASE WHEN i <= 4 THEN i WHEN i <= 6 THEN 1 ELSE 1 + (i % 4) END AS agence_id,
           (ARRAY['Mbarga','Tchoumi','Nkoulou','Fotso','Kamga','Ngassa','Essomba','Ndzana','Tagne','Nana',
                  'Ewane','Biyiha','Mvondo','Atangana','Kouam','Djoumessi','Tchamba','Manga','Eboa','Njoya'])
                  [1 + floor(random()*20)::int] AS nom,
           (ARRAY['Jean','Marie','Paul','Grace','Patrick','Estelle','Brice','Sandrine','Herve','Carine',
                  'Serge','Nadege','Landry','Flore','Cedric','Ariane','Boris','Lydie','Yvan','Prisca'])
                  [1 + floor(random()*20)::int] AS prenom,
           CASE WHEN i <= 4 THEN 'responsable_agence'
                WHEN i = 5  THEN 'direction'
                WHEN i = 6  THEN 'admin_bd'
                ELSE 'vendeur' END AS role,
           CURRENT_DATE - floor(random()*2500)::int AS date_embauche
    FROM generate_series(1, 120) AS i
) t;

-- ---------------------------------------------------------------------
-- 5. Clients : 2 000 (identifiants UUID stables derives de md5)
-- ---------------------------------------------------------------------
INSERT INTO client (client_id, agence_creation_id, nom, telephone, ville, date_creation, updated_at)
SELECT md5('client-' || i)::uuid, agence_creation_id,
       prenom || ' ' || nom,
       '+237 601 ' || lpad(floor(random()*1000000)::int::text, 6, '0'),
       ville, d, d + random() * (now() - d)
FROM (
    SELECT i,
           1 + floor(random()*4)::int AS agence_creation_id,
           (ARRAY['Mbarga','Tchoumi','Nkoulou','Fotso','Kamga','Ngassa','Essomba','Ndzana','Tagne','Nana',
                  'Ewane','Biyiha','Mvondo','Atangana','Kouam','Djoumessi','Tchamba','Manga','Eboa','Njoya'])
                  [1 + floor(random()*20)::int] AS nom,
           (ARRAY['Jean','Marie','Paul','Grace','Patrick','Estelle','Brice','Sandrine','Herve','Carine',
                  'Serge','Nadege','Landry','Flore','Cedric','Ariane','Boris','Lydie','Yvan','Prisca'])
                  [1 + floor(random()*20)::int] AS prenom,
           (ARRAY['Douala','Yaounde','Bafoussam','Kribi','Garoua','Bamenda','Limbe','Edea'])
                  [1 + floor(random()*8)::int] AS ville,
           now() - (30 + random()*670) * interval '1 day' AS d
    FROM generate_series(1, 2000) AS i
) t;

-- ---------------------------------------------------------------------
-- 6. Produits : 300 (20 par categorie ; produit n -> categorie 1 + (n-1) mod 15)
-- ---------------------------------------------------------------------
INSERT INTO produit (categorie_id, fournisseur_id, libelle, prix_unitaire, actif, updated_at)
SELECT t,
       1 + floor(random()*120)::int,
       (ARRAY['Riz','Huile','Sucre','Lait','Savon','Biscuits','Jus','Eau minerale','Spaghetti',
              'Sardines','Lessive','Cafe','Cube bouillon','Couches','Cahier'])[t] || ' ' ||
       (ARRAY['Soleil','Maman','Premium','Eco','Sodistri','Littoral','Select','Familial'])
              [1 + floor(random()*8)::int] || ' ' ||
       (ARRAY['250 g','500 g','1 kg','1,5 L','5 kg','24 unites'])[1 + floor(random()*6)::int],
       round((300 + random()*4700) / 25) * 25,      -- prix en FCFA, par pas de 25
       random() > 0.03,                               -- environ 3 % de produits inactifs
       now() - random() * interval '300 days'
FROM (SELECT i, 1 + (i - 1) % 15 AS t FROM generate_series(1, 300) AS i) s;

-- ---------------------------------------------------------------------
-- 7. Approvisionnements : 800, avec 3 a 8 produits chacun
-- ---------------------------------------------------------------------
INSERT INTO approvisionnement (agence_id, fournisseur_id, date_commande, date_reception, statut)
SELECT agence_id, fournisseur_id, date_commande,
       CASE WHEN statut = 'recue' THEN date_commande + 1 + floor(random()*10)::int END,
       statut
FROM (
    SELECT 1 + floor(random()*4)::int   AS agence_id,
           1 + floor(random()*120)::int AS fournisseur_id,
           CURRENT_DATE - (12 + floor(random()*688))::int AS date_commande,
           CASE WHEN r < 0.85 THEN 'recue' WHEN r < 0.93 THEN 'commandee' ELSE 'annulee' END AS statut
    FROM (SELECT random() AS r FROM generate_series(1, 800)) x
) y;

INSERT INTO ligne_approvisionnement (appro_id, produit_id, quantite, cout_unitaire)
SELECT a.appro_id, p.produit_id,
       10 * (2 + floor(random()*28)::int),                 -- 20 a 290 unites
       round(p.prix_unitaire * (0.6 + random()*0.2))       -- cout = 60 a 80 % du prix de vente
FROM approvisionnement a
CROSS JOIN LATERAL (
    SELECT produit_id, prix_unitaire FROM produit
    WHERE a.appro_id > 0
    ORDER BY random()
    LIMIT 3 + (a.appro_id % 6)
) p;

-- Mouvements d'entree : un par ligne d'approvisionnement recu
INSERT INTO mouvement_stock (mouvement_id, agence_id, produit_id, type, quantite,
                             date_mouvement, reference_type, reference_id)
SELECT md5('mvt-appro-' || l.appro_id || '-' || l.produit_id)::uuid,
       a.agence_id, l.produit_id, 'entree', l.quantite,
       (a.date_reception + TIME '10:00')::timestamptz,
       'approvisionnement', a.appro_id::text
FROM ligne_approvisionnement l
JOIN approvisionnement a ON a.appro_id = l.appro_id
WHERE a.statut = 'recue';

-- ---------------------------------------------------------------------
-- 8. Ventes : 100 000 sur les 24 derniers mois
--    Repartition : Douala 40 %, Yaounde 28 %, Bafoussam 17 %, Kribi 15 %
--    70 % des ventes ont un client, 30 % sont des ventes comptoir
-- ---------------------------------------------------------------------
CREATE TEMP TABLE tmp_vendeurs AS
    SELECT agence_id, array_agg(employe_id ORDER BY employe_id) AS ids
    FROM employe WHERE role = 'vendeur' GROUP BY agence_id;

CREATE TEMP TABLE tmp_clients AS
    SELECT array_agg(client_id ORDER BY client_id) AS ids FROM client;

INSERT INTO vente (agence_id, vente_id, client_id, employe_id, date_vente,
                   montant_total, statut, origine)
SELECT s.agence_id,
       md5('vente-' || s.i)::uuid,
       CASE WHEN s.rc < 0.70 THEN c.ids[1 + floor(random()*cardinality(c.ids))::int] END,
       e.ids[1 + floor(random()*cardinality(e.ids))::int],
       s.dv,
       0,                                                    -- recalcule plus bas
       CASE WHEN s.rs < 0.06 THEN 'annulee' WHEN s.rs < 0.10 THEN 'en_cours' ELSE 'payee' END,
       CASE WHEN s.ro < 0.03 THEN 'synchronisee' ELSE 'locale' END
FROM (
    SELECT i,
           CASE WHEN r1 < 0.40 THEN 1 WHEN r1 < 0.68 THEN 2 WHEN r1 < 0.85 THEN 3 ELSE 4 END AS agence_id,
           random() AS rc, random() AS rs, random() AS ro,
           date_trunc('day', now()) - (1 + floor(random()*699))::int * interval '1 day'
             + (7 + floor(random()*12))::int * interval '1 hour'
             + floor(random()*60)::int * interval '1 minute' AS dv
    FROM (SELECT i, random() AS r1 FROM generate_series(1, 100000) AS i) g
) s
JOIN tmp_vendeurs e ON e.agence_id = s.agence_id
CROSS JOIN tmp_clients c;

-- Lignes de vente : 1 a 5 par vente, produits distincts dans une vente,
-- produits populaires (numeros faibles) plus souvent vendus
INSERT INTO ligne_vente (agence_id, vente_id, numero_ligne, produit_id, quantite, prix_unitaire)
SELECT v.agence_id, v.vente_id, l.n,
       p.produit_id,
       1 + floor(random()*12)::int,
       p.prix_unitaire                                       -- prix fige au moment de la vente
FROM (
    SELECT agence_id, vente_id,
           floor(300 * power(random(), 1.7))::int AS base,
           1 + (abs(hashtext(vente_id::text)::bigint) % 5)::int AS nb
    FROM vente
) v
CROSS JOIN LATERAL generate_series(1, v.nb) AS l(n)
JOIN produit p ON p.produit_id = 1 + (v.base + l.n * 37) % 300;

-- Montant total = somme des lignes (denormalisation voulue, a verifier)
UPDATE vente v
SET montant_total = s.total
FROM (SELECT agence_id, vente_id, sum(quantite * prix_unitaire) AS total
      FROM ligne_vente GROUP BY agence_id, vente_id) s
WHERE s.agence_id = v.agence_id AND s.vente_id = v.vente_id;

-- ---------------------------------------------------------------------
-- 9. Paiements : un paiement integral pour chaque vente payee
-- ---------------------------------------------------------------------
INSERT INTO paiement (paiement_id, agence_id, vente_id, mode, montant, date_paiement)
SELECT md5('paiement-' || v.vente_id)::uuid, v.agence_id, v.vente_id,
       CASE WHEN v.r < 0.45 THEN 'mobile_money' WHEN v.r < 0.85 THEN 'especes'
            WHEN v.r < 0.93 THEN 'carte' ELSE 'virement' END,
       v.montant_total,
       v.date_vente + random() * interval '10 minutes'
FROM (SELECT *, random() AS r FROM vente WHERE statut = 'payee') v;

-- ---------------------------------------------------------------------
-- 10. Mouvements de stock
-- ---------------------------------------------------------------------
-- Sorties : une par ligne de vente non annulee
INSERT INTO mouvement_stock (mouvement_id, agence_id, produit_id, type, quantite,
                             date_mouvement, reference_type, reference_id)
SELECT md5('mvt-vente-' || l.vente_id || '-' || l.numero_ligne)::uuid,
       l.agence_id, l.produit_id, 'sortie', l.quantite,
       v.date_vente, 'vente', l.vente_id::text
FROM ligne_vente l
JOIN vente v ON v.agence_id = l.agence_id AND v.vente_id = l.vente_id
WHERE v.statut <> 'annulee';

-- Stock d'ouverture (type 'ajustement') : couvre les sorties de la periode
-- et laisse entre 20 et 199 unites en stock aujourd'hui
INSERT INTO mouvement_stock (mouvement_id, agence_id, produit_id, type, quantite,
                             date_mouvement, reference_type, reference_id)
SELECT md5('mvt-ouverture-' || ap.agence_id || '-' || ap.produit_id)::uuid,
       ap.agence_id, ap.produit_id, 'ajustement',
       GREATEST(0, COALESCE(m.sorties, 0) - COALESCE(m.entrees, 0)) + 20 + floor(random()*180)::int,
       now() - interval '730 days', 'ouverture', 'stock initial'
FROM (SELECT a.agence_id, p.produit_id FROM agence a CROSS JOIN produit p) ap
LEFT JOIN (
    SELECT agence_id, produit_id,
           sum(quantite) FILTER (WHERE type = 'sortie') AS sorties,
           sum(quantite) FILTER (WHERE type = 'entree') AS entrees
    FROM mouvement_stock GROUP BY agence_id, produit_id
) m ON m.agence_id = ap.agence_id AND m.produit_id = ap.produit_id;

-- ---------------------------------------------------------------------
-- 11. Stock courant = somme des mouvements (coherence garantie)
-- ---------------------------------------------------------------------
INSERT INTO stock_agence (agence_id, produit_id, quantite, seuil_alerte, updated_at)
SELECT agence_id, produit_id,
       sum(CASE WHEN type = 'sortie' THEN -quantite ELSE quantite END),
       10 + floor(random()*41)::int,
       now()
FROM mouvement_stock
GROUP BY agence_id, produit_id;

-- ---------------------------------------------------------------------
-- 12. Conflits de synchronisation : 150 cas simules
--     (agences de Yaounde, Bafoussam et Kribi : les plus exposees aux coupures)
-- ---------------------------------------------------------------------
INSERT INTO conflit_sync (agence_id, table_concernee, id_enregistrement,
                          valeur_agence, valeur_siege, resolution, date_detection)
SELECT ag, t,
       CASE t WHEN 'client'  THEN md5('client-' || (1 + k1 % 2000))::uuid::text
              WHEN 'produit' THEN (1 + k1 % 300)::text
              ELSE ag::text || '-' || (1 + k1 % 300) END,
       CASE t WHEN 'client'  THEN 'telephone: +237 601 ' || lpad((k1 % 1000000)::text, 6, '0')
              WHEN 'produit' THEN 'prix_unitaire: ' || (300 + k1 % 4700)
              ELSE 'quantite: ' || (k1 % 200) END,
       CASE t WHEN 'client'  THEN 'telephone: +237 601 ' || lpad((k2 % 1000000)::text, 6, '0')
              WHEN 'produit' THEN 'prix_unitaire: ' || (300 + k2 % 4700)
              ELSE 'quantite: ' || (k2 % 200) END,
       CASE WHEN r < 0.65 THEN 'siege' WHEN r < 0.80 THEN 'agence'
            WHEN r < 0.90 THEN 'fusion' ELSE 'en_attente' END,
       now() - random() * interval '300 days'
FROM (
    SELECT 2 + floor(random()*3)::int AS ag,
           (ARRAY['client','produit','stock_agence'])[1 + floor(random()*3)::int] AS t,
           floor(random()*1000000)::int AS k1,
           floor(random()*1000000)::int AS k2,
           random() AS r
    FROM generate_series(1, 150)
) c;

-- ---------------------------------------------------------------------
-- 13. Statistiques pour l'optimiseur (indispensable avant les EXPLAIN)
-- ---------------------------------------------------------------------
ANALYZE;

-- Resume : nombre de lignes par table
SELECT 'agence' AS table_name, count(*) AS nb_lignes FROM agence
UNION ALL SELECT 'employe', count(*) FROM employe
UNION ALL SELECT 'client', count(*) FROM client
UNION ALL SELECT 'fournisseur', count(*) FROM fournisseur
UNION ALL SELECT 'categorie', count(*) FROM categorie
UNION ALL SELECT 'produit', count(*) FROM produit
UNION ALL SELECT 'stock_agence', count(*) FROM stock_agence
UNION ALL SELECT 'vente', count(*) FROM vente
UNION ALL SELECT 'ligne_vente', count(*) FROM ligne_vente
UNION ALL SELECT 'paiement', count(*) FROM paiement
UNION ALL SELECT 'approvisionnement', count(*) FROM approvisionnement
UNION ALL SELECT 'ligne_approvisionnement', count(*) FROM ligne_approvisionnement
UNION ALL SELECT 'mouvement_stock', count(*) FROM mouvement_stock
UNION ALL SELECT 'conflit_sync', count(*) FROM conflit_sync
ORDER BY nb_lignes DESC;
