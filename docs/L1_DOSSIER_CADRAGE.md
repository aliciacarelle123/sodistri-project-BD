# Livrable L1 : Dossier de Cadrage — Projet 10
**Projet :** Réseau d'agences : continuité de service face aux pannes et coupures  
**Organisation fictive :** Sodistri Littoral (Siège à Douala ; Agences à Yaoundé, Bafoussam, Kribi)  
**SGBD retenu :** PostgreSQL 16  

---

## 1. Contexte et Problématique
La PME **Sodistri Littoral** distribue des produits de grande consommation depuis son siège central de **Douala** et ses trois agences régionales (**Yaoundé, Bafoussam, Kribi**)[cite: 18]. L'exploitation quotidienne est fortement perturbée par les coupures d'électricité récurrentes, l'instabilité des liaisons Internet inter-sites et un budget informatique contraint[cite: 18]. Récemment, une panne physique du disque dur du serveur central a entraîné la perte de plusieurs jours d'historique de ventes[cite: 18].

**Problématique :**  
> *Comment concevoir sous PostgreSQL une architecture de base de données distribuée, résiliente et économiquement viable capable de garantir l'intégrité des ventes et des stocks d'un réseau d'agences face aux coupures électriques, aux déconnexions réseau et aux pannes matérielles ?*[cite: 18]

## 2. Justification du choix de PostgreSQL 16
* **Coût de licence nul (Open-Source) :** Répond directement aux contraintes budgétaires de la PME[cite: 18].
* **Haute disponibilité et réplication natives :** *Streaming Replication* physique via slots de réplication sans logiciel tiers payant.
* **Restauration à un instant donné (PITR) :** Archivage continu des journaux *Write-Ahead Logging* (WAL) permettant d'annuler une erreur humaine à la seconde près[cite: 18].
* **Partitionnement déclaratif :** Découpage natif par agence (`PARTITION BY LIST(agence_id)`) améliorant les performances locales et consolidées[cite: 18].

## 3. Objectifs mesurables (SLA cibles)
| Indicateur | Définition | Cible retenue pour Sodistri Littoral |
| :--- | :--- | :--- |
| **RTO (Bascule Siège)** | Temps maximal d'interruption lors d'une coupure serveur primaire | **< 30 secondes** (promotion du réplica chaud) |
| **RPO (Mode connecté)** | Perte maximale de données lors d'un arrêt brutal | **0 seconde** (réplication streaming en temps réel) |
| **RTO (Sinistre disque / PITR)** | Temps de reconstruction complète depuis sauvegarde + WAL | **< 15 minutes** |
| **RPO (Sinistre majeur / PITR)** | Perte maximale après corruption ou suppression accidentelle | **0 seconde** (restauration au timestamp exact avant incident) |
| **Autonomie hors-ligne** | Durée maximale de vente en agence sans liaison Internet | **Jusqu'à 72 heures** avec resynchronisation sans perte |

## 4. Périmètre du projet
* **Inclus (In-Scope) :** Modélisation 3FN (14 tables), génération de 100 000+ ventes, sécurité par rôles et *Row-Level Security* (RLS), indexation B+ et partitionnement par agence, architecture Docker unifiée (Primaire + WAL + Réplica + Agence), simulation de 3 pannes réelles, resynchronisation offline et PCA/PRA complet[cite: 3, 18, 21].
* **Hors périmètre (Out-of-Scope) :** Comptabilité générale, gestion de la paie, interface graphique ERP lourde.

## 5. Acteurs et Règles de Gestion (RG)
### Profils PostgreSQL
* **`sodistri_admin` (DBA Siège) :** Administration complète, sauvegarde, restauration, réplication.
* **`sodistri_direction` (`user_direction`) :** Lecture consolidée sur toutes les agences via vues et politiques RLS globales.
* **`sodistri_agence` (`user_gerant_dla`) :** Lecture/écriture restreinte aux données de sa propre agence via *Row-Level Security* (`agence_id = 1`), sans droit `DELETE` ni `TRUNCATE`.

### Règles de gestion clés
1. **RG1 (Clés sans collision offline) :** Utilisation d'identifiants `UUID` pour les ventes, clients et mouvements afin d'éviter tout conflit lors de la fusion après coupure réseau[cite: 21].
2. **RG2 (Cohérence des stocks) :** Stock positif obligatoire en mode connecté (`CHECK (quantite_dispo >= 0)`). En mode déconnecté, toute vente excédant le stock siège lors de la fusion est conservée et consignée dans `journal_conflits_sync`[cite: 21].
3. **RG3 (Traçabilité automatique) :** Chaque insertion dans `ligne_vente` déclenche le trigger `trg_ligne_vente_stock` qui décrémente `stock_agence` et écrit une trace immuable dans `mouvement_stock`[cite: 21].
4. **RG4 (Affectation agence) :** Un employé ne peut enregistrer une vente que pour l'agence à laquelle il est rattaché[cite: 21].
