# Démo

Le parcours complet d'une version, à jouer après `task up`. Chaque commande échoue si la réaction attendue n'a pas lieu.

## 1. Où en est chaque environnement

```bash
devbox run -- task status
```

```text
ENV          VERSION  DIGEST                PAGE
integration  v3       sha256:00d9d7bae5ac   http://integration.localtest.me:8088
staging      v3       sha256:00d9d7bae5ac   http://staging.localtest.me:8088
prod         v3       sha256:00d9d7bae5ac   http://prod.localtest.me:8088
```

Trois environnements, un seul digest : c'est la même image, octet pour octet.

## 2. Une version part en promotion

```bash
devbox run -- task release
```

```text
   6s  build lancé
 238s  v5 servie en intégration
 359s  v5 servie en staging
 408s  PR de prod ouverte
```

Personne n'intervient : la CI construit l'image et la propose en intégration, puis chaque test réussi fait avancer la version. L'intégration et staging passent par une PR que GitHub fusionne dès que la CI l'accepte.

La chaîne s'arrête sur une PR. Elle change la version et son digest, rien d'autre :

![La PR de prod, ouverte par le workflow](img/pr-prod.png)

## 3. La mise en production

```bash
devbox run -- task demo:canary
```

La commande approuve et fusionne la PR, puis interroge la prod quarante fois à chaque ligne. Extrait :

```text
  11s  PR 19 fusionnée
  12s  Healthy      trafic 100/0   40 × v3
  30s  Paused       trafic 80/20   32 × v3, 8 × v5
  53s  Progressing  trafic 80/20   32 × v3, 8 × v5
  71s  Paused       trafic 50/50   19 × v3, 21 × v5
  89s  Healthy      trafic 100/0   40 × v5
```

Le partage annoncé est bien celui que voient les utilisateurs. À la fin, v5 devient la version stable et reprend les 100 %.

![Argo Rollouts pendant l'analyse, à 20 % du trafic](img/canary.png)

## 4. Une panne que staging ne pouvait pas voir

```bash
devbox run -- task demo:broken
```

La même image, avec une configuration de prod qui fait échouer 30 % des pages. Ni l'intégration ni staging n'utilisent cette configuration : leurs tests restent verts.

```text
  52s  PR 20 fusionnée
  58s  Paused       trafic 80/20   3 × erreur, 37 × v5
  80s  Paused       trafic 80/20   4 × erreur, 36 × v5
  89s  Degraded     trafic 100/0   40 × v5
  95s  après le retour en arrière : 40 × v5
```

Le canary est retiré 37 secondes après la fusion, sans intervention. Seules les requêtes envoyées à la nouvelle version ont pu échouer.

## 5. Remettre Git d'accord avec la prod

```bash
devbox run -- task demo:rollback
```

Le canary a protégé les utilisateurs, mais Git décrit toujours la configuration cassée. La commande annule la PR :

```text
   1s  à annuler : demo: configuration de prod qui échoue (#20)
  45s  PR 21 fusionnée
  50s  Healthy      trafic 100/0   40 × v5
```

Le même geste revient à une version précédente : voir [Exploitation](operations.md).

## 6. Sauter staging

```bash
devbox run -- task demo:untested
```

```text
Signature de la CI sur l'image jamais testée :
  valide
En intégration :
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

Un push direct est refusé, même avec une deploy key du dépôt :

```text
remote: error: GH013: Repository rule violations found for refs/heads/main.
remote: - Changes must be made through a pull request.
remote: - Required status check "check" is expected.
```

Et la PR de prod ne se fusionne pas sans approbation : `the base branch policy prohibits the merge`.

## 8. Arrêter le gardien

```bash
devbox run -- task demo:no-kyverno
```

Sans Kyverno, plus personne ne lit les attestations. L'API server ferme donc la prod lui-même, sans toucher à l'application en marche :

```text
   0s  Kyverno arrêté : même l'image de la prod actuelle est refusée
   1s  la prod répond toujours : 40 × v5
   1s  Kyverno relancé
  39s  image contrôlée et acceptée de nouveau
```
