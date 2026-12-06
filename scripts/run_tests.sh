#!/usr/bin/env bash
set -Eeuo pipefail

# Ces variables permettent de réutiliser le script avec un autre conteneur
# ou une autre base sans modifier le fichier.
CONTAINER_NAME="${PG_CONTAINER:-sodistri_primary}"
DB_NAME="${PGDATABASE:-sodistri}"
DB_USER="${PGUSER:-admin}"
# Le premier argument est le dossier où seront conservés les journaux.
RESULTS_DIR="${1:-./results}"

mkdir -p "$RESULTS_DIR"

command -v docker >/dev/null 2>&1 || {
  echo "Erreur : Docker est requis." >&2
  exit 127
}
docker inspect "$CONTAINER_NAME" >/dev/null 2>&1 || {
  echo "Erreur : conteneur introuvable : $CONTAINER_NAME" >&2
  exit 1
}

# Exécute un fichier SQL dans le conteneur et enregistre sa sortie.
# ON_ERROR_STOP garantit qu'un échec SQL arrête le parcours global.
run_sql() {
  local label="$1"
  local file="$2"
  echo "[TEST] $label"
  docker exec -i "$CONTAINER_NAME" psql \
    -v ON_ERROR_STOP=1 \
    --username="$DB_USER" \
    --dbname="$DB_NAME" < "$file" | tee "$RESULTS_DIR/${label}.log"
}

# Contrôles de cohérence et démonstrations historiques du projet.
run_sql controles sql/02b_controles.sql
run_sql requetes_metier sql/03_requetes_metier.sql
run_sql transactions sql/04_transactions.sql
run_sql optimisation sql/05_optimisation.sql
run_sql partitionnement sql/06_partitionnement.sql
run_sql integrite_metier sql/08_integrite_metier.sql
run_sql tests_integrite_metier sql/08b_test_integrite_metier.sql
run_sql roles sql/10_roles.sql
# Cette simulation se termine par ROLLBACK et ne conserve pas de données.
run_sql simulation_conflit sql/09_simulation_conflit.sql

cat > "$RESULTS_DIR/README.txt" <<EOF
Resultats produits le $(date -u '+%Y-%m-%dT%H:%M:%SZ')
conteneur=$CONTAINER_NAME
base=$DB_NAME
utilisateur=$DB_USER

Les controles critiques C2 a C8 du fichier controles.log doivent renvoyer 0.
La sauvegarde/restauration est volontairement separee car elle necessite une
fenetre de restauration et une confirmation FORCE_RESTORE=1.
EOF

echo "Tests termines. Resultats : $RESULTS_DIR"
