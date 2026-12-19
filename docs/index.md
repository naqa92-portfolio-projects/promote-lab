# promote-lab

Une image de conteneur est construite une seule fois, puis passe de dev à staging et à la prod sans jamais être reconstruite. Git dit ce qui tourne où, chaque environnement prouve que la version marche avant de la laisser avancer, et la prod refuse toute image qui n'est pas passée par staging.

![La PR de prod : une version et un digest changent, rien d'autre](img/pr-prod.png)

## Ce que le lab montre

- **Une seule image** : les trois environnements affichent le même digest. Seule leur configuration diffère.
- **Une promotion sans accès au cluster** : un test tourne dans le cluster et pose son résultat sur le commit. Ce statut déclenche l'étape suivante.
- **Une preuve, pas une promesse** : le passage en staging est signé, et Kyverno l'exige à l'entrée de la prod.
- **Une mise en prod progressive** : 20 % du trafic, une analyse des erreurs, puis le reste. Une version qui échoue est retirée seule.
- **Un retour arrière banal** : annuler la PR de prod.

Le choix de chaque brique, et ce qu'il coûte : [Décisions](decisions.md).

## Lancer le lab

Prérequis : Linux ou WSL2, Docker et [devbox](https://www.jetify.com/devbox), qui fournit les outils aux versions du dépôt. Compter 5 Go de mémoire et trois minutes.

```bash
git clone https://github.com/naqa92-portfolio-projects/promote-lab.git
cd promote-lab
devbox run -- task up       # cluster kind, plateforme, dev, staging et prod
devbox run -- task verify   # vérifie de bout en bout ce que cette documentation affirme
```

| Adresse | Contenu |
|---|---|
| <http://dev.localtest.me:8088>, [staging](http://staging.localtest.me:8088), [prod](http://prod.localtest.me:8088) | l'application dans chaque environnement |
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
| `task down` | supprime le cluster |

`task up`, `status`, `verify` et `demo:untested` marchent pour tout le monde. `release`, `demo:canary`, `demo:broken` et `demo:rollback` écrivent dans les dépôts et demandent donc d'en avoir les droits : la [Démo](demo.md) montre ce qu'elles donnent.
