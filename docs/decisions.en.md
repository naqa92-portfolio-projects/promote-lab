# Decisions

Each choice comes with what it costs and what would change it. What stays out is in the [Roadmap](roadmap.md).

## Build once, promote a digest

Rebuilding for each environment gives different images: a dependency may have changed in between, and what was tested is no longer what ships. Here CI builds once, and each environment points to the image by its digest, which nobody can move. A tag can be rewritten.

**What it costs**: nothing specific to an environment can go into the image. Every difference goes through configuration.

## One repository for the application, one for deployment

The application's CI can do only one thing elsewhere: propose a version for staging. The second repository's history reads like a release log, with no code commits in between, and a configuration change does not rebuild the image.

**What it costs**: a change that touches both code and its configuration takes two PRs.

## Folders, not branches

One branch per environment means merging, with its conflicts and omissions. With one folder per environment on `main`, comparing staging and production means comparing two files.

Permissions follow the folders: `CODEOWNERS` lets a new version move on its own in staging, and requires an approval for everything else.

**What it costs**: the same YAML exists once per environment. It is generated, never copied by hand.

## The final YAML in Git

Argo CD can render a Helm chart itself. The lab renders it earlier, during promotion, and commits the result: the production PR shows exactly what will change in the cluster, and a Helm upgrade changes nothing silently.

