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

### 1. Récupérer les branches de la PR dans des worktrees

Un worktree est un deuxième dossier du même repo, sur une autre branche. Pour chaque repo touché par la PR :

```bash
git -C ../Koudmain-backend fetch
git -C ../Koudmain-backend worktree add --detach ../review/Koudmain-backend origin/<branche-de-la-PR>
```

Pour un repo que la PR ne touche pas, crée un worktree de `main` (`origin/main`) ou laisse son chemin pointer vers ton dossier habituel.

### 2. Configurer la stack de review (une seule fois)

```bash
cp .env.review.example .env.review
```

Ce fichier contient les chemins des worktrees et les ports de la stack de review. Il est chargé **après** `.env` : il ne remplace que ces valeurs, les secrets restent dans `.env`.

### 3. Lancer

| Commande | Ce qui démarre |
| --- | --- |
| `make review-backend` | backend + worker + DB + Redis de la PR |
| `make review-mobile` | idem + les deux apps mobiles (ou `review-mobile-worker`, `review-mobile-employer`) |
| `make review-web` | idem + le site web |

La DB de review est vide au premier lancement : `make review-migrate` puis `make review-seed`.
Utilise ces deux commandes et **pas** `npm run db:migrate` / `npm run db:seed` du backend : les scripts npm visent le conteneur `koudmain-backend` de ta stack habituelle.

Ports par défaut (voir `.env.review`) : API `3100`, worker `4100`, DB `15432`, Redis `6380`, web `8180`, Expo employeur `8182`, Expo worker `8183`.
Les apps mobiles de review appellent l'API sur le port de review uniquement si la branche mobile testée contient KDM-222. Sinon elles appellent ta stack habituelle sur le port 3000.

`make review-logs` suit les logs de tous les services de review.

### Lancer les tests du backend de la PR

```bash
make review-test
```

Démarre la `db-test` de review (port hôte `12345`), la migre et la seed, puis lance les tests unitaires et les tests e2e dans le conteneur `koudmain-review-backend`. La stack de review doit tourner (`make review-backend`).
N'utilise **pas** `npm run test` / `npm run test:e2e` du backend : ils visent ta stack habituelle.

### 4. Mettre à jour après de nouveaux commits sur la PR

```bash
git -C ../review/Koudmain-backend fetch
git -C ../review/Koudmain-backend checkout --detach origin/<branche-de-la-PR>
make review-backend    # rebuild + redémarrage
make review-migrate    # si la PR ajoute des migrations
```

### 5. Nettoyer

- `make review-down` arrête la stack de review et garde sa DB pour la prochaine review.
- Pour repartir d'une DB vide : `CONTAINER_PREFIX=koudmain-review docker compose -p koudmain-review --env-file .env --env-file .env.review down -v`.
- Pour supprimer un worktree : les conteneurs y ont créé des fichiers appartenant à root (`node_modules`, `dist`, `.expo`…), donc `git worktree remove` échoue. Supprime le dossier puis fais oublier le worktree à git :

  ```bash
  sudo rm -rf ../review/Koudmain-backend
  git -C ../Koudmain-backend worktree prune
  ```
