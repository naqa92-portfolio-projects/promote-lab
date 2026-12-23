# Contournements

Un contournement par entrée : cause en amont, où il vit, condition de sortie.

## Santé d'`AtlasMigration` dans Argo CD

- **Cause** : la règle intégrée à Argo CD 3.6.6 (`resource_customizations/db.atlasgo.io/AtlasMigration/health.lua`) ne lit que la condition `Ready`. Elle classe `Degraded` une migration qui attend sa base de travail, ce qui fait échouer la synchronisation, et un retour arrière, où Atlas refuse à raison de défaire une migration.
- **Où** : `resource.customizations.health.db.atlasgo.io_AtlasMigration` dans `helm/argocd.yaml`, le réglage d'Argo CD prévu pour remplacer une règle de santé. Le refus se reconnaît à son message exact : Argo CD n'ouvre pas la bibliothèque Lua `string`, et le code `ProtectedFlowError` couvre aussi des erreurs de configuration.
- **Upstream** : aucune issue ni PR dans argoproj/argo-cd ni dans ariga/atlas-operator (`gh-coverage search`, termes « atlas », « AtlasMigration », « argocd », « kstatus », « Degraded », « migrate down », 2026-12-19). `migrateDown.allow` d'Atlas supprimerait le message, mais autorise la suppression de données : écarté.
- **Sortie** : une version d'Argo CD dont la règle lit `Reconciling` et `observedGeneration`. La partie « retour arrière » reste tant qu'Atlas rapporte ce refus comme une erreur.
- Suivi: aucun — pas de fil amont trouvé
