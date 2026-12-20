# promote-lab

Une image de conteneur construite une seule fois passe de staging à la prod. Staging prouve que la version marche avant de la laisser avancer, et la prod refuse toute image qui n'est pas passée par staging.

**Documentation : https://naqa92-portfolio-projects.github.io/promote-lab/**

🇬🇧 English documentation: https://naqa92-portfolio-projects.github.io/promote-lab/en/

| | |
|---|---|
| Image | construite, scannée (Grype) et signée (cosign) une fois, par la CI de [promote-lab-app](https://github.com/naqa92-portfolio-projects/promote-lab-app) |
| Avant la fusion | `docker compose` sur le poste, puis un environnement par PR avec le label `preview` |
| Déploiement | Argo CD lit le YAML final de `deploy/<env>` |
| Promotion | un test dans le cluster pose un statut de commit, qui déclenche l'étape suivante ; la prod demande une approbation |
| Admission | Kyverno exige la signature de la CI dès staging, et l'attestation « testée en staging » en prod ; sans lui, la prod se ferme |
| Base de données | CloudNativePG et Atlas Operator : les migrations du commit passent avant l'application, la CI refuse celle qui casse la version en prod |
| Mise en prod | canary Argo Rollouts, répété en staging, trafic partagé par Traefik (Gateway API), retour automatique si les erreurs montent |

Mesuré : 7 min 23 du build à la PR de prod sans intervention, une version qui échoue retirée seule en 37 s, un retour arrière en 19 s.

```bash
devbox run -- task up              # cluster kind, plateforme, staging et prod
devbox run -- task status          # la version de chaque environnement
devbox run -- task verify          # vérification de bout en bout
devbox run -- task demo:untested   # une image jamais testée en staging est refusée
devbox run -- task down
```

Démo pas à pas, architecture et décisions : voir la [documentation](https://naqa92-portfolio-projects.github.io/promote-lab/).
