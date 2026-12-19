# Decisions

Each choice comes with what it costs and what would change it. What stays out is in the [Roadmap](roadmap.md).

## Build once, promote a digest

Rebuilding for each environment gives three different images: a dependency may have changed in between, and what was tested is no longer what ships. Here CI builds once, and each environment points to the image by its digest, which nobody can move. A tag can be rewritten.

**What it costs**: nothing specific to an environment can go into the image. Every difference goes through configuration.

## One repository for the application, one for deployment

The application's CI can write only one thing elsewhere: the dev version. The second repository's history reads like a release log, with no code commits in between, and a configuration change does not rebuild the image.

**What it costs**: a change that touches both code and its configuration takes two PRs. For a small team with one service, a single repository is a sound choice.

## Folders, not branches

One branch per environment means merging, with its conflicts and omissions. With one folder per environment on `main`, comparing staging and production means comparing two files.

**What it costs**: whoever can merge to `main` can touch every environment. If permissions must differ, `CODEOWNERS` requires a review per folder.

## The final YAML in Git

Argo CD can render a Helm chart itself. The lab renders it earlier, during promotion, and commits the result: the production PR shows exactly what will change in the cluster, and a Helm upgrade changes nothing silently.

**What it costs**: generated files in the repository, and a CI check so that nobody edits them by hand.

## A commit status to move forward

The test runs in the cluster, where the application is reachable, and puts its result on the commit. GitHub then triggers the promotion. CI needs neither cluster access nor waiting logic, and the result stays visible in the history.

| Alternative | Why not here |
|---|---|
| CI waits for the deployment to finish | it needs access to the cluster, and the wait is billed |
| Argo CD Image Updater | follows a registry, does not know whether the version works |
| Kargo | does all of this, with a UI, but adds a controller and its concepts for a single application |
| GitOps Promoter | opens one PR per environment; more useful when there are many |

**What it costs**: a token in the cluster, limited to the statuses of one repository, and about 150 lines of workflow to maintain. Beyond a few services, Kargo becomes the better choice.

## Dev and staging on their own, production by a person

Dev and staging move as soon as the test passes: waiting for an approval would teach nothing. Production requires a merge, because when to release is a decision, not a test result.

**What it costs**: production falls behind if nobody merges. With good test coverage and a proven canary, this step can go.

## An attestation on top of the signature

The signature says that CI built the image. It does not say it was tested: an image built five minutes ago is signed too. Passing staging is therefore attested separately, and Kyverno requires both in production. Not skipping staging no longer depends on everyone's discipline.

The attestation lives in a package of the deployment repository. The repository that promotes therefore has no write access to the image.

**What it costs**: Kyverno, and a dependency on Sigstore and GHCR when production pods start.

## A canary with real traffic splitting

Without routing, Argo Rollouts approximates 20% by starting one pod in five. The percentage then depends on the number of pods: starting at 1% would take a hundred. Here the gateway really sends 20% of requests to the canary, whatever the number of pods, and measures its errors separately.

The split goes through Gateway API, the Kubernetes standard, not through Traefik's own resources. Changing the gateway would only affect the measurement query.

**What it costs**: a controller, a plugin and metrics. For a low-traffic application, a standard rolling update is enough, because a canary that sees ten requests proves nothing.

## VictoriaMetrics as a single server

The canary analysis needs a metrics database, not an observability platform. A single server is enough, and answers the same query language as Prometheus.

**What it costs**: no dashboard, no alert.

## Three namespaces, one cluster

The subject is the journey of a version, and it is the same with three clusters: only the destination address changes in Argo CD. A single cluster fits on a laptop.

**What it costs**: this is the clearest gap with a real production, which has at least its own cluster. Otherwise a Kubernetes upgrade or a faulty policy hits every environment at once.

## Grype blocks, before publication

A high or critical CVE that has a fix stops CI. Blocking one without a fix would help nobody. The scan runs before the push: a rejected image exists in no registry.

**What it costs**: a CVE published one morning can block an unrelated change.

## What about Flux?

The journey does not depend on Argo CD. The repository, the promotion, the attestation and Kyverno would stay the same. What would change:

| Here | With Flux |
|---|---|
| ApplicationSet | one `Kustomization` per environment |
| Job started after the sync | the same Job, applied by a `Kustomization` that depends on the first |
| Status posted by the Job | also possible with the notification-controller, which writes commit statuses |
| Argo Rollouts | Flagger, or Argo Rollouts, which also works without Argo CD |

Argo CD was chosen for its UI, which shows the state of each environment without a command line, and because it is the most requested. Flux makes sense when nobody needs a UI: it is lighter and relies directly on Kubernetes permissions.
