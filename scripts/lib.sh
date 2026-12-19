# Fonctions partagées par demo.sh et verify.sh.
REPO=naqa92-portfolio-projects/promote-lab
APP_REPO=naqa92-portfolio-projects/promote-lab-app
IMAGE=ghcr.io/$APP_REPO

served_version() { curl -fsS -m 5 "http://$1.localtest.me:8088/version" | jq -r .version; }

# try_pod <namespace> <image> : demande au cluster s'il accepterait ce pod, sans le créer.
# Un refus est une réponse, pas une erreur.
try_pod() {
  jq -n --arg image "$2" '{
    apiVersion: "v1", kind: "Pod", metadata: {name: "try"},
    spec: {
      securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
      containers: [{name: "app", image: $image,
        securityContext: {allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}}}]}}' |
    { kubectl -n "$1" create --dry-run=server -f - 2>&1 || true; }
}

# sample <n> : compte les versions et les codes servis par la prod.
sample() {
  for _ in $(seq 1 "$1"); do
    curl -s -m 5 -w '\n%{http_code}\n' http://prod.localtest.me:8088/version | tr '\n' ' ' | sed -E 's/.*"version": "([^"]+)".* 200 $/\1/; s/^erreur 500 $/erreur/'
    echo
  done | sort | uniq -c | awk '{printf "%s%s × %s", (NR > 1 ? ", " : ""), $1, $2}'
}
