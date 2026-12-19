#!/usr/bin/env bash
# check-migrations.sh : chaque environnement a les migrations du commit qui a produit son image.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
status=0
for env in staging prod; do
  commit=$(crane config "$IMAGE@$(yq .digest "releases/$env.yaml")" | jq -r '.config.Labels["org.opencontainers.image.revision"]')
  if [ ! -d "$work/$commit" ]; then
    mkdir "$work/$commit"
    curl -fsSL "https://codeload.github.com/$APP_REPO/tar.gz/$commit" | tar xz -C "$work/$commit" --strip-components 1
  fi
  if helm template migrations "$work/$commit/migrations" | diff "deploy/$env/migrations.yaml" -; then
    echo "$env : migrations du commit ${commit:0:7}"
  else
    echo "$env : deploy/$env/migrations.yaml ne vient pas du commit $commit de l'application" >&2
    status=1
  fi
done
exit $status
