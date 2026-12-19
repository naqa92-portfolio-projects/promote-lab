# Décisions

Chaque choix est donné avec ce qu'il coûte et ce qui le ferait changer. Ce qui reste dehors est dans la [Roadmap](roadmap.md).

## Construire une fois, promouvoir un digest

Reconstruire pour chaque environnement donne des images différentes : une dépendance a pu changer entre-temps, et ce qui a été testé n'est plus ce qui est livré. Ici la CI construit une fois, et chaque environnement désigne l'image par son digest, que personne ne peut déplacer. Un tag, lui, peut être réécrit.

**Ce que ça coûte** : rien de propre à un environnement ne peut entrer dans l'image. Toute différence passe par la configuration.

## Un dépôt pour l'application, un pour le déploiement

La CI de l'application ne peut faire qu'une chose ailleurs : proposer une version en staging. L'historique du second dépôt se lit comme un journal des mises en production, sans commits de code au milieu, et un changement de configuration ne reconstruit pas l'image.

**Ce que ça coûte** : une évolution qui touche le code et sa configuration demande deux PR.

## Des dossiers, pas des branches

Une branche par environnement oblige à fusionner, avec ses conflits et ses oublis. Avec un dossier par environnement sur `main`, comparer staging et la prod revient à comparer deux fichiers.

Les droits suivent les dossiers : `CODEOWNERS` laisse une nouvelle version avancer seule en staging, et exige une approbation pour tout le reste.

**Ce que ça coûte** : le même YAML existe une fois par environnement. Il est généré, jamais recopié à la main.

## Le YAML final dans Git

Argo CD sait rendre un chart Helm lui-même. Le lab le rend avant, dans la promotion, et commite le résultat : la PR de prod montre exactement ce qui va changer dans le cluster, et une mise à jour de Helm ne modifie rien en silence.

Les environnements de PR font exception : Argo CD rend leur chart lui-même, parce que leur YAML disparaît avec eux et que personne ne le relirait.

**Ce que ça coûte** : des fichiers générés dans le dépôt, et un contrôle de CI pour que personne ne les édite à la main.

## Un statut de commit pour avancer

Le test tourne dans le cluster, là où l'application est joignable, et pose son résultat sur le commit. GitHub déclenche alors la promotion. La CI n'a ni accès au cluster ni attente à gérer, et le résultat reste visible dans l'historique.

| Alternative | Pourquoi pas ici |
|---|---|
| La CI attend la fin du déploiement | il faut lui ouvrir le cluster et payer l'attente |
| Argo CD Image Updater | suit un registre, ne sait pas si la version marche |
| Kargo | fait tout cela, avec une interface, mais ajoute un contrôleur et ses concepts pour une seule application |
| GitOps Promoter | ouvre une PR par environnement ; plus utile quand ils sont nombreux |

**Ce que ça coûte** : un jeton dans le cluster, limité aux statuts d'un seul dépôt, et environ 150 lignes de workflow à maintenir. À partir de quelques services, Kargo devient le meilleur choix.

## Des PR, même pour les robots

Le plus simple serait d'exempter les deploy keys de la règle de `main`. Une clé volée suffirait alors pour écrire en prod. Ici personne n'est exempté : la CI pousse une branche, GitHub en fait une PR et la fusionne quand le contrôle passe. L'administrateur, seul mainteneur ici, peut fusionner sa propre PR sans seconde approbation, jamais sans le contrôle.

**Ce que ça coûte** : deux PR par version, et une trentaine de secondes par environnement.

## Pas d'environnement de développement permanent

Le développement a lieu avant la fusion : sur le poste, puis dans la preview de la PR, qui disparaît avec elle. Après la fusion, l'image candidate va droit en staging. Un environnement d'intégration permanent entre les deux rejouerait le même test sur la même image, quatre minutes plus tôt : staging reçoit déjà tous les changements réunis, et sa base a déjà un passé.

**Ce que ça coûte** : une mauvaise version bloque staging. Avec plusieurs équipes ou plusieurs services, ou si staging doit rester stable pour une recette, une intégration permanente redevient utile : un dossier et une étape de promotion de plus.

## Staging seul, la prod par une personne

Staging avance dès que la CI passe : attendre une validation n'y apprendrait rien. La prod demande une approbation, parce que le moment d'une mise en production est une décision, pas un résultat de test.

**Ce que ça coûte** : la prod prend du retard si personne ne fusionne. Avec une bonne couverture de tests et un canary éprouvé, cette étape peut disparaître.

## Une attestation, en plus de la signature

La signature dit que la CI a construit l'image. Elle ne dit pas qu'elle a été testée : une image construite il y a cinq minutes est signée elle aussi. Le passage en staging est donc attesté à part, et Kyverno exige les deux en prod. Sauter staging ne tient plus à la discipline de chacun.

L'attestation vit dans un package du dépôt de déploiement. Le dépôt qui promeut n'a ainsi aucun droit d'écriture sur l'image.

Un contrôle d'admission ne vaut que s'il est là. Quand on arrête Kyverno, il retire ses webhooks et plus rien ne filtre. Une `ValidatingAdmissionPolicy`, exécutée par l'API server lui-même, refuse donc tout pod de prod tant que Kyverno ne contrôle pas.

**Ce que ça coûte** : Kyverno devient nécessaire pour démarrer un pod en prod. En production, il tourne avec trois répliques.

