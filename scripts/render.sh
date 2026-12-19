#!/usr/bin/env bash
# render.sh <environnement> : rend le chart en YAML, dans le dossier que lit Argo CD.
set -euo pipefail
cd "$(dirname "$0")/.."
env=$1
helm template app chart --namespace "$env" -f "chart/values-$env.yaml" -f "releases/$env.yaml" > "${2:-deploy/$env/app.yaml}"
