#!/usr/bin/env bash
# release.sh <environnement> <version> <digest> : écrit une version dans un environnement.
set -euo pipefail
cd "$(dirname "$0")/.."
env=$1 version=$2 digest=$3
[[ "$version" =~ ^v[0-9]+$ ]] || { echo "version inattendue : $version" >&2; exit 1; }
[[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]] || { echo "digest inattendu : $digest" >&2; exit 1; }
printf 'version: %s\ndigest: %s\n' "$version" "$digest" > "releases/$env.yaml"
./scripts/render.sh "$env"
