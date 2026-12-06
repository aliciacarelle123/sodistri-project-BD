# Dossier de conception — Sodistri Littoral

## 1. Périmètre du modèle

Le modèle couvre les agences, leurs employés, les clients, le catalogue de produits, les fournisseurs, les stocks, les mouvements de stock, les ventes, les paiements, les approvisionnements et les conflits détectés lors de la resynchronisation d’une agence déconnectée.

Le diagramme conceptuel est fourni dans [`mcd.mmd`](./mcd.mmd). Il peut être rendu avec Mermaid ou avec la commande suivante depuis la racine du dépôt :

```bash
manus-render-diagram docs/mcd.mmd docs/mcd.png
```

## 2. MLD relationnel

Notation : `PK` = clé primaire, `FK` = clé étrangère, `UK` = contrainte d’unicité.

```text
AGENCE(
  agence_id PK,
  nom UK,
  ville,
  type,
  telephone
)

EMPLOYE(
  employe_id PK,
  agence_id FK -> AGENCE.agence_id,
  nom,
  prenom,
  role,
  email UK,
  date_embauche
)

CLIENT(
  client_id PK,
  agence_creation_id FK -> AGENCE.agence_id,
  nom,
  telephone,
  ville,
  date_creation,
  updated_at
)

FOURNISSEUR(
  fournisseur_id PK,
  nom,
  ville,
  telephone
)

CATEGORIE(
  categorie_id PK,
  libelle UK
)

PRODUIT(
  produit_id PK,
  categorie_id FK -> CATEGORIE.categorie_id,
  fournisseur_id FK -> FOURNISSEUR.fournisseur_id,
  libelle,
  prix_unitaire,
  actif,
  updated_at
)

STOCK_AGENCE(
  agence_id PK, FK -> AGENCE.agence_id,
  produit_id PK, FK -> PRODUIT.produit_id,
  quantite,
  seuil_alerte,
  updated_at
)

MOUVEMENT_STOCK(
  mouvement_id PK,
  agence_id FK -> AGENCE.agence_id,
  produit_id FK -> PRODUIT.produit_id,
  type,
  quantite,
  date_mouvement,
  reference_type,
  reference_id
)

VENTE(
  agence_id PK, FK -> AGENCE.agence_id,
  vente_id PK,
  client_id FK -> CLIENT.client_id NULL,
  employe_id FK -> EMPLOYE.employe_id,
  date_vente,
  montant_total,
  statut,
  origine
)

LIGNE_VENTE(
  agence_id PK, FK -> VENTE.agence_id,
  vente_id PK, FK -> VENTE.vente_id,
  numero_ligne PK,
  produit_id FK -> PRODUIT.produit_id,
  quantite,
  prix_unitaire
)

PAIEMENT(
  paiement_id PK,
  agence_id FK -> VENTE.agence_id,
  vente_id FK -> VENTE.vente_id,
  mode,
  montant,
  date_paiement
)

APPROVISIONNEMENT(
  appro_id PK,
  agence_id FK -> AGENCE.agence_id,
  fournisseur_id FK -> FOURNISSEUR.fournisseur_id,
  date_commande,
  date_reception,
  statut
)

LIGNE_APPROVISIONNEMENT(
  appro_id PK, FK -> APPROVISIONNEMENT.appro_id,
  produit_id PK, FK -> PRODUIT.produit_id,
  quantite,
  cout_unitaire
)

CONFLIT_SYNC(
  conflit_id PK,
  agence_id FK -> AGENCE.agence_id,
  table_concernee,
  id_enregistrement,
  valeur_agence,
  valeur_siege,
  resolution,
  date_detection
)
```

## 3. Justification des choix de clés

- `agence_id` est une clé entière générée par PostgreSQL pour identifier les sites.
- `client_id`, `vente_id` et `mouvement_id` utilisent des UUID afin qu’une agence déconnectée puisse créer des enregistrements avec un risque réduit de collision lors de la synchronisation.
- `vente` possède une clé primaire composée `(agence_id, vente_id)`. L’identifiant d’agence est inclus pour préparer le partitionnement par agence et garantir l’unicité locale et globale de la vente.
- `ligne_vente` possède la clé `(agence_id, vente_id, numero_ligne)` : un numéro de ligne n’est unique qu’à l’intérieur d’une vente et d’une agence.
- `stock_agence` possède la clé `(agence_id, produit_id)` puisqu’il ne peut exister qu’un stock courant par produit et par agence.
- `ligne_approvisionnement` possède la clé `(appro_id, produit_id)` afin qu’un produit n’apparaisse qu’une seule fois dans une commande d’approvisionnement.

## 4. Normalisation

Le modèle respecte la troisième forme normale dans son périmètre principal :

- **1FN** : les colonnes sont atomiques et les lignes de détail sont séparées dans `ligne_vente` et `ligne_approvisionnement` ;
- **2FN** : les attributs non-clés des tables à clé composée dépendent de toute la clé ; par exemple, la quantité de `stock_agence` dépend du couple agence-produit ;
- **3FN** : les informations d’une agence, d’un produit, d’un fournisseur ou d’un client sont stockées dans leur table propre et ne sont pas répétées dans les ventes ou les lignes.

