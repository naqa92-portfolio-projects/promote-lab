# Roadmap

What the lab leaves out to stay readable, and what would justify adding it. The reasoning is in [Decisions](decisions.md).

## Components left out

| Component | What it would bring | What would justify it |
|---|---|---|
| Separate production cluster | a Kubernetes outage or upgrade does not hit every environment | any real production |
| Kargo | a view of every version in flight, choosing which one moves | several services, or a workflow that outgrows itself |
| GitOps Promoter | one PR per environment for all configuration | many environments to keep in step |
| Grafana, logs and alerts | understanding an incident, not just detecting it | an on-call team; covered by [observability-lab](https://naqa92-portfolio-projects.github.io/observability-lab/) |
| Database backups and restore | going back to a point in time after a human error | any database whose data matters |
| PostgreSQL replicas | surviving the loss of a node | a real production, on several nodes |
| External Secrets | secrets out of Git, rotation | an application that has a secret |

## Variations on the journey

| Topic | What would justify it |
|---|---|
| Permanent integration environment | several teams or services, or a staging that has to stay stable |
| Merge queue | many PRs merged at the same time, to be tested together before the merge |
| Anonymised copy of the data in previews | migrations whose risk depends on real volume or content |
| New scan before production | versions that stay in staging for days |
| Signed emergency path | an on-call team that must be able to skip staging, with a second approval and an attestation that says so |
| Signed approval, required by Kyverno | a regulated context, where a person's consent must be provable without relying on GitHub |
| Fix from the production version | releases far apart, with `main` already well ahead |
| SLSA provenance | images used by other teams or other companies |
