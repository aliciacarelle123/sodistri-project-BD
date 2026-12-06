-- Vérifications à exécuter après une restauration PostgreSQL.
-- Toutes les requêtes sont en lecture seule.

\set ON_ERROR_STOP on

SELECT current_database() AS database_name,
       current_timestamp AS checked_at,
       version() AS postgres_version;

SELECT 'agence' AS table_name, count(*) AS row_count FROM agence
UNION ALL SELECT 'client', count(*) FROM client
UNION ALL SELECT 'produit', count(*) FROM produit
UNION ALL SELECT 'vente', count(*) FROM vente
UNION ALL SELECT 'ligne_vente', count(*) FROM ligne_vente
UNION ALL SELECT 'paiement', count(*) FROM paiement
ORDER BY table_name;

SELECT min(date_vente) AS first_sale,
       max(date_vente) AS last_sale,
       count(*) AS sales_count,
       coalesce(sum(montant_total), 0) AS total_revenue
FROM vente;

-- Contrôle de cohérence : une vente doit avoir au moins une ligne.
SELECT count(*) AS sales_without_line
FROM vente v
WHERE NOT EXISTS (
    SELECT 1
    FROM ligne_vente lv
    WHERE lv.agence_id = v.agence_id
      AND lv.vente_id = v.vente_id
);
