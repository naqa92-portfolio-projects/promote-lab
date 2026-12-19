# Decisions

Each choice comes with what it costs and what would change it. What stays out is in the [Roadmap](roadmap.md).

## Build once, promote a digest

Rebuilding for each environment gives three different images: a dependency may have changed in between, and what was tested is no longer what ships. Here CI builds once, and each environment points to the image by its digest, which nobody can move. A tag can be rewritten.

**What it costs**: nothing specific to an environment can go into the image. Every difference goes through configuration.

## One repository for the application, one for deployment

The application's CI can do only one thing elsewhere: propose a version for integration. The second repository's history reads like a release log, with no code commits in between, and a configuration change does not rebuild the image.

**What it costs**: a change that touches both code and its configuration takes two PRs.

## Folders, not branches

One branch per environment means merging, with its conflicts and omissions. With one folder per environment on `main`, comparing staging and production means comparing two files.

Permissions follow the folders: `CODEOWNERS` lets a new version move on its own in integration and staging, and requires an approval for everything else.

**What it costs**: the same YAML exists three times, once per environment. It is generated, never copied by hand.

## The final YAML in Git

Argo CD can render a Helm chart itself. The lab renders it earlier, during promotion, and commits the result: the production PR shows exactly what will change in the cluster, and a Helm upgrade changes nothing silently.

PR environments are the exception: Argo CD renders their chart itself, because their YAML disappears with them and nobody would review it.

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

## PRs, even for robots

The simplest way would be to exempt deploy keys from the `main` rule. One stolen key would then be enough to write to production. Here nobody is exempt: CI pushes a branch, GitHub turns it into a PR and merges it when the check passes. The administrator, the only maintainer here, can merge their own PR without a second approval, never without the check.

**What it costs**: three PRs per version, and about thirty seconds per environment.

## Integration rather than dev

Development happens before the merge, on the laptop and in the PR's preview. The first shared environment has a different role, and its name says so: checking `main` once every change is in, with the image that will reach production. A preview shows neither: it tests a single PR, with an image of its own.

**What it costs**: four more minutes per version. A single team with good previews can do without it and give that role to staging; the environment pays off when staging has to stay stable for acceptance testing or for other teams.

## Integration and staging on their own, production by a person

Integration and staging move as soon as the test passes: waiting for an approval would teach nothing. Production requires an approval, because when to release is a decision, not a test result.

**What it costs**: production falls behind if nobody merges. With good test coverage and a proven canary, this step can go.

## An attestation on top of the signature

The signature says that CI built the image. It does not say it was tested: an image built five minutes ago is signed too. Passing staging is therefore attested separately, and Kyverno requires both in production. Not skipping staging no longer depends on everyone's discipline.

The attestation lives in a package of the deployment repository. The repository that promotes therefore has no write access to the image.

An admission check is only worth something while it is there. When Kyverno is stopped, it removes its webhooks and nothing filters any more. A `ValidatingAdmissionPolicy`, run by the API server itself, therefore rejects every production pod while Kyverno is not checking.

**What it costs**: Kyverno becomes necessary to start a pod in production. In a real production it runs with three replicas.

## A canary with real traffic splitting

Without routing, Argo Rollouts approximates 20% by starting one pod in five. The percentage then depends on the number of pods: starting at 1% would take a hundred. Here the gateway really sends 20% of requests to the canary, whatever the number of pods, and measures its errors separately.

The split goes through Gateway API, the Kubernetes standard, not through Traefik's own resources. Changing the gateway would only affect the measurement query.

**What it costs**: a controller, a plugin and metrics. It also takes enough traffic to measure: the lab simulates it with k6.

## VictoriaMetrics as a single server

The canary analysis needs a metrics database, not an observability platform. A single server is enough, and answers the same query language as Prometheus.

**What it costs**: one pod. Dashboards and alerts are the subject of [observability-lab](https://naqa92-portfolio-projects.github.io/observability-lab/).

## Developing without Kubernetes

A cluster on every developer's machine costs memory and time, for questions that rarely come up while writing code. Docker Compose runs the same image, with the code mounted inside. Whatever depends on Kubernetes shows up in the preview.

**What it costs**: a second file that describes the application. When there are too many services to fit on one machine, Tilt or mirrord take over.

## A preview on demand

One environment per PR makes it possible to try a change before merging it. It is only created when the PR carries a label, because most PRs are reviewed without one. The cluster is the one reading the list of PRs: CI still has no access to the cluster.

| Alternative | Why not here |
|---|---|
| CI runs `helm install` | more direct when it can reach the cluster, which is not the case here |
| One vCluster per PR | useful when the PR changes resources shared by the cluster, such as a CRD |

When the PR closes, everything goes: the namespace in the cluster, the images in the registry.

**What it costs**: one read of GitHub every 30 seconds. A webhook replaces it when GitHub can reach Argo CD.

## Three namespaces, one cluster

A lab choice: everything fits on a laptop and starts in under three minutes. The subject is the journey of a version, and it would be the same with one cluster per environment.

**In a real production**, production has its own cluster, so that a Kubernetes upgrade does not hit everything at once. Each cluster then has its own Argo CD, reading its `deploy/<env>` folder. The repository, the promotion and the attestation stay the same.

## Grype blocks, before publication

A high or critical CVE that has a fix stops CI. Blocking one without a fix would help nobody. The scan runs before the push: a rejected image exists in no registry.

**What it costs**: a CVE published one morning can block an unrelated change. That is intended: Renovate proposes the update, and fixing it comes first.

## What about Flux?

The journey does not depend on Argo CD. The repository, the promotion, the attestation and Kyverno would stay the same. What would change:

| Here | With Flux |
|---|---|
| ApplicationSet | one `Kustomization` per environment |
| Job started after the sync | the same Job, applied by a `Kustomization` that depends on the first |
| Status posted by the Job | also possible with the notification-controller, which writes commit statuses |
| Argo Rollouts | Flagger, or Argo Rollouts, which also works without Argo CD |

Argo CD was chosen for its UI, which shows the state of each environment without a command line, and because it is the most requested. Flux makes sense when nobody needs a UI: it is lighter and relies directly on Kubernetes permissions.
