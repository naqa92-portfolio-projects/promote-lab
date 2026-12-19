# Décisions

Chaque choix est donné avec ce qu'il coûte et ce qui le ferait changer. Ce qui reste dehors est dans la [Roadmap](roadmap.md).

## Construire une fois, promouvoir un digest

Reconstruire pour chaque environnement donne trois images différentes : une dépendance a pu changer entre-temps, et ce qui a été testé n'est plus ce qui est livré. Ici la CI construit une fois, et chaque environnement désigne l'image par son digest, que personne ne peut déplacer. Un tag, lui, peut être réécrit.

**Ce que ça coûte** : rien de propre à un environnement ne peut entrer dans l'image. Toute différence passe par la configuration.

## Un dépôt pour l'application, un pour le déploiement

La CI de l'application ne peut écrire qu'une chose ailleurs : la version de dev. L'historique du second dépôt se lit comme un journal des mises en production, sans commits de code au milieu, et un changement de configuration ne reconstruit pas l'image.

**Ce que ça coûte** : une évolution qui touche le code et sa configuration demande deux PR. Pour une petite équipe avec un seul service, un dépôt unique se défend.

## Des dossiers, pas des branches

Une branche par environnement oblige à fusionner, avec ses conflits et ses oublis. Avec un dossier par environnement sur `main`, comparer staging et la prod revient à comparer deux fichiers.

**Ce que ça coûte** : qui peut fusionner sur `main` peut toucher à tous les environnements. Si les droits doivent différer, `CODEOWNERS` exige une relecture par dossier.

## Le YAML final dans Git

Argo CD sait rendre un chart Helm lui-même. Le lab le rend avant, dans la promotion, et commite le résultat : la PR de prod montre exactement ce qui va changer dans le cluster, et une mise à jour de Helm ne modifie rien en silence.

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

## Dev et staging seuls, la prod par une personne

Dev et staging avancent dès que le test passe : attendre une validation n'y apprendrait rien. La prod demande une fusion, parce que le moment d'une mise en production est une décision, pas un résultat de test.

**Ce que ça coûte** : la prod prend du retard si personne ne fusionne. Avec une bonne couverture de tests et un canary éprouvé, cette étape peut disparaître.

## Une attestation, en plus de la signature

La signature dit que la CI a construit l'image. Elle ne dit pas qu'elle a été testée : une image construite il y a cinq minutes est signée elle aussi. Le passage en staging est donc attesté à part, et Kyverno exige les deux en prod. Sauter staging ne tient plus à la discipline de chacun.

L'attestation vit dans un package du dépôt de déploiement. Le dépôt qui promeut n'a ainsi aucun droit d'écriture sur l'image.

**Ce que ça coûte** : Kyverno, et une dépendance à Sigstore et à GHCR au démarrage des pods de prod.

## Un canary avec un vrai partage du trafic

Sans routage, Argo Rollouts approche 20 % en démarrant un pod sur cinq. Le pourcentage dépend alors du nombre de pods : impossible de commencer à 1 % sans en lancer cent. Ici la passerelle envoie réellement 20 % des requêtes au canary, quel que soit le nombre de pods, et mesure ses erreurs séparément.

Le partage passe par Gateway API, le standard de Kubernetes, et non par les ressources propres à Traefik. Changer de passerelle ne toucherait que la requête de mesure.

**Ce que ça coûte** : un contrôleur, un plugin et des métriques. Pour une application à faible trafic, un déploiement progressif classique suffit, car un canary qui ne voit que dix requêtes ne prouve rien.

## VictoriaMetrics en un seul serveur

L'analyse du canary a besoin d'une base de métriques, pas d'une plateforme d'observabilité. Un seul serveur suffit, et répond au même langage de requête que Prometheus.

**Ce que ça coûte** : ni tableau de bord, ni alerte.

## Trois namespaces, un cluster

Le sujet est le parcours d'une version, et il est identique avec trois clusters : seule l'adresse de destination change dans Argo CD. Un seul cluster tient sur un portable.

**Ce que ça coûte** : c'est l'écart le plus net avec une vraie production, où la prod a au minimum son propre cluster. Sinon, une mise à jour de Kubernetes ou une policy fautive touche tous les environnements à la fois.

## Grype bloquant, avant la publication

Une CVE haute ou critique qui a un correctif arrête la CI. Sans correctif, la bloquer n'aiderait personne. Le scan a lieu avant le push : une image refusée n'existe dans aucun registre.

**Ce que ça coûte** : une CVE publiée un matin peut bloquer un changement sans rapport avec elle.

## Et avec Flux ?

Le parcours ne dépend pas d'Argo CD. Le dépôt, la promotion, l'attestation et Kyverno resteraient identiques. Changeraient :

| Ici | Avec Flux |
|---|---|
| ApplicationSet | une `Kustomization` par environnement |
| Job lancé après la synchronisation | le même Job, appliqué par une `Kustomization` qui dépend de la première |
| Statut posé par le Job | possible aussi par le notification-controller, qui écrit des statuts de commit |
| Argo Rollouts | Flagger, ou Argo Rollouts qui fonctionne aussi sans Argo CD |

Argo CD est retenu pour son interface, qui montre l'état de chaque environnement sans ligne de commande, et parce qu'il est le plus demandé. Flux se défend quand personne n'a besoin d'interface : il est plus léger et s'appuie directement sur les droits Kubernetes.
