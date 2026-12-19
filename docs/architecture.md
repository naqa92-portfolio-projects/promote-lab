# Architecture

```mermaid
flowchart LR
  CI["<b>CI</b><br/>build, scan<br/>signature"] -->|digest| D["<b>intégration</b><br/>test"]
  D -->|"test réussi"| S["<b>staging</b><br/>test"]
  S -->|"test réussi<br/>attestation"| PR{{"<b>PR</b><br/>fusion"}}
  PR --> K{{"<b>Kyverno</b><br/>admission"}}
  K --> P["<b>prod</b><br/>canary"]
```

Chaque passage est une PR dans `promote-lab` : l'intégration et staging fusionnent seuls une fois la CI passée, la prod attend une personne. Argo CD applique le commit, puis le cluster y répond par un statut.

## Deux dépôts

| Dépôt | Contenu | Ce qu'il peut écrire |
|---|---|---|
| `promote-lab-app` | le code, son Dockerfile, sa CI | son image, et une branche de `promote-lab` pour proposer une version en intégration |
| `promote-lab` | le chart, les versions déployées, les workflows de promotion | ses propres fichiers et ses attestations, jamais l'image |

## Ce que contient Git

| Chemin | Contenu |
|---|---|
| `chart/` | le modèle de l'application et les réglages de chaque environnement |
| `releases/<env>.yaml` | la version et son digest, écrits par la promotion |
| `deploy/<env>/app.yaml` | le YAML final, seul dossier lu par Argo CD pour ces trois environnements |

Promouvoir, c'est recopier `releases/<env>.yaml` dans l'environnement suivant et refaire le rendu. Un changement du chart suit le même chemin : l'intégration l'applique aussitôt, staging et la prod à leur prochaine promotion. La CI refuse un `deploy/` qui ne correspond pas au rendu.

## Le parcours d'une version

1. **Build** : la CI de l'application teste, construit, scanne, pousse et signe l'image, puis propose son digest en intégration par une PR, fusionnée dès que la CI passe.
2. **Intégration** : Argo CD applique le changement. Un Job attend que la bonne version réponde, charge vingt pages, puis pose le statut `integration/smoke` sur le commit déployé.
3. **Staging** : le statut déclenche `promote.yml`, qui propose la même version en staging, de la même façon. Le même test pose `staging/smoke`.
4. **Preuve** : `promote.yml` signe une attestation « testée en staging » pour ce digest et ouvre la PR de prod.
5. **Prod** : une personne approuve et fusionne. Kyverno vérifie la signature et l'attestation, puis le canary commence.

Si l'intégration a changé entre le test et la promotion, rien n'avance : le commit plus récent a son propre test.

Avant tout cela, une PR de l'application peut recevoir son propre environnement : voir [Avant la fusion](development.md).

## Le canary

| Palier | Ce qui se passe |
|---|---|
| 20 % | une requête sur cinq va vers la nouvelle version, pendant 30 s |
| Analyse | trois mesures du taux d'erreur vu par la passerelle, sur le seul canary |
| 50 % | pendant 15 s |
| 100 % | l'ancienne version est arrêtée |

Au-delà de 5 % d'erreurs, ou sans mesure, tout le trafic revient à l'ancienne version. k6 simule des utilisateurs en continu : sans trafic, il n'y aurait rien à mesurer.

## Qui a le droit de quoi

| Identité | Droit | Sert à |
|---|---|---|
| CI de l'application | deploy key sur `promote-lab`, sans accès à `main` | proposer la version d'intégration |
| `promote.yml` | deploy key sans accès à `main`, jeton du workflow | ouvrir les PR, fusionner l'intégration et staging, signer l'attestation |
| Test dans le cluster | jeton limité aux statuts de commit | dire qu'un environnement marche |
| Argo CD | aucun pour Git, le dépôt est public ; le même jeton pour la liste des PR | déployer, ouvrir et fermer les previews |
| Personnes | PR contrôlée et approuvée, pas de push sur `main` | mettre en prod, changer la configuration |

Aucun workflow n'a d'accès au cluster : c'est lui qui lit Git et qui appelle GitHub.

## Si une pièce tombe ou fuit

| Ce qui arrive | Ce que ça donne en prod |
|---|---|
| Une deploy key est volée | rien sans approbation : `main` n'a aucune exemption, et `CODEOWNERS` exige une personne pour tout ce qui n'est pas une nouvelle version en intégration ou en staging |
| Le jeton de statut est volé | au pire, une version de staging est attestée sans son test ; elle attend encore l'approbation de la PR, puis le canary |
| Kyverno est arrêté ou plante | aucun nouveau pod n'entre : l'API server les refuse lui-même. L'application continue de répondre, et l'admission reprend seule 40 s après le retour de Kyverno |
| Sigstore est injoignable | rien : Kyverno vérifie les signatures avec les clés publiques qu'il a déjà. S'il redémarre pendant la panne, la prod se ferme jusqu'au retour de Sigstore |
| GitHub est injoignable | les promotions attendent, les trois environnements continuent de tourner |
