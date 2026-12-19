# Architecture

```mermaid
flowchart LR
  subgraph app["promote-lab-app"]
    CI["CI : build unique<br/>scan Grype · signature"]
  end
  CI -->|image| G[("GHCR")]
  subgraph git["promote-lab"]
    D["deploy/dev"] --> S["deploy/staging"] -->|PR| P["deploy/prod"]
  end
  CI -->|digest| D
  subgraph kind["Cluster kind"]
    A["Argo CD"] --> dev --> T1["test"]
    A --> staging --> T2["test"]
    A --> K{"Kyverno"} --> prod["prod<br/>canary"]
  end
  git -->|lu par| A
  T1 -.->|statut dev/smoke| S
  T2 -.->|statut staging/smoke| P
```

## Deux dépôts

| Dépôt | Contenu | Ce qu'il peut écrire |
|---|---|---|
| `promote-lab-app` | le code, son Dockerfile, sa CI | son image, et la version de dev dans `promote-lab` |
| `promote-lab` | le chart, les versions déployées, les workflows de promotion | ses propres fichiers et ses attestations, jamais l'image |

## Ce que contient Git

```text
chart/                 le modèle de l'application, et les réglages de chaque environnement
releases/<env>.yaml    version et digest : deux lignes, écrites par la promotion
deploy/<env>/app.yaml  le YAML final, rendu par scripts/render.sh ; seul dossier lu par Argo CD
```

Promouvoir, c'est recopier `releases/<env>.yaml` dans l'environnement suivant et refaire le rendu. Un changement du chart suit le même chemin : dev l'applique aussitôt, staging et la prod à leur prochaine promotion. La CI refuse un `deploy/` qui ne correspond pas au rendu.

## Le parcours d'une version

1. **Build** : la CI de l'application teste, construit, scanne, pousse et signe l'image, puis écrit son digest dans dev.
2. **Dev** : Argo CD applique le changement. Un Job attend que la bonne version réponde, charge vingt pages, puis pose le statut `dev/smoke` sur le commit déployé.
3. **Staging** : le statut déclenche `promote.yml`, qui écrit la même version dans staging. Le même test pose `staging/smoke`.
4. **Preuve** : `promote.yml` signe une attestation « testée en staging » pour ce digest et ouvre la PR de prod.
5. **Prod** : une personne relit et fusionne. Kyverno vérifie la signature et l'attestation, puis le canary commence.

Si dev a changé entre le test et la promotion, rien n'avance : le commit plus récent a son propre test.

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
| CI de l'application | deploy key sur `promote-lab` | écrire la version de dev |
| `promote.yml` | deploy key, jeton du workflow | écrire staging, ouvrir la PR de prod, signer l'attestation |
| Test dans le cluster | jeton limité aux statuts de commit | dire qu'un environnement marche |
| Argo CD | aucun, le dépôt est public | lire Git |
| Personnes | PR contrôlée, pas de push sur `main` | mettre en prod, changer la configuration |

Aucun workflow n'a d'accès au cluster : c'est lui qui lit Git et qui appelle GitHub.

## Les limites

- **Les deploy keys contournent la règle de `main`** : qui en vole une peut écrire dans Git sans PR. Kyverno refuserait encore une image non testée, pas un changement de configuration.
- **Le statut de commit déclenche l'attestation** : qui peut poser un statut sur `promote-lab` peut faire passer une version de dev pour testée.
- **Un seul cluster** : dev, staging et la prod partagent le même plan de contrôle. Une panne du cluster les touche tous.
- **L'admission dépend de Sigstore et de GHCR** : s'ils sont injoignables, aucun nouveau pod n'entre en prod. Les pods en place continuent de tourner.
