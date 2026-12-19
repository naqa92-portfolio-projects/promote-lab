# Architecture

```mermaid
flowchart LR
  CI["<b>CI</b><br/>build, scan<br/>signature"] -->|digest| D["<b>dev</b><br/>test"]
  D -->|"test passed"| S["<b>staging</b><br/>test"]
  S -->|"test passed<br/>attestation"| PR{{"<b>PR</b><br/>merge"}}
  PR --> K{{"<b>Kyverno</b><br/>admission"}}
  K --> P["<b>prod</b><br/>canary"]
```

Each step is a commit in `promote-lab`. Argo CD applies it, then the cluster answers with a status on that commit.

## Two repositories

| Repository | Content | What it can write |
|---|---|---|
| `promote-lab-app` | the code, its Dockerfile, its CI | its image, and the dev version in `promote-lab` |
| `promote-lab` | the chart, the deployed versions, the promotion workflows | its own files and attestations, never the image |

## What Git contains

| Path | Content |
|---|---|
| `chart/` | the application template and the settings of each environment |
| `releases/<env>.yaml` | the version and its digest, written by the promotion |
| `deploy/<env>/app.yaml` | the final YAML, the only folder Argo CD reads |

Promoting means copying `releases/<env>.yaml` to the next environment and rendering again. A chart change takes the same path: dev applies it at once, staging and production at their next promotion. CI rejects a `deploy/` that does not match the render.

## The journey of a version

1. **Build**: the application's CI tests, builds, scans, pushes and signs the image, then writes its digest to dev.
2. **Dev**: Argo CD applies the change. A Job waits for the right version to answer, loads twenty pages, then puts the `dev/smoke` status on the deployed commit.
3. **Staging**: the status triggers `promote.yml`, which writes the same version to staging. The same test posts `staging/smoke`.
4. **Proof**: `promote.yml` signs a "tested in staging" attestation for that digest and opens the production PR.
5. **Production**: a person reviews and merges. Kyverno checks the signature and the attestation, then the canary starts.

If dev changed between the test and the promotion, nothing moves: the newer commit has its own test.

## The canary

| Step | What happens |
|---|---|
| 20% | one request in five goes to the new version, for 30 s |
| Analysis | three measurements of the error rate seen by the gateway, on the canary alone |
| 50% | for 15 s |
| 100% | the old version is stopped |

Above 5% errors, or with no measurement, all traffic returns to the old version. k6 simulates users continuously: without traffic there would be nothing to measure.

## Who is allowed to do what

| Identity | Permission | Used for |
|---|---|---|
| Application CI | deploy key on `promote-lab` | writing the dev version |
| `promote.yml` | deploy key, workflow token | writing staging, opening the production PR, signing the attestation |
| Test in the cluster | token limited to commit statuses | saying that an environment works |
| Argo CD | none, the repository is public | reading Git |
| People | checked PRs, no push to `main` | releasing to production, changing configuration |

No workflow has access to the cluster: the cluster reads Git and calls GitHub.

## Limits

- **Deploy keys bypass the `main` rule**: whoever steals one can write to Git without a PR. Kyverno would still reject an untested image, but not a configuration change.
- **The commit status triggers the attestation**: whoever can post a status on `promote-lab` can pass a dev version off as tested.
- **A single cluster**: dev, staging and production share one control plane. A cluster outage hits all three.
- **Admission depends on Sigstore and GHCR**: if they are unreachable, no new pod enters production. Running pods keep running.
- **Stopping Kyverno opens production**: scaled down to zero, it removes its own webhooks, and any image gets in until it is back. If it crashes, on the other hand, no pod gets in.
