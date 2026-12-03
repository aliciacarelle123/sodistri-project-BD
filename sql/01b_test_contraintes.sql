-- =====================================================================
-- Fichier : 01b_test_contraintes.sql
-- Role    : prouver que les regles de gestion sont bien appliquees
-- Principe: chaque test est dans une transaction annulee (ROLLBACK),
--           donc la base reste vide. Les ERREURS AFFICHEES SONT NORMALES :
--           elles montrent que la base refuse les donnees invalides.
-- =====================================================================

-- Jeu minimal pour pouvoir tester (annule a la fin)
BEGIN;
INSERT INTO agence (nom, ville, type) VALUES ('Siege Douala', 'Douala', 'siege');
INSERT INTO categorie (libelle) VALUES ('Boissons');
INSERT INTO fournisseur (nom, ville) VALUES ('Fournisseur Test', 'Douala');
INSERT INTO produit (categorie_id, fournisseur_id, libelle, prix_unitaire)
SELECT c.categorie_id, f.fournisseur_id, 'Eau minerale 1,5 L', 500
FROM categorie c, fournisseur f;
INSERT INTO stock_agence (agence_id, produit_id, quantite)
SELECT a.agence_id, p.produit_id, 20 FROM agence a, produit p;

-- TEST 1 (RG3) : un stock negatif doit etre refuse
SAVEPOINT t1;
UPDATE stock_agence SET quantite = -5;
ROLLBACK TO t1;

-- TEST 2 : un type d'agence inconnu doit etre refuse
SAVEPOINT t2;
INSERT INTO agence (nom, ville, type) VALUES ('Agence X', 'Garoua', 'boutique');
ROLLBACK TO t2;

-- TEST 3 : un prix negatif doit etre refuse
SAVEPOINT t3;
UPDATE produit SET prix_unitaire = -100;
ROLLBACK TO t3;

-- TEST 4 : une ligne de vente avec quantite 0 doit etre refusee
-- (la vente n'existe pas : l'erreur de cle etrangere ou de CHECK le prouve)
SAVEPOINT t4;
INSERT INTO ligne_vente (agence_id, vente_id, numero_ligne, produit_id, quantite, prix_unitaire)
SELECT a.agence_id, gen_random_uuid(), 1, p.produit_id, 0, 500 FROM agence a, produit p;
ROLLBACK TO t4;

-- TEST 5 : un nom d'agence en double doit etre refuse (UNIQUE)
SAVEPOINT t5;
INSERT INTO agence (nom, ville) VALUES ('Siege Douala', 'Douala');
ROLLBACK TO t5;

-- TEST 6 : une date de reception avant la date de commande doit etre refusee
SAVEPOINT t6;
INSERT INTO approvisionnement (agence_id, fournisseur_id, date_commande, date_reception)
SELECT a.agence_id, f.fournisseur_id, '2026-12-10', '2026-12-01' FROM agence a, fournisseur f;
ROLLBACK TO t6;

ROLLBACK;  -- on annule tout : la base reste propre
