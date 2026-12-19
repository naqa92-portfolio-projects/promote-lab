# Demo

The full journey of a version, to play after `task up`. Each command fails if the expected reaction does not happen. The commands print in French; their output is shown as is.

## 1. Where each environment stands

```bash
devbox run -- task status
```

```text
ENV       VERSION  DIGEST                PAGE
dev       v1       sha256:ab40532bd332   http://dev.localtest.me:8088
staging   v1       sha256:ab40532bd332   http://staging.localtest.me:8088
prod      v1       sha256:ab40532bd332   http://prod.localtest.me:8088
```

Three environments, a single digest: it is the same image, byte for byte.

## 2. A version sets off

```bash
devbox run -- task release
```

```text
   9s  build lancé
 198s  v3 servie en dev
 256s  v3 servie en staging
 293s  PR de prod ouverte
```

Nobody steps in: CI builds the image and writes it to dev, then each passing test moves the version forward. Most of the time goes to the build and the scan.

The chain stops at a PR. It changes the version and its digest, nothing else:

![The production PR, opened by the workflow](img/pr-prod.png)

## 3. Releasing to production

```bash
devbox run -- task demo:canary
```

The command merges the PR, then queries production forty times per line. Excerpt:

```text
   7s  PR 7 fusionnée
   8s  Healthy      trafic 100/0   40 × v1
  17s  Paused       trafic 80/20   32 × v1, 8 × v3
  48s  Progressing  trafic 80/20   32 × v1, 8 × v3
  66s  Paused       trafic 50/50   18 × v1, 22 × v3
  84s  Healthy      trafic 100/0   40 × v3
```

The announced split is the one users really see. At the end, v3 becomes the stable version and takes over the 100%.

![Argo Rollouts during the analysis, at 20% of traffic](img/canary.png)

## 4. A failure staging could not see

```bash
devbox run -- task demo:broken
```

The same image, with a production configuration that makes 30% of pages fail. Neither dev nor staging uses that configuration: their tests stay green.

```text
  46s  PR 8 fusionnée
  51s  Paused       trafic 80/20   1 × erreur, 39 × v3
  74s  Paused       trafic 80/20   6 × erreur, 34 × v3
  83s  Degraded     trafic 100/0   40 × v3
  88s  après le retour en arrière : 40 × v3
```

The canary is withdrawn 37 seconds after the merge, with nobody stepping in. Only requests sent to the new version could fail.

## 5. Bringing Git back in line with production

```bash
devbox run -- task demo:rollback
```

The canary protected users, but Git still describes the broken configuration. The command reverts the PR:

```text
   1s  à annuler : demo: configuration de prod qui échoue (#8)
  36s  PR 9 fusionnée
  42s  Healthy      trafic 100/0   40 × v3
```

The same move returns to a previous version: see [Operations](operations.md).

## 6. Skipping staging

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

The image comes from the right CI and its signature is valid. It lacks the attestation that only staging delivers, so Kyverno rejects it.

## 7. Bypassing the promotion

A hand-edited `deploy/prod/app.yaml` does not pass CI:

```text
<   replicas: 9
>   replicas: 4
prod : deploy/prod/app.yaml ne vient pas du chart ; lancer scripts/render.sh prod
```

And `main` rejects a direct push: `Changes must be made through a pull request`.
