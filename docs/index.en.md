# promote-lab

A container image is built once, then moves from dev to staging to production without ever being rebuilt. Git says what runs where, each environment proves the version works before letting it through, and production rejects any image that has not been through staging.

![The production PR: one version and one digest change, nothing else](img/pr-prod.png)

## What the lab shows

- **A single image**: all three environments show the same digest. Only their configuration differs.
- **Promotion without cluster access**: a test runs in the cluster and puts its result on the commit. That status triggers the next step.
- **Proof, not a promise**: passing staging is signed, and Kyverno requires it at the door of production.
- **Progressive delivery**: 20% of traffic, an error analysis, then the rest. A failing version is withdrawn automatically.
- **An uneventful rollback**: revert the production PR.

Why each component was chosen, and what it costs: [Decisions](decisions.md).

## Run the lab

Prerequisites: Linux or WSL2, Docker and [devbox](https://www.jetify.com/devbox), which provides the tools at the versions pinned in the repository. Allow 5 GB of memory and three minutes.

```bash
git clone https://github.com/naqa92-portfolio-projects/promote-lab.git
cd promote-lab
devbox run -- task up       # kind cluster, platform, dev, staging and production
devbox run -- task verify   # checks end to end what this documentation claims
```

| Address | Content |
|---|---|
| <http://dev.localtest.me:8088>, [staging](http://staging.localtest.me:8088), [prod](http://prod.localtest.me:8088) | the application in each environment |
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
| `task down` | deletes the cluster |

`task up`, `status`, `verify` and `demo:untested` work for everyone. `release`, `demo:canary`, `demo:broken` and `demo:rollback` write to the repositories, so they need write access: the [Demo](demo.md) shows what they produce.
