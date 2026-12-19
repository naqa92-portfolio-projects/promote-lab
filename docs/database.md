# Faire évoluer la base

Une image se remplace, une base se transforme. Chaque environnement a la sienne, et une version arrive avec ses migrations : du même commit, testées en staging, relues dans la même PR de prod.

## Une version et ses migrations

```mermaid
flowchart LR
  B["<b>1. Base</b><br/>PostgreSQL prêt"] --> M["<b>2. Migrations</b><br/>appliquées"]
  M --> A["<b>3. Application</b><br/>canary"]
  M -.->|échec| S["la version en place<br/>continue"]
```

| Étape | Qui s'en charge |
|---|---|
| Écrire | un fichier SQL dans `migrations/sql` de `promote-lab-app`, à côté du code qui en a besoin |
| Transporter | la CI les ajoute à `deploy/staging/` avec le digest ; la promotion les recopie en prod |
| Contrôler | `check` compare `deploy/<env>/migrations.yaml` au commit inscrit dans l'image |
| Appliquer | Atlas Operator, avant l'application : Argo CD attend qu'il ait fini |

PostgreSQL est géré par CloudNativePG. Argo CD peut le créer et le modifier, jamais le supprimer : si son manifeste quitte Git, la base reste.

## Deux versions sur un seul schéma

Pendant un canary, l'ancienne et la nouvelle version lisent la même base. Une migration ne doit donc jamais casser la version en place : on ajoute d'abord, on retire dans une version suivante.

```sql
-- La valeur par défaut laisse la version précédente écrire des notes sans connaître la colonne.
ALTER TABLE notes ADD COLUMN author text NOT NULL DEFAULT 'anonyme';
```

La CI le vérifie avant la fusion : elle lance l'image de la prod sur le nouveau schéma. Une colonne ajoutée passe, et le canary l'a confirmé : 3 320 requêtes servies par les deux versions, aucune erreur. Une colonne renommée arrête la PR :

```text
base illisible : column "text" does not exist
```

## Ce qui se passe quand ça échoue

| Situation | Résultat | Constaté |
|---|---|---|
| La migration échoue sur les données en place | elle est annulée en entier et bloque le déploiement ; l'ancienne version continue | 104 requêtes sur 104 réussies, données intactes |
| La nouvelle version est mauvaise | annuler la PR de prod ramène l'image ; le schéma et les données restent | v26 de retour en 19 s sur le schéma de v29, 1 700 requêtes sans erreur |
| Le manifeste de la base disparaît de Git | Argo CD signale l'écart et ne supprime rien | `PruneSkipped`, même base |

Le premier cas passe toutes les vérifications de la CI : sa base est neuve, sans les données qui posent problème. C'est staging, dont la base a un passé, qui l'arrête avant la prod.

## Essayer

Chaque preview reçoit sa propre base, vide, avec les migrations de sa branche. Elle disparaît avec la PR.

```bash
devbox run -- task dev     # l'application, PostgreSQL et les migrations
devbox run -- task hash    # après l'ajout d'un fichier SQL
devbox run -- task test    # sur une base neuve et migrée
devbox run -- task compat  # l'image de la prod marche-t-elle encore ?
```
