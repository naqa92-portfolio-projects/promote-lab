#!/usr/bin/env bash
set -euo pipefail
printf '%-12s %-8s %-21s %s\n' ENV VERSION DIGEST PAGE
for env in integration staging prod; do
  json=$(curl -fsS "http://$env.localtest.me:8088/version")
  printf '%-12s %-8s %-21s %s\n' "$env" "$(jq -r .version <<< "$json")" "$(jq -r '.digest[:19]' <<< "$json")" "http://$env.localtest.me:8088"
done
