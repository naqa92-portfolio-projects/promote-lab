#!/usr/bin/env bash
# check-render.sh [base] : refuse un deploy/ écrit à la main.
# L'intégration suit toujours le chart. staging et prod gardent leur rendu jusqu'à leur prochaine promotion,
# donc ils ne sont comparés que si le changement les touche.
set -euo pipefail
cd "$(dirname "$0")/.."
base=${1:-origin/main}
status=0
for env in integration staging prod; do
  [ -f "releases/$env.yaml" ] || continue
  if [ "$env" != integration ] && git diff --quiet "$base" -- "deploy/$env" "releases/$env.yaml" "chart/values-$env.yaml"; then
    echo "$env : inchangé"
    continue
  fi
  if ./scripts/render.sh "$env" /dev/stdout | diff "deploy/$env/app.yaml" - ; then
    echo "$env : conforme au chart"
  else
    echo "$env : deploy/$env/app.yaml ne vient pas du chart ; lancer scripts/render.sh $env" >&2
    status=1
  fi
done
exit $status
