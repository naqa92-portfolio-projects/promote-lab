# Architecture

```mermaid
flowchart LR
  W["<b>PR</b><br/>ephemeral preview"] -->|merge| CI["<b>CI</b><br/>build, scan<br/>signature"]
  CI -->|digest| S["<b>staging</b><br/>canary, test"]
  S -->|"test passed<br/>attestation"| PR{{"<b>PR</b><br/>merge"}}
  PR --> K{{"<b>Kyverno</b><br/>admission"}}
  K --> P["<b>prod</b><br/>canary"]
```

Each step is a PR in `promote-lab`: staging merges on its own once CI passes, production waits for a person. Argo CD applies the commit, then the cluster answers it with a status.

## Two repositories

| Repository | Content | What it can write |
|---|---|---|
| `promote-lab-app` | the code, its Dockerfile, its CI | its image, and a `promote-lab` branch to propose a version for staging |
| `promote-lab` | the chart, the deployed versions, the promotion workflows | its own files and attestations, never the image |

## What Git contains

| Path | Content |
|---|---|
| `chart/` | the application template and the settings of each environment |
| `releases/<env>.yaml` | the version and its digest, written by the promotion |
| `deploy/<env>/` | the final YAML of the application, its database and its [migrations](database.md), the only folder Argo CD reads for staging and production |

Promoting means copying the staging version to production and rendering again. A chart change takes the same path: staging applies it at once, production at its next promotion. CI rejects a `deploy/` that does not match the render.

## The journey of a version

1. **Build**: the application's CI tests, builds, scans, pushes and signs the image, then proposes its digest for staging in a PR, merged as soon as CI passes.
2. **Staging**: Argo CD applies the change, with the same canary as production. A Job, started in the deployed image, then waits for the right version to answer, loads twenty pages, then puts the `staging/smoke` status on the deployed commit.
3. **Proof**: the status triggers `promote.yml`, which signs a "tested in staging" attestation for that digest and opens the production PR.
4. **Production**: a person approves and merges. Kyverno checks the signature and the attestation, then the canary starts.

If staging changed between the test and the promotion, nothing moves: the newer commit has its own test.

Before all that, an application PR can get its own environment: see [Before the merge](development.md).

## The canary

| Step | What happens |
|---|---|
| 20% | one request in five goes to the new version, for 30 s |
| Analysis | three measurements of the error rate seen by the gateway, on the canary alone |
| 50% | for 15 s |
| 100% | the old version is stopped |

Above 5% errors, or with no measurement, all traffic returns to the old version. In staging the version stops there: without a passing test, there is no production PR. k6 simulates users continuously: without traffic there would be nothing to measure.

## Who is allowed to do what

| Identity | Permission | Used for |
|---|---|---|
| Application CI | deploy key on `promote-lab`, no access to `main` | proposing the staging version |
| `promote.yml` | deploy key with no access to `main`, workflow token | opening the PRs, merging staging, signing the attestation |
| Test in the cluster | token limited to commit statuses | saying that an environment works |
| Argo CD | none for Git, the repository is public; the same token for the list of PRs | deploying, opening and closing previews |
| People | checked and approved PRs, no push to `main` | releasing to production, changing configuration |

No workflow has access to the cluster: the cluster reads Git and calls GitHub.

## If a part fails or leaks

| What happens | What it means for production |
|---|---|
| A deploy key is stolen | nothing without an approval: nobody is exempt from the `main` rule, and `CODEOWNERS` requires a person for anything other than a new version in staging |
| The status token is stolen | at worst, a version in staging is attested without its test; it still waits for the PR approval, then the canary |
| Kyverno is stopped or crashes | no new pod gets in: the API server rejects them itself. The application keeps answering, and admission resumes on its own 40 s after Kyverno is back |
| Sigstore is unreachable | nothing: Kyverno checks signatures with the public keys it already holds. If it restarts during the outage, production closes until Sigstore is back |
| GitHub is unreachable | promotions wait, staging and production keep running |
