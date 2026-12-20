# Architecture

```mermaid
flowchart LR
  W["<b>PR</b><br/>preview éphémère"] -->|fusion| CI["<b>CI</b><br/>build, scan<br/>signature"]
  CI -->|digest| S["<b>staging</b><br/>canary, test"]
  S -->|"test réussi<br/>attestation"| PR{{"<b>PR</b><br/>fusion"}}
  PR --> K{{"<b>Kyverno</b><br/>admission"}}
  K --> P["<b>prod</b><br/>canary"]
```

Chaque passage est une PR dans `promote-lab` : staging fusionne seul une fois la CI passée, la prod attend une personne. Argo CD applique le commit, puis le cluster y répond par un statut.

## Deux dépôts

| Dépôt | Contenu | Ce qu'il peut écrire |
|---|---|---|
| `promote-lab-app` | le code, son Dockerfile, sa CI | son image, et une branche de `promote-lab` pour proposer une version en staging |
| `promote-lab` | le chart, les versions déployées, les workflows de promotion | ses propres fichiers et ses attestations, jamais l'image |

## Ce que contient Git

| Chemin | Contenu |
|---|---|
| `chart/` | le modèle de l'application et les réglages de chaque environnement |
| `releases/<env>.yaml` | la version et son digest, écrits par la promotion |
| `deploy/<env>/` | le YAML final de l'application, de sa base et de ses [migrations](database.md), seul dossier lu par Argo CD pour staging et la prod |

Promouvoir, c'est recopier la version de staging en prod et refaire le rendu. Un changement du chart suit le même chemin : staging l'applique aussitôt, la prod à sa prochaine promotion. La CI refuse un `deploy/` qui ne correspond pas au rendu.

## Le parcours d'une version

1. **Build** : la CI de l'application teste, construit, scanne, pousse et signe l'image, puis propose son digest en staging par une PR, fusionnée dès que la CI passe.
2. **Staging** : Argo CD applique le changement, avec le même canary que la prod. Un Job, lancé dans l'image déployée, attend ensuite que la bonne version réponde, charge vingt pages, puis pose le statut `staging/smoke` sur le commit déployé.
3. **Preuve** : le statut déclenche `promote.yml`, qui signe une attestation « testée en staging » pour ce digest et ouvre la PR de prod.
4. **Prod** : une personne approuve et fusionne. Kyverno vérifie la signature et l'attestation, puis le canary commence.

Si staging a changé entre le test et la promotion, rien n'avance : le commit plus récent a son propre test.

Avant tout cela, une PR de l'application peut recevoir son propre environnement : voir [Avant la fusion](development.md).

## Le canary

| Palier | Ce qui se passe |
|---|---|
| 20 % | une requête sur cinq va vers la nouvelle version, pendant 30 s |
| Analyse | trois mesures du taux d'erreur vu par la passerelle, sur le seul canary |
| 50 % | pendant 15 s |
| 100 % | l'ancienne version est arrêtée |

Au-delà de 5 % d'erreurs, ou sans mesure, tout le trafic revient à l'ancienne version. En staging, la version s'arrête là : sans test réussi, pas de PR de prod. k6 simule des utilisateurs en continu : sans trafic, il n'y aurait rien à mesurer.

## Qui a le droit de quoi

| Identité | Droit | Sert à |
|---|---|---|
| CI de l'application | deploy key sur `promote-lab`, sans accès à `main` | proposer la version de staging |
| `promote.yml` | deploy key sans accès à `main`, jeton du workflow | ouvrir les PR, fusionner staging, signer l'attestation |
| Test dans le cluster | jeton limité aux statuts de commit | dire qu'un environnement marche |
| Argo CD | aucun pour Git, le dépôt est public ; le même jeton pour la liste des PR | déployer, ouvrir et fermer les previews |
| Personnes | PR contrôlée et approuvée, pas de push sur `main` | mettre en prod, changer la configuration |

Aucun workflow n'a d'accès au cluster : c'est lui qui lit Git et qui appelle GitHub.

## Si une pièce tombe ou fuit

| Ce qui arrive | Ce que ça donne en prod |
|---|---|
| Une deploy key est volée | rien sans approbation : `main` n'a aucune exemption, et `CODEOWNERS` exige une personne pour tout ce qui n'est pas une nouvelle version en staging |
| Le jeton de statut est volé | au pire, une version de staging est attestée sans son test ; elle attend encore l'approbation de la PR, puis le canary |
| Kyverno est arrêté ou plante | aucun nouveau pod n'entre : l'API server les refuse lui-même. L'application continue de répondre, et l'admission reprend seule 40 s après le retour de Kyverno |
| Sigstore est injoignable | rien : Kyverno vérifie les signatures avec les clés publiques qu'il a déjà. S'il redémarre pendant la panne, la prod se ferme jusqu'au retour de Sigstore |
| GitHub est injoignable | les promotions attendent, staging et la prod continuent de tourner |
