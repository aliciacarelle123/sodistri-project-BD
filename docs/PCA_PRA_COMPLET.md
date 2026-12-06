# Plan de Continuité et de Reprise d'Activité (PCA / PRA)
**Organisation :** Sodistri Littoral — Réseau multi-sites (Douala, Yaoundé, Bafoussam, Kribi)[cite: 18]  
**Architecture :** PostgreSQL 16 (Primaire + Archivage WAL + Réplica Streaming + Nœuds Agences)[cite: 21]

---

## 1. Analyse d'Impact sur l'Activité (BIA) et Risques
* **Risque 1 — Coupure électrique brutale (Délestage) :** Arrêt non propre du serveur primaire à Douala (`SIGKILL`)[cite: 18, 21].
* **Risque 2 — Défaillance matérielle / Perte de disque :** Corruption ou destruction du volume de données du serveur central (incident déjà vécu par l'entreprise)[cite: 18].
* **Risque 3 — Erreur humaine ou logicielle :** Suppression accidentelle de données (`DELETE` sans clause `WHERE`) immédiatement répliquée sur le nœud secondaire[cite: 18, 21].
* **Risque 4 — Coupure de liaison WAN / Internet :** Isolement d'une agence régionale pendant plusieurs heures ou jours[cite: 18].

## 2. Architecture Technique Résiliente à Coût Maîtrisé
1. **Nœud Primaire (`sodistri-primary`, Douala) :** Base centrale avec checksums matériels activés (`--data-checksums`), `wal_level = replica` et archivage continu (`archive_mode = on`)[cite: 18, 21].
2. **Nœud Réplica Chaud (`sodistri-replica`) :** Synchronisé en continu par *Streaming Replication* via un slot physique dédié (`slot_replica_1`) garantissant qu'aucun segment WAL requis par le réplica n'est purgé prématurément[cite: 21].
3. **Bases Locales d'Agence (ex. `sodistri-agence-kribi`) :** Permettent d'encaisser les ventes localement en autonomie totale en cas de coupure Internet, avant resynchronisation transactionnelle vers le siège[cite: 18, 21].

## 3. Stratégie de Sauvegarde (Complète, Incrémentale et Journaux)
* **Sauvegarde physique complète hebdomadaire (`pg_basebackup`) :** Copie binaire compressée (`-Ft -z`) suivie systématiquement d'une vérification d'intégrité par **`pg_verifybackup`** (`scripts/backup_physique_verif.sh`)[cite: 18, 21].
* **Sauvegarde incrémentale continue (Archivage WAL) :** PostgreSQL 16 ne disposant pas de sauvegarde incrémentale au niveau bloc natif, l'archivage continu des journaux de transactions de 16 Mo (`archive_command`) assure la capture incrémentale de chaque modification entre deux sauvegardes complètes[cite: 21].
* **Sauvegarde logique quotidienne (`pg_dump`) :** Export au format personnalisé (`-Fc`) avec calcul d'empreinte **SHA-256** pour restauration granulaire[cite: 21].

## 4. Matrice des Indicateurs RPO / RTO (Cibles vs Mesures)
| Scénario d'incident | Script associé | RPO Cible | RTO Cible | RPO Mesuré | RTO Mesuré | Preuve associée |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Panne 1 : Arrêt brutal (`kill`)** | `scripts/panne_1_kill.sh` | 0 s | < 30 s | *À relever* | *À relever* | `preuves/panne1.log` |
| **Panne 2 : Perte disque** | `scripts/panne_2_disque.sh` | 0 s | < 15 min | *À relever* | *À relever* | `preuves/panne2.log` |
| **Panne 3 : Suppression + PITR** | `scripts/panne_3_pitr.sh` | 0 s | < 15 min | *À relever* | *À relever* | `preuves/panne3.log` |

## 5. Continuité en Mode Déconnecté et Gestion des Conflits
Lorsqu'une agence (ex. Kribi) perd sa connexion Internet vers Douala :
1. **Fonctionnement autonome :** L'agence enregistre ses ventes sur sa base locale PostgreSQL (`sodistri_kribi_local`) avec génération d'identifiants `UUID v4`[cite: 18, 21].
2. **Protocole de resynchronisation (`sql/13_sync_agence.sql`) :** Un lot transactionnel (`BEGIN ... COMMIT`) injecte les ventes avec `INSERT ... ON CONFLICT (agence_id, vente_id) DO NOTHING` (règle d'immutabilité : **aucune vente encaissée n'est jamais écrasée**)[cite: 21].
3. **Arbitrage des conflits de stock :** Si le stock central devient inférieur à la quantité vendue hors-ligne, la vente est conservée et une alerte est enregistrée dans `journal_conflits_sync` pour transfert inter-agences[cite: 21].
