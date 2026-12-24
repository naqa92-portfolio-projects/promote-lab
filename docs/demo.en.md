# Demo

The full journey of a version, to play after `task up`. Each command fails if the expected reaction does not happen. The commands print in French; their output is shown as is, from several runs, hence the different version numbers.

## 1. Where each environment stands

```bash
devbox run -- task status
```

```text
ENV       VERSION  DIGEST                PAGE
staging   v37      sha256:f44d057ada90   http://staging.localtest.me:8088
prod      v37      sha256:f44d057ada90   http://prod.localtest.me:8088
```

The same digest on both sides: it is the same image, byte for byte.

## 2. A version sets off

```bash
devbox run -- task release
```

```text
   6s  build lancé
 341s  v37 reçoit ses premières requêtes en staging
 443s  PR de prod ouverte
```

Nobody steps in: CI builds the image and proposes it for staging, in a PR that GitHub merges as soon as the check passes. Once the test passes in staging, the production PR opens.

The chain stops at a PR. It changes the version and its digest, and the migrations when the version brings some:

![The production PR, opened by the workflow](img/pr-prod.png)

## 3. Releasing to production

```bash
devbox run -- task demo:canary
```

The command approves and merges the PR, then queries production forty times per line. Excerpt:

```text
  19s  PR 45 fusionnée
  20s  Healthy      trafic 100/0   40 × v31
  42s  Paused       trafic 80/20   31 × v31, 9 × v37
  70s  Progressing  trafic 80/20   32 × v31, 8 × v37
  92s  Paused       trafic 50/50   19 × v31, 21 × v37
 101s  Healthy      trafic 100/0   40 × v37
```

The announced split is the one users really see. At the end, v37 becomes the stable version and takes over the 100%.

![Argo Rollouts during the analysis, at 20% of traffic](img/canary.png)

## 4. A failure staging could not see

```bash
devbox run -- task demo:broken
```

**Injected failure.** I kept the tested image and deliberately configured production to fail 30% of page requests on the canary. Staging used a different configuration, so its successful test could not catch this. The gateway initially sent only 20% of traffic to the canary.

```text
  52s  PR 20 fusionnée
  58s  Paused       trafic 80/20   3 × erreur, 37 × v5
  80s  Paused       trafic 80/20   4 × erreur, 36 × v5
  89s  Degraded     trafic 100/0   40 × v5
  95s  après le retour en arrière : 40 × v5
```

The canary is withdrawn 37 seconds after the merge, with nobody stepping in. Only requests sent to the new version could fail.

## 5. Bringing Git back in line with production

```bash
devbox run -- task demo:rollback
```

**Why I reverted the PR.** All 40 requests were already reaching v5, but the rollout was still `Degraded`. Routing traffic back had left the faulty configuration in Git, the source Argo CD reads. I reverted the PR to restore the desired state. The final check shows both `Healthy` and 40 responses from v5.

```text
   1s  à annuler : demo: configuration de prod qui échoue (#20)
  45s  PR 21 fusionnée
  50s  Healthy      trafic 100/0   40 × v5
```

The same move returns to a previous version: see [Operations](operations.md).

## 6. Skipping staging

```bash
devbox run -- task demo:untested
```

```text
Signature de la CI sur l'image jamais testée :
  valide
En staging :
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

A direct push is rejected, even with one of the repository's deploy keys:

```text
remote: error: GH013: Repository rule violations found for refs/heads/main.
remote: - Changes must be made through a pull request.
remote: - Required status check "check" is expected.
```

And the production PR cannot be merged without an approval: `the base branch policy prohibits the merge`.

## 8. Stopping the gatekeeper

```bash
devbox run -- task demo:no-kyverno
```

Without Kyverno, nobody reads the attestations. The API server therefore closes production itself, without touching the running application:

```text
   0s  Kyverno arrêté : même l'image de la prod actuelle est refusée
   1s  la prod répond toujours : 40 × v5
   1s  Kyverno relancé
  39s  image contrôlée et acceptée de nouveau
```
