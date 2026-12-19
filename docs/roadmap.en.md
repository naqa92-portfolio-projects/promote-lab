# Roadmap

What the lab leaves out to stay readable, and what would justify adding it. The reasoning is in [Decisions](decisions.md).

## Next steps

| Topic | What it will show |
|---|---|
| One environment per pull request | trying a version before merging it |
| Local development loop | from code to PR without Kubernetes |
| Database and migrations | changing a schema while two versions run |

## Components left out

| Component | What it would bring | What would justify it |
|---|---|---|
| Separate production cluster | a Kubernetes outage or upgrade does not hit every environment | any real production |
| Kargo | a view of every version in flight, choosing which one moves | several services, or a workflow that outgrows itself |
| GitOps Promoter | one PR per environment for all configuration | many environments to keep in step |
| Grafana, logs and alerts | understanding an incident, not just detecting it | an on-call team; covered by [observability-lab](https://naqa92-portfolio-projects.github.io/observability-lab/) |
| External Secrets | secrets out of Git, rotation | an application that has a secret |

## Variations on the journey

| Topic | What would justify it |
|---|---|
| New scan before production | versions that stay in staging for days |
| Signed emergency path | an on-call team that must be able to skip staging, with a second approval and an attestation that says so |
| Fix from the production version | releases far apart, with `main` already well ahead |
| SLSA provenance | images used by other teams or other companies |
