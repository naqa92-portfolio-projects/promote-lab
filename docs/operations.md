# Revenir en arrière, corriger vite

## La nouvelle version est mauvaise

**Pendant le canary**, il n'y a rien à faire : le trafic revient seul à l'ancienne version. Argo CD relance ensuite la synchronisation quelques fois, sans lui rendre de trafic : la route dans Git envoie tout à l'ancienne. Git décrit alors une version que la prod ne sert pas. Il faut annuler la PR, sinon le prochain changement de prod repartirait de là.

**Après le canary**, annuler la PR de prod :

```bash
devbox run -- task demo:rollback
```

L'ancienne image est déjà attestée, donc acceptée. Argo Rollouts reconnaît une version récente et saute les paliers : elle a déjà fait ses preuves. Dans ce lab, v26 remplace v29 partout 19 secondes après la fusion. La base garde [le schéma de v29](database.md).

## Il faut corriger la prod maintenant

Le correctif prend le même chemin que le reste : staging, puis la PR de prod. Il n'y a pas de raccourci, parce qu'un raccourci serait aussi celui d'une image non testée. Le plus rapide reste de revenir en arrière d'abord, puis de corriger sans urgence.

Cela demande deux habitudes :

- **`main` est toujours livrable** : un travail inachevé est masqué par un réglage, pas gardé dans une branche. Sinon, le correctif embarque ce qui attendait.
- **Une version reste compatible avec la précédente** : pendant un canary, les deux tournent ensemble, et un retour en arrière relance l'ancienne [sur le nouveau schéma](database.md).

## Une vérification a échoué

| Symptôme | Où regarder |
|---|---|
| Statut `staging/smoke` rouge sur le commit | `kubectl -n staging logs -l job-name --tail=20` |
| Rien n'avance, aucun statut, aucune preview | le jeton `GITHUB_STATUS_TOKEN` manque ou a expiré : `task token` |
| La preview ne répond pas | `kubectl -n pr-<n> get pods` : `ImagePullBackOff` tant que la CI de la PR n'a pas publié l'image |
| La PR de prod ne s'ouvre pas | l'onglet Actions, workflow `promote` |
| Le déploiement attend, aucun nouveau pod | `kubectl -n <env> describe atlasmigration app` : le message de PostgreSQL y figure |
| Le canary est annulé | `kubectl -n <env> describe analysisrun` : la valeur mesurée y figure |
| Aucun nouveau pod | `kubectl -n <env> get events` : le message de Kyverno dit ce qui manque |
| `check` échoue sur une PR | `deploy/` ne vient pas du chart : lancer `./scripts/render.sh <env>` |
