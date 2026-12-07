-- =====================================================================
-- Projet 10 : Sodistri Littoral (PCA/PRA)
-- Fichier  : 09_simulation_conflit.sql
-- Role     : simuler et resoudre un conflit agence / siege
-- Prerequis: 01_tables.sql, 02_donnees.sql et 08_integrite_metier.sql
-- =====================================================================

\set ON_ERROR_STOP on

BEGIN;

-- Toute la démonstration est encapsulée dans une transaction qui sera
-- annulée à la fin : le jeu de données réel reste donc inchangé.

-- On choisit un client existant et on conserve sa version avant conflit.
CREATE TEMP TABLE tmp_conflit_client ON COMMIT DROP AS
SELECT c.client_id,
       c.agence_creation_id,
       c.nom AS nom_initial,
       c.telephone AS telephone_initial,
       c.ville AS ville_initiale
FROM client c
ORDER BY c.client_id
LIMIT 1;

-- Version produite hors connexion par l'agence.
-- Elle représente l'état local qui attend d'être resynchronisé.
CREATE TEMP TABLE tmp_version_agence ON COMMIT DROP AS
SELECT client_id,
       agence_creation_id,
       nom_initial || ' (version agence)' AS nom,
       telephone_initial,
       ville_initiale
FROM tmp_conflit_client;

-- Version différente produite au siège.
-- Elle représente une modification concurrente réalisée au siège.
CREATE TEMP TABLE tmp_version_siege ON COMMIT DROP AS
SELECT client_id,
       agence_creation_id,
       nom_initial || ' (version siege)' AS nom,
       telephone_initial,
       ville_initiale
FROM tmp_conflit_client;

-- Détection : les deux versions divergent sur la même ligne.
-- Les versions sont stockées en JSON texte pour rester génériques.
INSERT INTO conflit_sync (
    agence_id, table_concernee, id_enregistrement,
    valeur_agence, valeur_siege, resolution
)
SELECT c.agence_creation_id,
       'client',
       c.client_id::text,
       json_build_object('nom', a.nom, 'telephone', a.telephone_initial,
                         'ville', a.ville_initiale)::text,
       json_build_object('nom', s.nom, 'telephone', s.telephone_initial,
                         'ville', s.ville_initiale)::text,
       'en_attente'
FROM tmp_conflit_client c
JOIN tmp_version_agence a USING (client_id)
JOIN tmp_version_siege s USING (client_id)
WHERE a.nom <> s.nom;

SELECT 'conflit_detecte' AS etape, count(*) AS nb
FROM conflit_sync
WHERE table_concernee = 'client'
  AND resolution = 'en_attente'
  AND id_enregistrement = (SELECT client_id::text FROM tmp_conflit_client);

-- Résolution choisie pour la démonstration : priorité au siège.
-- Dans une vraie application, cette décision pourrait être manuelle.
UPDATE client c
SET nom = s.nom,
    telephone = s.telephone_initial,
    ville = s.ville_initiale,
    updated_at = now()
FROM tmp_version_siege s
WHERE c.client_id = s.client_id;

UPDATE conflit_sync
SET resolution = 'siege'
WHERE table_concernee = 'client'
  AND id_enregistrement = (SELECT client_id::text FROM tmp_conflit_client)
  AND resolution = 'en_attente';

SELECT c.client_id, c.nom, cs.resolution
FROM client c
JOIN conflit_sync cs ON cs.id_enregistrement = c.client_id::text
WHERE c.client_id = (SELECT client_id FROM tmp_conflit_client)
ORDER BY cs.conflit_id DESC
LIMIT 1;

ROLLBACK;

SELECT 'simulation_conflit_terminee' AS statut,
       'ROLLBACK : les donnees de demonstration restent inchangees' AS detail;
