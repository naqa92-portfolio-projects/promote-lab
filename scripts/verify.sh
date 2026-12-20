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
same_as_git() { # Les pods de la version précédente restent environ une minute après un canary.
  for _ in $(seq 1 25); do [ "$(running "$1")" = "$(from_git "$1")" ] && return; sleep 3; done
  return 1
}
same_everywhere() { [ "$(running staging)" = "$(running prod)" ]; }
refused() { try_pod "$1" "$2" | grep -q "$3"; }
accepted() { try_pod prod "$1" | grep -q 'created (server dry run)'; }
notes_served() { curl -fsS -m 5 "http://$1.localtest.me:8088/" | grep -q "<li>"; }
database_kept() { kubectl -n "$1" get cluster.postgresql.cnpg.io db -o json | jq -e '.metadata.annotations["argocd.argoproj.io/sync-options"] == "Prune=false,Delete=false"'; }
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

for env in staging prod; do
  check "$env : Synced et Healthy" synced "$env"
  check "$env : le digest en marche est celui de Git" same_as_git "$env"
  check "$env : la page affiche les notes de sa base" notes_served "$env"
  check "$env : Argo CD ne peut pas supprimer la base" database_kept "$env"
done
check "staging et prod servent le même digest" same_everywhere
check "prod accepte l'image qu'elle sert" accepted "$IMAGE@$(from_git prod)"
check "prod refuse une image signée mais jamais testée en staging" refused prod "$IMAGE@$(crane digest "$IMAGE:untested")" "jamais testée en staging"
for env in staging prod; do
  check "$env refuse une image que la CI n'a pas signée" refused "$env" python:3.15-alpine "non signée par la CI"
done
check "prod se ferme si Kyverno est arrêté" guarded
check "les requêtes de la prod sont mesurées" measured
check "les previews n'atteignent que les namespaces pr-*" previews_confined
check "deploy/ vient du chart" ./scripts/check-render.sh origin/main
check "chaque environnement a les migrations du commit de son image" ./scripts/check-migrations.sh
check "main n'accepte que des PR contrôlées" main_protected
check "un changement de prod demande une approbation" prod_approved

echo
[ "$failures" -eq 0 ] && echo "Tout est vérifié." || { echo "$failures échec(s)."; exit 1; }
