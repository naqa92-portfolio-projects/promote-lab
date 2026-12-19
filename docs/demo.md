# Démo

Le parcours complet d'une version, à jouer après `task up`. Chaque commande échoue si la réaction attendue n'a pas lieu.

## 1. Où en est chaque environnement

```bash
devbox run -- task status
```

```text
ENV       VERSION  DIGEST                PAGE
dev       v1       sha256:ab40532bd332   http://dev.localtest.me:8088
staging   v1       sha256:ab40532bd332   http://staging.localtest.me:8088
prod      v1       sha256:ab40532bd332   http://prod.localtest.me:8088
```

Trois environnements, un seul digest : c'est la même image, octet pour octet.

## 2. Une version part en promotion

```bash
devbox run -- task release
```

```text
   9s  build lancé
 198s  v3 servie en dev
 256s  v3 servie en staging
 293s  PR de prod ouverte
```

Personne n'intervient : la CI construit l'image et l'écrit en dev, puis chaque test réussi fait avancer la version. L'essentiel du temps va au build et au scan.

La chaîne s'arrête sur une PR. Elle change la version et son digest, rien d'autre :

![La PR de prod, ouverte par le workflow](img/pr-prod.png)

## 3. La mise en production

```bash
devbox run -- task demo:canary
```

La commande fusionne la PR, puis interroge la prod quarante fois à chaque ligne. Extrait :

```text
   7s  PR 7 fusionnée
   8s  Healthy      trafic 100/0   40 × v1
  17s  Paused       trafic 80/20   32 × v1, 8 × v3
  48s  Progressing  trafic 80/20   32 × v1, 8 × v3
  66s  Paused       trafic 50/50   18 × v1, 22 × v3
  84s  Healthy      trafic 100/0   40 × v3
```

Le partage annoncé est bien celui que voient les utilisateurs. À la fin, v3 devient la version stable et reprend les 100 %.

![Argo Rollouts pendant l'analyse, à 20 % du trafic](img/canary.png)

## 4. Une panne que staging ne pouvait pas voir

```bash
devbox run -- task demo:broken
```

La même image, avec une configuration de prod qui fait échouer 30 % des pages. Ni dev ni staging n'utilisent cette configuration : leurs tests restent verts.

```text
  46s  PR 8 fusionnée
  51s  Paused       trafic 80/20   1 × erreur, 39 × v3
  74s  Paused       trafic 80/20   6 × erreur, 34 × v3
  83s  Degraded     trafic 100/0   40 × v3
  88s  après le retour en arrière : 40 × v3
```

Le canary est retiré 37 secondes après la fusion, sans intervention. Seules les requêtes envoyées à la nouvelle version ont pu échouer.

## 5. Remettre Git d'accord avec la prod

```bash
devbox run -- task demo:rollback
```

Le canary a protégé les utilisateurs, mais Git décrit toujours la configuration cassée. La commande annule la PR :

```text
   1s  à annuler : demo: configuration de prod qui échoue (#8)
  36s  PR 9 fusionnée
  42s  Healthy      trafic 100/0   40 × v3
```

Le même geste revient à une version précédente : voir [Exploitation](operations.md).

## 6. Sauter staging

```bash
devbox run -- task demo:untested
```

```text
Signature de la CI sur l'image jamais testée :
  valide
En dev :
  pod/try created (server dry run)
En prod :
  refusée : image jamais testée en staging
L'image de la prod actuelle, en prod :
  pod/try created (server dry run)
```

L'image vient de la bonne CI et sa signature est valide. Il lui manque l'attestation que seul le passage en staging délivre, et Kyverno refuse.

## 7. Contourner la promotion

Un `deploy/prod/app.yaml` modifié à la main ne passe pas la CI :

```text
<   replicas: 9
>   replicas: 4
prod : deploy/prod/app.yaml ne vient pas du chart ; lancer scripts/render.sh prod
```

Et `main` refuse un push direct : `Changes must be made through a pull request`.