Reviewing a GitOps PR means knowing what will change in the cluster, not only in the files. When Argo CD does the rendering, the PR only shows values: [argocd-diff-preview](https://github.com/dag-andersen/argocd-diff-preview) then computes the real diff in a throwaway cluster and posts it as a comment. Here it would add nothing, since the PR diff already is the cluster's.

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

**What it costs**: a token in the cluster, limited to the statuses of one repository, and about 150 lines of workflow to maintain. Beyond a few services, Kargo becomes the better choice. It also tracks the health of Argo CD `Application` objects, one more advantage once that choice is made.

## PRs, even for robots

The simplest way would be to exempt deploy keys from the `main` rule. One stolen key would then be enough to write to production. Here nobody is exempt: CI pushes a branch, GitHub turns it into a PR and merges it when the check passes. The administrator, the only maintainer here, can merge their own PR without a second approval, never without the check.

**What it costs**: two PRs per version, and about thirty seconds per environment.

## No permanent development environment

Development happens before the merge: on the laptop, then in the PR's preview, which disappears with it. After the merge, the candidate image goes straight to staging. A permanent integration environment in between would run the same test on the same image, four minutes earlier: staging already receives every change together, and its database already has a past.

**What it costs**: a bad version blocks staging. With several teams or services, or if staging has to stay stable for acceptance testing, a permanent integration environment becomes useful again: one more folder and one more promotion step.

## Staging on its own, production by a person

Staging moves as soon as CI passes: waiting for an approval would teach nothing. Production requires an approval, because when to release is a decision, not a test result.

**What it costs**: production falls behind if nobody merges. With good test coverage and a proven canary, this step can go.

## Staging deploys like production

A chart change goes through staging before production. If staging used a plain `Deployment`, the steps, the analysis query and the routing would run for the first time in production. Staging therefore follows the same canary, with simulated traffic, and Kyverno already requires the CI signature there.

This canary protects nobody, since staging has no users: it rehearses the deployment. It also runs two versions side by side on a database with a past, the reason why [GitLab has a canary in staging](https://handbook.gitlab.com/handbook/engineering/infrastructure-platforms/environments/#staging-canary).

**What it costs**: a little over a minute per version, and traffic to simulate. The steps are the same here, because they last a few seconds. In a real production, the production ones get longer to measure real traffic, and the staging ones stay short.

## An attestation on top of the signature

The signature says that CI built the image. It does not say it was tested: an image built five minutes ago is signed too. Passing staging is therefore attested separately, and Kyverno requires both in production. Not skipping staging no longer depends on everyone's discipline.

The attestation lives in a package of the deployment repository. The repository that promotes therefore has no write access to the image.

An admission check is only worth something while it is there. When Kyverno is stopped, it removes its webhooks and nothing filters any more. A `ValidatingAdmissionPolicy`, run by the API server itself, therefore rejects every production pod while Kyverno is not checking.

**What it costs**: Kyverno becomes necessary to start a pod in production. In a real production it runs with three replicas. The attestation proves the test, not the consent of the person who approves: that relies on GitHub's rules.

## A canary with real traffic splitting

Without routing, Argo Rollouts approximates 20% by starting one pod in five. The percentage then depends on the number of pods: starting at 1% would take a hundred. Here the gateway really sends 20% of requests to the canary, whatever the number of pods, and measures its errors separately.

The split goes through Gateway API, the Kubernetes standard, not through Traefik's own resources. Changing the gateway would only affect the measurement query.

**What it costs**: a controller, a plugin and metrics. It also takes enough traffic to measure: the lab simulates it with k6.

## VictoriaMetrics as a single server

The canary analysis needs a metrics database, not an observability platform. A single server is enough, and answers the same query language as Prometheus.

**What it costs**: one pod. Dashboards and alerts are the subject of [observability-lab](https://naqa92-portfolio-projects.github.io/observability-lab/).

## Migrations before the application, run by an operator

An application that migrates its database at startup does so in every pod, with rights on the schema, and a failure shows up during the canary. Here migrations come first: if they fail, no pod of the new version starts.

| Alternative | Why not here |
|---|---|
| Migration at application startup | the old and the new version start pods at the same time during a canary |
| Job before the deployment | works everywhere, but waiting, retries and safeguards have to be written |

The files travel in the promotion PR, not in the image: Atlas Operator does not read images, and whoever approves production sees the SQL that will run. CI checks that they come from the commit of that image.

**What it costs**: two operators, and a health check written for Argo CD, which does not yet know every answer Atlas gives.

## The schema does not go back

Reverting a version brings its image back, not its schema. A reverse migration would delete data written in the meantime. Every migration therefore stays compatible with the previous version, and CI enforces it by running the production image on the new schema.

**What it costs**: renaming a column takes two versions, one that adds and one that removes.

## Developing without Kubernetes

A cluster on every developer's machine costs memory and time, for questions that rarely come up while writing code. Docker Compose runs the same image, with the code mounted inside. Whatever depends on Kubernetes shows up in the preview, the first deployment off the developer's machine.

**What it costs**: a second file that describes the application. The [kind and Tilt variant](development.en.md#optional-local-cluster-with-kind-and-tilt) runs code in a pod before the PR. When services outgrow the local machine, mirrord can connect local code to a shared cluster.

## A preview on demand

One environment per PR makes it possible to try a change before merging it. It is only created when the PR carries a label, because most PRs are reviewed without one. The cluster is the one reading the list of PRs: CI still has no access to the cluster.

| Alternative | Why not here |
|---|---|
| CI runs `helm install` | more direct when it can reach the cluster, which is not the case here |
| One vCluster per PR | useful when the PR changes resources shared by the cluster, such as a CRD |

When the PR closes, everything goes: the namespace in the cluster, the images in the registry. These images have their own package: a cleanup mistake cannot touch the ones running in production. On the production package, CI has the *Write* role instead of the default *Admin*: it publishes but cannot delete anything. This role is set in GitHub's interface.

**What it costs**: one read of GitHub every 30 seconds, replaced by a webhook when GitHub can reach Argo CD. Two changes also meet Kubernetes only in staging: a PR without the label, and a PR on the chart, because previews use the one from `main`.

## A single cluster

A lab choice: everything fits on a laptop and starts in four minutes. The subject is the journey of a version, and it would be the same with one cluster per environment.

**In a real production**, production has its own cluster, so that a Kubernetes upgrade does not hit everything at once. Each cluster then has its own Argo CD, reading its `deploy/<env>` folder. The repository, the promotion and the attestation stay the same.

## Grype blocks, before publication

A high or critical CVE that has a fix stops CI. Blocking one without a fix would help nobody. The scan runs before the push: a rejected image exists in no registry.

**What it costs**: a CVE published one morning can block an unrelated change. That is intended: Renovate proposes the update, and fixing it comes first.

## What about Flux?

Promotion by PR, the attestation and the Kyverno policies would not change. The rest of this section comes from the documentation and code of Flux, Flux Operator and Flagger: nothing was tried in this lab.

| Here | With Flux |
|---|---|
| Order database, migrations, application, test: `sync-wave` and `PostSync` | one subfolder and one `Kustomization` per step, linked by `dependsOn`, or a ResourceSet with steps (Flux Operator) |
| ApplicationSet for the environments | a series of `Kustomization` objects per environment |
| ApplicationSet for the previews | a ResourceSet and a `ResourceSetInputProvider` of type `GitHubPullRequest`, filtered by label (Flux Operator) |
| AppProject limited to `pr-*` | one ServiceAccount per preview, limited to its namespace: Kubernetes RBAC does not accept patterns |
| `Prune=false,Delete=false` on the database | the `kustomize.toolkit.fluxcd.io/prune: disabled` annotation |
| `AtlasMigration` health in Lua | the same rule in CEL in `healthCheckExprs`, rollback included |
| `ignoreDifferences` on the `HTTPRoute` weights | `.spec.ignore` with Argo Rollouts; not needed with Flagger, which creates the `HTTPRoute` |
| Test Job | the same, except for reading the commit: `smoke.py` reads it from the `Application`, it would read it from the application's `Kustomization`, with the matching permission |
| Status posted by the Job | the same, or the notification-controller: `commitStatusExpr` sets the `staging/smoke` context, but `promote.yml` also checks the sender, which depends on the token |
| Readable diff in the PR, the YAML being already rendered | the same, or [flate](https://github.com/home-operations/flate) with [konflate](https://github.com/home-operations/konflate) when Flux does the rendering; `flux diff kustomization` needs access to the cluster and does not render the content of `HelmRelease` objects |
| Argo Rollouts | Argo Rollouts, which works without Argo CD, with a `healthCheckExprs` rule so that Flux waits for the end of the `Rollout`; or Flagger |

**Flagger** is part of the Flux project, but it would take more rewriting:

- A `Deployment` and a `Canary` replace the `Rollout`. Flagger creates the Services and the `HTTPRoute`: those of the chart go away.
- The `AnalysisTemplate` becomes a `MetricTemplate`, and the Gateway API plugin of Argo Rollouts goes away.
- The staging test must wait for the end of the `Canary`. Before that, the `app` Service still answers with the old version, and the test fails after 60 seconds.
- Its documentation offers no equivalent to `rollbackWindow`: reverting a version already promoted goes through the steps again, except with `skipAnalysis`. The 19-second rollback is therefore not guaranteed.

In this lab, Argo Rollouts would therefore remain the choice even with Flux: less to rewrite, and a fast rollback.

With several services, promotion would stay in GitHub Actions. Kargo can work without Argo CD, by writing to Git, but it then loses the health tracking it has with Argo CD `Application` objects: its documentation describes nothing similar for Flux.

Argo CD was chosen because it is the most requested, and because the order, the test, the previews and the UI fit in it without another component. Flux is just as defensible: it relies directly on Kubernetes permissions, and Flux Operator brings it previews and a web UI.
