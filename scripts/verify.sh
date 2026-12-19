#!/usr/bin/env bash
# Vérifie ce que la documentation affirme, sur le cluster en marche.
set -uo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh
git fetch --quiet origin
failures=0
check() { # check <libellé> <commande...>
  local label=$1
  shift
  if "$@" > /dev/null 2>&1; then echo "✓ $label"; else echo "✗ $label"; failures=$((failures + 1)); fi
}

synced() { [ "$(kubectl -n argocd get application "$1" -o jsonpath='{.status.sync.status}/{.status.health.status}')" = Synced/Healthy ]; }
from_git() { git show "origin/main:releases/$1.yaml" | yq .digest; }
running() { kubectl -n "$1" get pods -l app=app -o json | jq -r '[.items[].spec.containers[0].image | split("@")[1]] | unique | join(" ")'; }
same_as_git() { [ "$(running "$1")" = "$(from_git "$1")" ]; }
same_everywhere() { [ "$(running integration)" = "$(running staging)" ] && [ "$(running staging)" = "$(running prod)" ]; }
refused() { try_pod prod "$1" | grep -q "$2"; }
accepted() { try_pod prod "$1" | grep -q 'created (server dry run)'; }
previews_confined() { kubectl -n argocd get appproject previews -o json | jq -e '[.spec.destinations[].namespace] == ["pr-*"]'; }
requests_seen() {
  kubectl get --raw "/api/v1/namespaces/metrics/services/vm-victoria-metrics-single-server:8428/proxy/api/v1/query?query=$(jq -rn '"sum(rate(traefik_service_requests_total{service=~\".*-prod-app-.*\"}[30s]))" | @uri')" |
    jq -e '(.data.result[0].value[1] | tonumber) > 1'
}
measured() { # Juste après task up, la première mesure prend quelques dizaines de secondes.
  for _ in $(seq 1 20); do requests_seen && return; sleep 3; done
  return 1
}
main_rules() { curl -fsS "https://api.github.com/repos/$REPO/rules/branches/main"; }
main_protected() { main_rules | jq -e '[.[].type] | contains(["pull_request", "required_status_checks", "non_fast_forward"])'; }
prod_approved() { main_rules | jq -e 'any(.[]; .parameters.require_code_owner_review == true)'; }
guarded() { kubectl get validatingadmissionpolicybinding kyverno-required -o json | jq -e '.spec | .validationActions == ["Deny"] and .paramRef.parameterNotFoundAction == "Deny"'; }

for env in integration staging prod; do
  check "$env : Synced et Healthy" synced "$env"
  check "$env : le digest en marche est celui de Git" same_as_git "$env"
done
check "un seul digest dans les trois environnements" same_everywhere
check "prod accepte l'image qu'elle sert" accepted "$IMAGE@$(from_git prod)"
check "prod refuse une image signée mais jamais testée en staging" refused "$IMAGE@$(crane digest "$IMAGE:untested")" "jamais testée en staging"
check "prod refuse une image que la CI n'a pas signée" refused python:3.15-alpine "non signée par la CI"
check "prod se ferme si Kyverno est arrêté" guarded
check "les requêtes de la prod sont mesurées" measured
check "les previews n'atteignent que les namespaces pr-*" previews_confined
check "deploy/ vient du chart" ./scripts/check-render.sh origin/main
check "main n'accepte que des PR contrôlées" main_protected
check "un changement de prod demande une approbation" prod_approved

echo
[ "$failures" -eq 0 ] && echo "Tout est vérifié." || { echo "$failures échec(s)."; exit 1; }