Deux dénormalisations sont volontaires :

1. `vente.montant_total` est stocké pour accélérer les agrégations de chiffre d’affaires. Il est recalculé dans le script de génération et devra être protégé par une procédure ou un déclencheur dans une évolution du projet.
2. `ligne_vente.prix_unitaire` conserve le prix historique au moment de la vente. Il ne doit pas être remplacé lorsque le prix courant de `produit` change.

Le stock courant est matérialisé dans `stock_agence` pour les lectures opérationnelles rapides. Le journal `mouvement_stock` reste la source de traçabilité et permet de contrôler que le stock correspond à la somme des mouvements.

## 5. Dictionnaire de données

### 5.1 Référentiel et acteurs

| Table | Colonne | Type | Contraintes | Description |
|---|---|---|---|---|
| `agence` | `agence_id` | integer | PK, identity | Identifiant du siège ou d’une agence |
| `agence` | `nom` | varchar(100) | NOT NULL, UNIQUE | Nom du site |
| `agence` | `ville` | varchar(60) | NOT NULL | Ville du site |
| `agence` | `type` | varchar(10) | NOT NULL, défaut `agence`, CHECK | `siege` ou `agence` |
| `agence` | `telephone` | varchar(20) | facultatif | Téléphone fictif du site |
| `employe` | `employe_id` | integer | PK, identity | Identifiant de l’employé |
| `employe` | `agence_id` | integer | FK, NOT NULL | Agence de rattachement |
| `employe` | `nom`, `prenom` | varchar(60) | NOT NULL | Identité fictive de l’employé |
| `employe` | `role` | varchar(30) | NOT NULL, CHECK | Vendeur, responsable, direction ou administrateur BD |
| `employe` | `email` | varchar(100) | NOT NULL, UNIQUE | Adresse professionnelle fictive |
| `employe` | `date_embauche` | date | NOT NULL, défaut courant | Date d’entrée |
| `client` | `client_id` | uuid | PK, défaut UUID | Identifiant sans collision pour la synchronisation |
| `client` | `agence_creation_id` | integer | FK, NOT NULL | Site ayant créé le client |
| `client` | `nom` | varchar(100) | NOT NULL | Nom fictif du client |
| `client` | `telephone`, `ville` | varchar | facultatif | Coordonnées fictives |
| `client` | `date_creation` | timestamptz | NOT NULL, défaut now | Date de création |
| `client` | `updated_at` | timestamptz | NOT NULL, défaut now | Dernière modification |
| `fournisseur` | `fournisseur_id` | integer | PK, identity | Identifiant du fournisseur |
| `fournisseur` | `nom` | varchar(100) | NOT NULL | Nom du fournisseur fictif |
| `fournisseur` | `ville`, `telephone` | varchar | facultatif | Coordonnées du fournisseur |
| `categorie` | `categorie_id` | integer | PK, identity | Identifiant de catégorie |
| `categorie` | `libelle` | varchar(60) | NOT NULL, UNIQUE | Libellé de catégorie |
| `produit` | `produit_id` | integer | PK, identity | Identifiant du produit |
| `produit` | `categorie_id`, `fournisseur_id` | integer | FK, NOT NULL | Catégorie et fournisseur du produit |
| `produit` | `libelle` | varchar(120) | NOT NULL | Désignation commerciale |
| `produit` | `prix_unitaire` | numeric(12,2) | NOT NULL, CHECK >= 0 | Prix de vente en FCFA |
| `produit` | `actif` | boolean | NOT NULL, défaut vrai | Produit encore commercialisé |
| `produit` | `updated_at` | timestamptz | NOT NULL, défaut now | Date de mise à jour |

### 5.2 Stock et mouvements

| Table | Colonne | Type | Contraintes | Description |
|---|---|---|---|---|
| `stock_agence` | `agence_id`, `produit_id` | integer | PK composée, FK | Couple site-produit |
| `stock_agence` | `quantite` | integer | NOT NULL, défaut 0, CHECK >= 0 | Stock courant disponible |
| `stock_agence` | `seuil_alerte` | integer | NOT NULL, défaut 10, CHECK >= 0 | Seuil de réapprovisionnement |
| `stock_agence` | `updated_at` | timestamptz | NOT NULL, défaut now | Dernière mise à jour du stock |
| `mouvement_stock` | `mouvement_id` | uuid | PK, défaut UUID | Identifiant du mouvement |
| `mouvement_stock` | `agence_id`, `produit_id` | integer | FK, NOT NULL | Site et produit concernés |
| `mouvement_stock` | `type` | varchar(12) | NOT NULL, CHECK | Entrée, sortie, transfert ou ajustement |
| `mouvement_stock` | `quantite` | integer | NOT NULL, CHECK > 0 | Delta du mouvement |
| `mouvement_stock` | `date_mouvement` | timestamptz | NOT NULL, défaut now | Date du mouvement |
| `mouvement_stock` | `reference_type`, `reference_id` | varchar | facultatif | Origine métier du mouvement |