## Un canary avec un vrai partage du trafic

Sans routage, Argo Rollouts approche 20 % en démarrant un pod sur cinq. Le pourcentage dépend alors du nombre de pods : impossible de commencer à 1 % sans en lancer cent. Ici la passerelle envoie réellement 20 % des requêtes au canary, quel que soit le nombre de pods, et mesure ses erreurs séparément.

Le partage passe par Gateway API, le standard de Kubernetes, et non par les ressources propres à Traefik. Changer de passerelle ne toucherait que la requête de mesure.

**Ce que ça coûte** : un contrôleur, un plugin et des métriques. Il faut aussi assez de trafic pour mesurer : le lab le simule avec k6.

## VictoriaMetrics en un seul serveur

L'analyse du canary a besoin d'une base de métriques, pas d'une plateforme d'observabilité. Un seul serveur suffit, et répond au même langage de requête que Prometheus.

**Ce que ça coûte** : un pod. Les tableaux de bord et les alertes sont le sujet d'[observability-lab](https://naqa92-portfolio-projects.github.io/observability-lab/).

## Les migrations avant l'application, par un opérateur

Une application qui migre sa base au démarrage le fait dans chaque pod, avec des droits sur le schéma, et un échec se découvre pendant le canary. Ici les migrations passent avant : si elles échouent, aucun pod de la nouvelle version ne démarre.

| Alternative | Pourquoi pas ici |
|---|---|
| Migration au démarrage de l'application | l'ancienne et la nouvelle version démarrent des pods en même temps pendant un canary |
| Job avant le déploiement | marche partout, mais il faut écrire l'attente, les reprises et les sécurités |

Les fichiers voyagent dans la PR de promotion, et non dans l'image : Atlas Operator ne lit pas une image, et la personne qui approuve la prod voit le SQL qui va s'exécuter. La CI vérifie qu'ils viennent du commit de cette image.

**Ce que ça coûte** : deux opérateurs, et un contrôle de santé écrit pour Argo CD, qui ne connaît pas encore toutes les réponses d'Atlas.

## Le schéma ne revient pas en arrière

Annuler une version ramène son image, pas son schéma. Une migration inverse supprimerait des données écrites entre-temps. Chaque migration reste donc compatible avec la version précédente, et la CI l'impose en lançant l'image de la prod sur le nouveau schéma.

**Ce que ça coûte** : renommer une colonne demande deux versions, une qui ajoute et une qui retire.

## Développer sans Kubernetes

Un cluster sur le poste de chaque développeur coûte de la mémoire et du temps, pour des questions qui se posent rarement en écrivant du code. Docker Compose lance la même image, avec le code monté dedans. Ce qui dépend de Kubernetes se voit dans la preview.

**Ce que ça coûte** : un second fichier qui décrit l'application. Quand il y a trop de services pour tenir sur un poste, Tilt ou mirrord prennent le relais.

## Une preview à la demande

Un environnement par PR permet d'essayer un changement avant de le fusionner. Il n'est créé que si la PR porte un label, car la plupart des PR se relisent sans. C'est le cluster qui va lire la liste des PR : la CI n'a toujours aucun accès au cluster.

| Alternative | Pourquoi pas ici |
|---|---|
| La CI lance `helm install` | plus direct quand elle peut joindre le cluster, ce qui n'est pas le cas ici |
| Un vCluster par PR | utile quand la PR change des ressources communes au cluster, comme une CRD |

À la fermeture de la PR, tout disparaît : le namespace dans le cluster, les images dans le registre.

**Ce que ça coûte** : une lecture de GitHub toutes les 30 secondes. Un webhook la remplace quand GitHub peut joindre Argo CD.

## Un seul cluster

Un choix de lab : tout tient sur un portable et démarre en quatre minutes. Le sujet est le parcours d'une version, et il serait le même avec un cluster par environnement.

**En production**, la prod a son propre cluster, pour qu'une mise à jour de Kubernetes ne touche pas tout à la fois. Chaque cluster a alors son Argo CD, qui lit son dossier `deploy/<env>`. Le dépôt, la promotion et l'attestation ne changent pas.

## Grype bloquant, avant la publication

Une CVE haute ou critique qui a un correctif arrête la CI. Sans correctif, la bloquer n'aiderait personne. Le scan a lieu avant le push : une image refusée n'existe dans aucun registre.

**Ce que ça coûte** : une CVE publiée un matin peut bloquer un changement sans rapport avec elle. C'est voulu : Renovate propose la mise à jour, et la corriger passe avant.

## Et avec Flux ?

Le parcours ne dépend pas d'Argo CD. Le dépôt, la promotion, l'attestation et Kyverno resteraient identiques. Changeraient :

| Ici | Avec Flux |
|---|---|
| ApplicationSet | une `Kustomization` par environnement |
| Job lancé après la synchronisation | le même Job, appliqué par une `Kustomization` qui dépend de la première |
| Statut posé par le Job | possible aussi par le notification-controller, qui écrit des statuts de commit |
| Argo Rollouts | Flagger, ou Argo Rollouts qui fonctionne aussi sans Argo CD |

Argo CD est retenu pour son interface, qui montre l'état de chaque environnement sans ligne de commande, et parce qu'il est le plus demandé. Flux se défend quand personne n'a besoin d'interface : il est plus léger et s'appuie directement sur les droits Kubernetes.
