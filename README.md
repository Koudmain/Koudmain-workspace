# Koudmain-workspace

Ce dépôt contient la configuration globale et Docker Compose pour le projet Koudmain.

## Configuration initiale

<span style="color:red">**Attention : Avant de lancer les commandes Docker, vous devez impérativement créer un fichier `.env` à la racine du projet (vous pouvez le copier depuis `.env.example`).**</span>

Il est nécessaire de modifier les variables suivantes dans votre fichier `.env` pour indiquer les chemins absolus vers les différents dépôts sur votre machine locale :
- `BACKEND_PATH_FOLDER` : Chemin vers le dépôt du backend.
- `BACKEND_PATH_INIT_DB_FILE` : Chemin vers le fichier d'initialisation de la DB (probablement `{BACKEND_PATH_FOLDER}/db/koudmain-db.sql`).
- `WEB_PATH_FOLDER` : Chemin vers le dépôt du frontend web.
- `MOBILE_WORKER_PATH_FOLDER` : Chemin vers le dépôt de l'application mobile worker.
- `MOBILE_CLIENT_PATH_FOLDER` : Chemin vers le dépôt de l'application mobile client.

## Configurer le pre-commit à travers tous les repos

- Lance cette commande afin d'initier le binaire initiale.
`pipx install pre-commit && pipx ensurepath`

- Réinitialise le terminal

- Lance la règle du Makefile pour setup le pre-commit à travers tous les repos
`make configure-pre-commit`

## Utilisation de Docker (Makefile)

Un `Makefile` est mis à disposition pour simplifier le lancement et la gestion des différents services Docker.
L'utilisation de ces commandes est fortement recommandée pour garantir que les variables d'environnement (comme l'adresse IP locale pour le développement mobile) soient correctement passées aux conteneurs.

### Commandes disponibles

#### Lancement spécifique :
- `make backend` : Lance **uniquement le backend** (et la base de données PostgreSQL associée).
- `make web`     : Lance le **frontend web** ainsi que ses dépendances (backend & DB).
- `make mobile`  : Lance les **applications mobiles** (worker et client) ainsi que leurs dépendances (backend & DB). *Note : Cette commande se charge de récupérer automatiquement l'adresse IP locale de votre machine (nécessaire pour Expo) et de la transmettre aux conteneurs mobiles.*

#### Commandes générales :
- `make up`           : Lance **l'ensemble des services** en arrière-plan.
- `make down`         : Arrête et supprime tous les conteneurs liés au projet.
- `make build`        : Construit ou reconstruit l'ensemble des images Docker de tous les services.
- `make logs`         : Affiche en temps réel les journaux (logs) de tous les conteneurs.
- `make logs-worker`  : Affiche en temps réel les journaux du conteneur mobile-worker.
- `make logs-client`  : Affiche en temps réel les journaux du conteneur mobile-client.
- `make logs-backend` : Affiche en temps réel les journaux du conteneur backend.
- `make logs-web`     : Affiche en temps réel les journaux du conteneur frontend (web).
- `make help`         : Affiche un résumé de ces commandes directement dans le terminal (ou simplement `make`).

## Tester une PR (back + front) sans toucher à son environnement de dev

Une deuxième stack Docker, `koudmain-review`, tourne à côté de la stack habituelle. Elle a ses propres conteneurs (`koudmain-review-*`), sa propre DB, son propre Redis et ses propres ports. Ta stack, tes branches et ta DB ne bougent pas.

### 1. Configurer la stack de review

La première fois :

```bash
cp .env.review.example .env.review
```

Ce fichier contient les chemins des worktrees, les branches à reviewer et les ports de la stack de review. Il est chargé **après** `.env` : il ne remplace que ces valeurs, les secrets restent dans `.env`.

Pour chaque review, mets dans `.env.review` la branche de la PR de chaque repo qu'elle touche (`BACKEND_REVIEW_BRANCH`, `WORKER_REVIEW_BRANCH`, `MOBILE_REVIEW_BRANCH`, `WEB_REVIEW_BRANCH`). Un repo laissé vide ou absent prend `main`.

Un worktree est un deuxième dossier du même repo, sur une autre branche. Chaque `make review-*` qui démarre la stack lance d'abord `make review-sync`, qui :
- crée le worktree (`../review/<repo>`) depuis ton dossier habituel s'il n'existe pas encore ;
- fait un `git fetch` et met le worktree sur le dernier commit de sa branche (`origin/<branche>`, HEAD détaché).

Tous les worktrees configurés sont synchronisés, quelle que soit la commande `make review-*` lancée : relance `make review-migrate` si la PR backend ajoute des migrations.
Un repo dont le chemin dans `.env.review` pointe vers ton dossier habituel n'est jamais synchronisé.
Les changements locaux non commités d'un worktree sont gardés s'ils ne gênent pas le checkout. Sinon le checkout échoue et la stack ne démarre pas. Si l'ancien commit du worktree n'est plus sur aucune branche distante (commit fait dans le worktree, ou PR rebasée), la synchronisation affiche son SHA et la commande pour le récupérer.

### 2. Lancer

| Commande | Ce qui démarre |
| --- | --- |
| `make review-backend` | backend + worker + DB + Redis de la PR |
| `make review-mobile` | idem + les deux apps mobiles (ou `review-mobile-worker`, `review-mobile-employer`) |
| `make review-web` | idem + le site web |

La DB de review est vide au premier lancement : `make review-migrate` puis `make review-seed`.
Utilise ces deux commandes et **pas** `npm run db:migrate` / `npm run db:seed` du backend : les scripts npm visent le conteneur `koudmain-backend` de ta stack habituelle.

Ports par défaut (voir `.env.review`) : API `3100`, worker `4100`, DB `15432`, Redis `6380`, web `8180`, Expo employeur `8182`, Expo worker `8183`.
Les apps mobiles de review ne marchent que si la branche mobile testée contient KDM-222 (ports configurables et `EXPO_PORT` lu par le `Dockerfile`). Sinon Metro écoute sur le port habituel (8082 / 8083), que la stack de review ne publie pas, et le téléphone peut ouvrir l'app de ta stack habituelle : fais rebaser la branche sur `main`.

`make review-logs` suit les logs de tous les services de review.

### Lancer les tests du backend de la PR

```bash
make review-test
```

Démarre la `db-test` de review (port hôte `12345`), la migre et la seed, puis lance les tests unitaires et les tests e2e dans le conteneur `koudmain-review-backend`. La stack de review doit tourner (`make review-backend`).
N'utilise **pas** `npm run test` / `npm run test:e2e` du backend : ils visent ta stack habituelle.

### 3. Mettre à jour après de nouveaux commits sur la PR

Relance la même commande : elle récupère les nouveaux commits et reconstruit les images.

```bash
make review-backend    # sync des worktrees + rebuild + redémarrage
make review-migrate    # si la PR ajoute des migrations
```

### 4. Nettoyer

- `make review-down` arrête la stack de review et garde sa DB pour la prochaine review.
- `make review-reset` arrête la stack de review et supprime ses données (DB, DB de test, Redis), pour repartir d'une base propre. Les données de ta stack habituelle ne sont pas touchées.
- Pour supprimer un worktree : les conteneurs y ont créé des fichiers appartenant à root (`node_modules`, `dist`, `.expo`…), donc `git worktree remove` échoue. Supprime le dossier puis fais oublier le worktree à git :

  ```bash
  sudo rm -rf ../review/Koudmain-backend
  git -C ../Koudmain-backend worktree prune
  ```
