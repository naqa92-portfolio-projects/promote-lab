#!/usr/bin/env bash
# promote.sh <de> <vers> <commit testé> : reprend la version testée et ses migrations dans l'environnement suivant.
# Sort sans rien écrire si l'environnement testé a changé depuis : le commit plus récent a son propre test.
set -euo pipefail
cd "$(dirname "$0")/.."
from=$1 to=$2 tested=$3
if ! git diff --quiet "$tested" HEAD -- chart "releases/$from.yaml" "deploy/$from"; then
  echo "$from a changé depuis $tested, rien à promouvoir" >&2
  exit 0
fi
cp "deploy/$from/migrations.yaml" "deploy/$to/"
./scripts/release.sh "$to" "$(yq .version "releases/$from.yaml")" "$(yq .digest "releases/$from.yaml")"
