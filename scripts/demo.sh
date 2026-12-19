#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/lib.sh
START=$SECONDS
say() { printf '%4ss  %s\n' "$((SECONDS - START))" "$*"; }
rollout() { kubectl -n prod get rollout app -o json; }

wait_for() { # wait_for <secondes> <message> <commande...>
  local limit=$((SECONDS + $1)) message=$2
  shift 2
  until "$@"; do
    [ "$SECONDS" -lt "$limit" ] || { echo "Délai dépassé : $message" >&2; exit 1; }
    sleep 3
  done
  say "$message"
}
serves() { [ "$(served_version "$1" 2> /dev/null)" = "$2" ]; }
prod_pr() { gh pr list -R "$REPO" --head promote/prod --json number,title --jq ".[] | select(.title == \"prod: $1\") | .number" | grep -q .; }

merge() { # merge <PR> : attend le contrôle exigé par la règle de main, puis fusionne.
  wait_for 60 "contrôle lancé sur la PR" sh -c "gh pr checks $1 -R $REPO --required 2>/dev/null | grep -q ."
  gh pr checks "$1" -R "$REPO" --required --watch --fail-fast > /dev/null
  OLD=$(rollout | jq -r .status.currentPodHash)
  if [ "$(gh pr view "$1" -R "$REPO" --json author --jq .author.is_bot)" = true ]; then
    gh pr review "$1" -R "$REPO" --approve
    gh pr merge "$1" -R "$REPO" --squash --delete-branch > /dev/null
  else # GitHub interdit d'approuver sa propre PR : seul un administrateur peut passer outre.
    gh pr merge "$1" -R "$REPO" --squash --delete-branch --admin > /dev/null
  fi
  say "PR $1 fusionnée"
  kubectl -n argocd annotate application prod argocd.argoproj.io/refresh=normal --overwrite > /dev/null
}

watch_rollout() { # watch_rollout <phase attendue>
  local limit=$((SECONDS + 240)) json phase hash weights
  while [ "$SECONDS" -lt "$limit" ]; do
    json=$(rollout)
    phase=$(jq -r .status.phase <<< "$json")
    hash=$(jq -r .status.currentPodHash <<< "$json")
    weights=$(kubectl -n prod get httproute app -o json | jq -r '[.spec.rules[0].backendRefs[] | .weight // 0] | join("/")')
    say "$(printf '%-12s trafic %-7s %s' "$phase" "$weights" "$(sample 40)")"
    if [ "$hash" != "$OLD" ] && [[ "$phase" =~ ^(Healthy|Degraded)$ ]]; then
      [ "$phase" = "$1" ] && return 0
      echo "Phase $phase, $1 attendue" >&2
      exit 1
    fi
    sleep 4
  done
  echo "Délai dépassé" >&2
  exit 1
}

case "$1" in
  release)
    since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    gh workflow run ci.yml -R "$APP_REPO" --ref main
    find_run() { number=$(gh run list -R "$APP_REPO" -w ci.yml -e workflow_dispatch --json number,createdAt --jq "[.[] | select(.createdAt >= \"$since\")][0].number // empty"); [ -n "$number" ]; }
    wait_for 60 "build lancé" find_run
    version=v$number
    wait_for 400 "$version servie en intégration" serves integration "$version"
    wait_for 300 "$version servie en staging" serves staging "$version"
    wait_for 300 "PR de prod ouverte" prod_pr "$version"
    gh pr view promote/prod -R "$REPO" --json url --jq .url
    ;;

  untested)
    digest=$(crane digest "$IMAGE:untested")
    current=$(yq .digest releases/prod.yaml)
    echo "Signature de la CI sur l'image jamais testée :"
    cosign verify --certificate-oidc-issuer https://token.actions.githubusercontent.com \
      --certificate-identity "https://github.com/$APP_REPO/.github/workflows/ci.yml@refs/heads/main" \
      "$IMAGE@$digest" > /dev/null 2>&1 && echo "  valide"
    echo "En intégration :";  try_pod integration "$IMAGE@$digest" | sed 's/^/  /'
    echo "En prod :"; try_pod prod "$IMAGE@$digest" | grep -o 'image jamais testée en staging' | sort -u | sed 's/^/  refusée : /'
    echo "L'image de la prod actuelle, en prod :"; try_pod prod "$IMAGE@$current" | sed 's/^/  /'
    ;;

  canary)
    pr=$(gh pr list -R "$REPO" --head promote/prod --json number --jq '.[].number')
    [ -n "$pr" ] || { echo "Aucune PR de prod ouverte : lancer task release" >&2; exit 1; }
    merge "$pr"
    watch_rollout Healthy
    ;;

  broken)
    git fetch --quiet origin
    branch=demo/broken-$(date +%s)
    tree=$(mktemp -d)
    trap 'git worktree remove --force "$tree"; git branch -D "$branch" > /dev/null 2>&1 || true' EXIT
    git worktree add --quiet -b "$branch" "$tree" origin/main
    (
      cd "$tree"
      yq -i '.failureRate = "0.3"' chart/values-prod.yaml
      ./scripts/render.sh prod
      git commit --quiet -am "demo: configuration de prod qui échoue"
      git push --quiet origin "$branch" 2> /dev/null
    )
    url=$(gh pr create -R "$REPO" --base main --head "$branch" --title "demo: configuration de prod qui échoue" --body "30 % des pages échouent, en prod seulement : ni l'intégration ni staging ne peuvent le voir.")
    say "$url"
    merge "${url##*/}"
    watch_rollout Degraded
    sleep 5
    say "après le retour en arrière : $(sample 40)"
    echo "Git décrit encore la configuration cassée : lancer task demo:rollback"
    ;;

  rollback)
    git fetch --quiet origin
    subject=$(git log -1 --format=%s origin/main -- deploy/prod)
    [[ "$subject" =~ \(#([0-9]+)\)$ ]] || { echo "Le dernier changement de prod ne vient pas d'une PR : $subject" >&2; exit 1; }
    say "à annuler : $subject"
    url=$(gh pr revert "${BASH_REMATCH[1]}" -R "$REPO" | grep -o 'https://.*')
    say "$url"
    merge "${url##*/}"
    watch_rollout Healthy
    ;;

  no-kyverno)
    current=$IMAGE@$(yq .digest releases/prod.yaml)
    scale() { kubectl -n kyverno scale deployment/kyverno-admission-controller --replicas="$1" > /dev/null; }
    admitted() { try_pod prod "$current" | grep -q 'created (server dry run)'; }
    trap 'scale 1' EXIT
    scale 0
    kubectl -n kyverno wait --for=delete pod -l app.kubernetes.io/component=admission-controller --timeout=60s > /dev/null
    try_pod prod "$current" | grep -q "'kyverno-required' denied request" || { echo "La prod accepte des pods sans Kyverno" >&2; exit 1; }
    say "Kyverno arrêté : même l'image de la prod actuelle est refusée"
    say "la prod répond toujours : $(sample 40)"
    scale 1
    say "Kyverno relancé"
    wait_for 120 "image contrôlée et acceptée de nouveau" admitted
    ;;

  *) echo "démo inconnue : $1" >&2; exit 1 ;;
esac
