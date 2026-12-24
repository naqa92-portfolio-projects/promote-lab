# promote-lab

## What I built

In this personal lab I wanted proof that production runs the image tested in staging. I built a GitOps pipeline where the staging test produces an attestation the cluster checks before admitting the image. [Follow the request](architecture.md).

## Why I chose this design

I build once and promote the image digest. A rebuild could pick up a different dependency. The trade-off is that all environment differences must live in configuration. [Design decisions](decisions.md).

## What broke

I deliberately broke the production configuration. Staging still passed. Argo Rollouts withdrew the canary 37 seconds after the merge (`task demo:broken`). I then reverted the change in Git to remove the faulty configuration. [Diagnosis and recovery](demo.md#4-a-failure-staging-could-not-see).

![The production PR: one version and one digest change, nothing else](img/pr-prod.png)

## Explore the lab

- **A single image**: staging and production show the same digest. Only their configuration differs.
- **A trial before the merge**: on your machine without Kubernetes, then in an [environment created by the PR](development.md).
- **Promotion without cluster access**: a test runs in the cluster and puts its result on the commit. That status triggers the next step.
- **Proof, not a promise**: passing staging is signed, and Kyverno requires it at the door of production.
- **Nobody above the rules**: no key and no robot writes to `main`, and production requires an approval.
- **Progressive delivery**: 20% of traffic, an error analysis, then the rest. A failing version is withdrawn automatically.
- **An uneventful rollback**: revert the production PR.
- **A database that changes without downtime**: [migrations](database.md) run before the application, and CI refuses one that would break the version in place.

## In numbers

| Measurement | Result | How to repeat it |
|---|---|---|
| From build start to the production PR, hands off | 7 min 23 s | `task release` |
| From opening a PR to its preview | 3 min 38 s | `preview` label |
| Healthy version, from merge to 100% of traffic | 82 s, 2,960 requests, no error | `task demo:canary` |
| Failing version, from merge to automatic withdrawal | 37 s, 21 failed requests out of 280 | `task demo:broken` |
| Back to the previous version, after the merge | 19 s | `task demo:rollback` |
| Full installation, cluster included | 3 min 50 s | `task up` |
| Claims in this documentation checked by one command | 20 out of 20 | `task verify` |

Measured on 19 and 20 December 2026 on a laptop, with a kind cluster and GitHub's free runners.

## Run the lab

Prerequisites: Linux or WSL2, Docker and [devbox](https://www.jetify.com/devbox), which provides the tools at the versions pinned in the repository. Allow 5 GB of memory and four minutes.

```bash
git clone https://github.com/naqa92-portfolio-projects/promote-lab.git
cd promote-lab
devbox run -- task up       # kind cluster, platform, staging and production
devbox run -- task verify   # checks end to end what this documentation claims
```

| Address | Content |
|---|---|
| <http://staging.localtest.me:8088>, [prod](http://prod.localtest.me:8088) | the application in each environment |
| <http://argocd.localtest.me:8088> | Argo CD, read-only |
| <http://rollouts.localtest.me:8088/rollouts/prod> | Argo Rollouts, during a canary |

| Command | Effect |
|---|---|
| `task status` | the version and digest of each environment |
| `task release` | builds a version and follows it to the production PR |
| `task demo:canary` | merges that PR and follows the rollout |
| `task demo:broken` | a broken configuration is withdrawn by the canary |
| `task demo:rollback` | reverts the last production change |
| `task demo:untested` | an image never tested in staging is rejected in production |
| `task demo:no-kyverno` | without Kyverno, production closes instead of opening |
| `task preview:share PR=<n>` | gives a PR's preview a temporary public address |
| `task down` | deletes the cluster |

`task up`, `status`, `verify`, `demo:untested`, `demo:no-kyverno` and `preview:share` work for everyone. `release`, `demo:canary`, `demo:broken` and `demo:rollback` write to the repositories, so they need write access: the [Demo](demo.md) shows what they produce.
