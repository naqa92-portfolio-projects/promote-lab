# Roadmap

Ce que le lab laisse dehors pour rester lisible, et ce qui justifierait de l'ajouter. Les arguments sont dans les [Décisions](decisions.md).

## Prochaines étapes

| Sujet | Ce que cela montrera |
|---|---|
| Environnement par pull request | essayer une version avant de la fusionner |
| Boucle de développement locale | du code à la PR sans Kubernetes |
| Base de données et migrations | faire évoluer un schéma pendant que deux versions tournent |

## Briques écartées

| Brique | Ce qu'elle apporterait | Ce qui la justifierait |
|---|---|---|
| Cluster de prod séparé | une panne ou une mise à jour de Kubernetes ne touche pas tous les environnements | toute vraie production |
| Kargo | une vue de toutes les versions en route, le choix de celle qui avance | plusieurs services, ou un workflow qui déborde |
| GitOps Promoter | une PR par environnement pour toute la configuration | beaucoup d'environnements à garder en phase |
| Grafana, logs et alertes | comprendre un incident, pas seulement le détecter | une équipe d'astreinte ; couvert par [observability-lab](https://naqa92-portfolio-projects.github.io/observability-lab/) |
| External Secrets | secrets hors de Git, rotation | une application qui a un secret |

## Contrôles à ajouter

| Sujet | Pourquoi |
|---|---|
| Nouveau scan avant la prod | voir une CVE parue pendant le passage en staging |
| Passage d'urgence signé | sauter staging avec une seconde approbation, et une attestation distincte qui le dit |
| Correctif depuis la version de prod | corriger sans embarquer `main`, quand les livraisons sont espacées |
| Provenance SLSA | prouver de quel commit l'image est issue |