### 5.3 Ventes et paiements

| Table | Colonne | Type | Contraintes | Description |
|---|---|---|---|---|
| `vente` | `agence_id`, `vente_id` | integer, uuid | PK composée, FK pour agence | Identité de la vente et site émetteur |
| `vente` | `client_id` | uuid | FK, nullable | Client ; NULL pour une vente comptoir |
| `vente` | `employe_id` | integer | FK, NOT NULL | Vendeur ayant saisi la vente |
| `vente` | `date_vente` | timestamptz | NOT NULL, défaut now | Date et heure de vente |
| `vente` | `montant_total` | numeric(14,2) | NOT NULL, CHECK >= 0 | Total dénormalisé des lignes |
| `vente` | `statut` | varchar(20) | NOT NULL, CHECK | En cours, payée ou annulée |
| `vente` | `origine` | varchar(12) | NOT NULL, CHECK | Locale ou synchronisée |
| `ligne_vente` | `agence_id`, `vente_id`, `numero_ligne` | integer, uuid, integer | PK composée, FK | Identité de la ligne |
| `ligne_vente` | `produit_id` | integer | FK, NOT NULL | Produit vendu |
| `ligne_vente` | `quantite` | integer | NOT NULL, CHECK > 0 | Quantité vendue |
| `ligne_vente` | `prix_unitaire` | numeric(12,2) | NOT NULL, CHECK >= 0 | Prix historique de la ligne |
| `paiement` | `paiement_id` | uuid | PK, défaut UUID | Identifiant du paiement |
| `paiement` | `agence_id`, `vente_id` | integer, uuid | FK composée, NOT NULL | Vente réglée |
| `paiement` | `mode` | varchar(20) | NOT NULL, CHECK | Espèces, mobile money, carte ou virement |
| `paiement` | `montant` | numeric(14,2) | NOT NULL, CHECK > 0 | Montant payé |
| `paiement` | `date_paiement` | timestamptz | NOT NULL, défaut now | Date du règlement |

### 5.4 Approvisionnement et synchronisation

| Table | Colonne | Type | Contraintes | Description |
|---|---|---|---|---|
| `approvisionnement` | `appro_id` | integer | PK, identity | Identifiant de commande |
| `approvisionnement` | `agence_id`, `fournisseur_id` | integer | FK, NOT NULL | Agence demandeuse et fournisseur |
| `approvisionnement` | `date_commande` | date | NOT NULL, défaut courant | Date de commande |
| `approvisionnement` | `date_reception` | date | facultatif, CHECK | Date de réception, après commande |
| `approvisionnement` | `statut` | varchar(20) | NOT NULL, CHECK | Commandée, reçue ou annulée |
| `ligne_approvisionnement` | `appro_id`, `produit_id` | integer | PK composée, FK | Produit commandé dans la commande |
| `ligne_approvisionnement` | `quantite` | integer | NOT NULL, CHECK > 0 | Quantité commandée |
| `ligne_approvisionnement` | `cout_unitaire` | numeric(12,2) | NOT NULL, CHECK >= 0 | Coût d’achat unitaire |
| `conflit_sync` | `conflit_id` | integer | PK, identity | Identifiant du conflit |
| `conflit_sync` | `agence_id` | integer | FK, NOT NULL | Agence concernée |
| `conflit_sync` | `table_concernee` | varchar(40) | NOT NULL | Table ayant divergé |
| `conflit_sync` | `id_enregistrement` | varchar(40) | NOT NULL | Identifiant de l’enregistrement concerné |
| `conflit_sync` | `valeur_agence`, `valeur_siege` | text | facultatif | Versions concurrentes à comparer |
| `conflit_sync` | `resolution` | varchar(30) | NOT NULL, CHECK | En attente, siège, agence ou fusion |
| `conflit_sync` | `date_detection` | timestamptz | NOT NULL, défaut now | Date de détection |

## 6. Règles de gestion principales

1. Une agence possède plusieurs employés, clients, ventes et approvisionnements.
2. Un employé est rattaché à une seule agence et ne peut saisir que des ventes de cette agence.
3. Une vente contient au moins une ligne et chaque quantité vendue est strictement positive.
4. Le stock courant ne peut jamais être négatif.
5. Un paiement est rattaché à une vente existante et doit être strictement positif.
6. Une date de réception ne peut pas précéder la date de commande.
7. Une vente comptoir peut ne pas avoir de client.
8. Le prix de la ligne de vente est figé afin de conserver l’historique même si le prix du catalogue change.
9. Les mouvements sont des deltas ; le stock courant est contrôlé par rapport à leur somme.
10. Une agence déconnectée peut créer des UUID localement ; les divergences sont enregistrées dans `conflit_sync`.
