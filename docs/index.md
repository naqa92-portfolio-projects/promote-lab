# promote-lab

## Ce que j’ai construit

Dans ce lab personnel, je voulais pouvoir prouver que l’image déployée en prod était celle testée en staging. J’ai construit une chaîne GitOps où le test de staging produit une attestation que le cluster vérifie avant d’accepter l’image. [Voir le parcours](architecture.md).

## Pourquoi ce choix

Je construis l’image une seule fois et je promeus son digest. Une reconstruction pourrait embarquer une autre dépendance. En contrepartie, les différences entre environnements passent par la configuration. [Décisions](decisions.md).

## Ce qui a cassé

J’ai volontairement cassé la configuration de prod. Le test de staging restait vert. Argo Rollouts a retiré le canary en 37 secondes après la fusion (`task demo:broken`). J’ai ensuite annulé le changement dans Git pour retirer la configuration fautive. [Diagnostic et retour à la normale](demo.md#4-une-panne-que-staging-ne-pouvait-pas-voir).

![La PR de prod : une version et un digest changent, rien d'autre](img/pr-prod.png)

## Explorer le lab

- **Une seule image** : staging et la prod affichent le même digest. Seule leur configuration diffère.
- **Un essai avant la fusion** : sur le poste sans Kubernetes, puis dans un [environnement créé par la PR](development.md).
- **Une promotion sans accès au cluster** : un test tourne dans le cluster et pose son résultat sur le commit. Ce statut déclenche l'étape suivante.
- **Une preuve, pas une promesse** : le passage en staging est signé, et Kyverno l'exige à l'entrée de la prod.
- **Personne au-dessus des règles** : ni clé ni robot n'écrit sur `main`, et la prod demande une approbation.
- **Une mise en prod progressive** : 20 % du trafic, une analyse des erreurs, puis le reste. Une version qui échoue est retirée seule.
- **Un retour arrière banal** : annuler la PR de prod.
- **Une base qui évolue sans coupure** : les [migrations](database.md) passent avant l'application, et la CI refuse celle qui casserait la version en place.

## En chiffres

| Mesure | Résultat | Comment la refaire |
|---|---|---|
| Du lancement du build à la PR de prod, sans intervention | 7 min 23 | `task release` |
| De l'ouverture d'une PR à sa preview | 3 min 38 | label `preview` |
| Version saine, de la fusion à 100 % du trafic | 82 s, 2 960 requêtes, aucune erreur | `task demo:canary` |
| Version qui échoue, de la fusion au retrait automatique | 37 s, 21 requêtes en erreur sur 280 | `task demo:broken` |
| Retour à la version précédente, après la fusion | 19 s | `task demo:rollback` |
| Installation complète, cluster compris | 3 min 50 | `task up` |
| Affirmations de cette documentation vérifiées par une commande | 20 sur 20 | `task verify` |

Mesuré les 19 et 20 décembre 2026 sur un portable, avec un cluster kind et les runners gratuits de GitHub.

## Lancer le lab

Prérequis : Linux ou WSL2, Docker et [devbox](https://www.jetify.com/devbox), qui fournit les outils aux versions du dépôt. Compter 5 Go de mémoire et quatre minutes.

```bash
git clone https://github.com/naqa92-portfolio-projects/promote-lab.git
cd promote-lab
devbox run -- task up       # cluster kind, plateforme, staging et prod
devbox run -- task verify   # vérifie de bout en bout ce que cette documentation affirme
```

| Adresse | Contenu |
|---|---|
| <http://staging.localtest.me:8088>, [prod](http://prod.localtest.me:8088) | l'application dans chaque environnement |
| <http://argocd.localtest.me:8088> | Argo CD, en lecture seule |
| <http://rollouts.localtest.me:8088/rollouts/prod> | Argo Rollouts, pendant un canary |

| Commande | Effet |
|---|---|
| `task status` | la version et le digest de chaque environnement |
| `task release` | construit une version et la suit jusqu'à la PR de prod |
| `task demo:canary` | fusionne cette PR et suit la mise en prod |
| `task demo:broken` | une configuration cassée est retirée par le canary |
| `task demo:rollback` | annule le dernier changement de prod |
| `task demo:untested` | une image jamais testée en staging est refusée en prod |
| `task demo:no-kyverno` | sans Kyverno, la prod se ferme au lieu de s'ouvrir |
| `task preview:share PR=<n>` | donne une adresse publique temporaire à la preview d'une PR |
| `task down` | supprime le cluster |

`task up`, `status`, `verify`, `demo:untested`, `demo:no-kyverno` et `preview:share` marchent pour tout le monde. `release`, `demo:canary`, `demo:broken` et `demo:rollback` écrivent dans les dépôts et demandent donc d'en avoir les droits : la [Démo](demo.md) montre ce qu'elles donnent.
