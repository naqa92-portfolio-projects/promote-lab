# Avant la fusion

Avant la PR, on essaie les changements sur son poste. Une fois la PR ouverte, on peut demander une adresse temporaire pour sa relecture.

## Sur le poste

Dans `promote-lab-app` :

```bash
devbox run -- task dev    # http://localhost:8080
```

La commande lance aussi PostgreSQL et applique les [migrations](database.md) : 6 s au total, images déjà présentes.

| Ce qui change | Ce qui se passe | Temps mesuré |
|---|---|---|
| `main.py` | l'application redémarre, la même image tourne toujours | 2 s |
| `Dockerfile` ou dépendances | Compose reconstruit l'image et la relance | 2 à 6 s |

Le code est monté dans le conteneur : on développe dans l'image qui sera livrée, sans la reconstruire à chaque essai.

### Variante avec kind et Tilt

Compose reste le choix par défaut. Pour voir une modification non poussée dans un pod, suivre [l’essai kind + Tilt de l’application](https://github.com/naqa92-portfolio-projects/promote-lab-app#variante-locale-avec-kind-et-tilt). Tilt synchronise `main.py` et relance Python dans le même pod. Le cluster local est jetable et indépendant de celui de la livraison. Aucun commit ni label de PR n’est requis.

## Dans la PR

Poser le label `preview` sur une PR de `promote-lab-app` suffit. Dans le cluster, Argo CD lit la liste des PR toutes les 30 secondes et crée un environnement pour chacune :

```mermaid
flowchart LR
  L["<b>PR</b><br/>label preview"] --> CI["<b>CI</b><br/>test, build, scan"]
  CI -->|"image du commit"| N["<b>pr-4</b><br/>namespace dédié"]
  L -->|"lue par Argo CD"| N
  N --> U["pr-4.localtest.me"]
```

| Geste | Résultat | Temps mesuré |
|---|---|---|
| Ouvrir une PR avec le label | la preview répond | 3 min 38, dont 2 min 55 de CI |
| Pousser un commit | la preview passe au nouveau commit, l'ancien répond jusque-là | 2 min 30 |
| Retirer le label ou fermer la PR | l'environnement est supprimé, namespace compris | 70 s |
| Fermer la PR | ses images quittent le registre | 13 s |

La page affiche le commit de la PR, et sa couleur change avec lui :

![Une preview, avec le numéro de la PR et son commit](img/preview.png)

Une preview ne peut pas aller plus loin :

- **Son projet Argo CD n'atteint que les namespaces `pr-*`**, jamais staging ni la prod.
- **Son image ne sert qu'à l'essai** : non signée, donc refusée en prod par Kyverno. Celle qui passe de staging à la prod est construite une seule fois, après la fusion.
- **Une PR de fork n'en reçoit pas** : la CI ne publie pas d'image pour un code inconnu.

## La montrer à quelqu'un

Le cluster est sur un poste, l'adresse `localtest.me` n'y mène que depuis ce poste. Pour partager une preview le temps d'une relecture :

```bash
devbox run -- task preview:share PR=4
```

`cloudflared` affiche une adresse publique en `trycloudflare.com`, sans compte. Elle ne mène qu'à cette preview et disparaît avec Ctrl+C.
