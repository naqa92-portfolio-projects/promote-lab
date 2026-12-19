#!/usr/bin/env bash
# Attend que les trois environnements restent Synced et Healthy 15 s de suite : un état sain
# peut n'être que l'instant d'avant une nouvelle synchronisation.
set -euo pipefail
stable=0
for _ in $(seq 1 60); do
  ready=$(kubectl -n argocd get applications -o json | jq '[.items[] | select(.spec.project == "promote-lab" and .status.sync.status == "Synced" and .status.health.status == "Healthy")] | length')
  if [ "$ready" -eq 3 ]; then stable=$((stable + 1)); else stable=0; fi
  if [ "$stable" -ge 3 ]; then
    echo "intégration, staging et prod : Synced et Healthy"
    exit 0
  fi
  sleep 5
done
kubectl -n argocd get applications >&2
exit 1
