"""Teste la version déployée, puis pose le résultat sur le commit Git qui l'a livrée."""

import json
import os
import ssl
import sys
import time
import urllib.error
import urllib.request

REPOSITORY = "naqa92-portfolio-projects/promote-lab"
SERVICE_ACCOUNT = "/var/run/secrets/kubernetes.io/serviceaccount"
ENVIRONMENT = os.environ["ENVIRONMENT"]
EXPECTED = {key: os.environ[key.upper()] for key in ("environment", "version", "digest")}


def get(path):
    try:
        with urllib.request.urlopen(f"http://app{path}", timeout=2) as response:
            return response.status, response.read()
    except urllib.error.HTTPError as error:
        return error.code, b""
    except OSError:
        return 0, b""


def wait_for_expected_version(seconds=60):
    """Juste après un déploiement, le Service peut encore répondre par l'ancien pod."""
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        status, body = get("/version")
        if status == 200 and json.loads(body) == EXPECTED:
            return True
        time.sleep(1)
    return False


def run_tests():
    if not wait_for_expected_version():
        return "version attendue jamais servie"
    failures = sum(get("/")[0] != 200 for _ in range(20))
    if failures:
        return f"{failures} pages en erreur sur 20"
    return None


def deployed_revision():
    with open(f"{SERVICE_ACCOUNT}/token") as file:
        token = file.read()
    request = urllib.request.Request(
        f"https://kubernetes.default.svc/apis/argoproj.io/v1alpha1/namespaces/argocd/applications/{ENVIRONMENT}",
        headers={"Authorization": f"Bearer {token}"},
    )
    context = ssl.create_default_context(cafile=f"{SERVICE_ACCOUNT}/ca.crt")
    with urllib.request.urlopen(request, context=context, timeout=10) as response:
        return json.load(response)["status"]["operationState"]["syncResult"]["revision"]


def post_status(revision, state, description):
    body = {"state": state, "context": f"{ENVIRONMENT}/smoke", "description": description}
    request = urllib.request.Request(
        f"https://api.github.com/repos/{REPOSITORY}/statuses/{revision}",
        data=json.dumps(body).encode(),
        headers={"Authorization": f"Bearer {os.environ['GITHUB_TOKEN']}", "User-Agent": "promote-lab"},
    )
    urllib.request.urlopen(request, timeout=10).close()


error = run_tests()
state = "failure" if error else "success"
description = error or f"{EXPECTED['version']} testée en {ENVIRONMENT}"
print(state, description)

if os.environ.get("GITHUB_TOKEN"):
    commit = deployed_revision()
    post_status(commit, state, description)
    print("statut posé sur", commit)
else:
    print("pas de jeton GitHub : la promotion s'arrête ici")

sys.exit(1 if error else 0)
