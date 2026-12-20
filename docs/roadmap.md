# Roadmap

Ce que le lab laisse dehors pour rester lisible, et ce qui justifierait de l'ajouter. Les arguments sont dans les [Décisions](decisions.md).

## Briques écartées

| Brique | Ce qu'elle apporterait | Ce qui la justifierait |
|---|---|---|
| Cluster de prod séparé | une panne ou une mise à jour de Kubernetes ne touche pas tous les environnements | toute vraie production |
| Kargo | une vue de toutes les versions en route, le choix de celle qui avance | plusieurs services, ou un workflow qui déborde |
| GitOps Promoter | une PR par environnement pour toute la configuration | beaucoup d'environnements à garder en phase |
| Grafana, logs et alertes | comprendre un incident, pas seulement le détecter | une équipe d'astreinte ; couvert par [observability-lab](https://naqa92-portfolio-projects.github.io/observability-lab/) |
| Sauvegardes et restauration de la base | revenir à un instant donné après une erreur humaine | toute base dont les données comptent |
| Réplicas PostgreSQL | survivre à la perte d'un nœud | une vraie production, sur plusieurs nœuds |
| External Secrets | secrets hors de Git, rotation | une application qui a un secret |

## Variantes du parcours

| Sujet | Ce qui la justifierait |
|---|---|
| Intégration permanente | plusieurs équipes ou services, ou un staging qui doit rester stable |
| Merge queue | beaucoup de PR fusionnées en même temps, à tester ensemble avant la fusion |
| Copie anonymisée des données dans les previews | des migrations dont le risque dépend du volume ou du contenu réel |
| Nouveau scan avant la prod | des versions qui restent plusieurs jours en staging |
| Passage d'urgence signé | une astreinte qui doit pouvoir sauter staging, avec une seconde approbation et une attestation qui le dit |
| Approbation signée, exigée par Kyverno | un contexte réglementé, où l'accord d'une personne doit se prouver sans dépendre de GitHub |
| Correctif depuis la version de prod | des livraisons espacées, où `main` a déjà beaucoup avancé |
| Provenance SLSA | des images consommées par d'autres équipes ou d'autres entreprises |
