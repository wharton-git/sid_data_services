# SID

Plateforme de démonstration pour la détection de fraude bancaire avec un pipeline d'ingestion CSV, un entrepôt de données PostgreSQL en étoile, une API Go et une interface React.

Le projet a deux usages principaux :
- montrer un pipeline SID sérieux de bout en bout via l'import CSV ;
- montrer quelque chose immédiatement via un générateur rapide de transactions crédibles.

## Aperçu

SID est composé de 3 briques :
- `frontend/` : interface React + TypeScript + Vite pour piloter la démo et visualiser les KPI ;
- `backend/` : API HTTP en Go avec Gin ;
- `scriptSQL/` : initialisation PostgreSQL, schéma décisionnel, vues analytiques, seed de données et fonction ETL.

Ports par défaut :
- `3000` : frontend
- `8081` : backend exposé sur l'hôte
- `5432` : PostgreSQL

## Fonctionnement

### Flux fonctionnel

1. L'utilisateur importe un CSV ou lance la génération rapide.
2. Le frontend appelle l'API backend.
3. Le backend insère les lignes dans `sid_fraude.stg_transactions`.
4. La fonction SQL `sid_fraude.process_pending_stg_transactions()` valide, enrichit et charge les données.
5. Les vues analytiques sont relues par l'API.
6. Le dashboard se met à jour immédiatement.

### Modèle de données

Le schéma PostgreSQL est créé dans `sid_fraude` avec :
- des tables de staging : `stg_transactions`, `stg_clients`, `stg_blacklist`, `stg_historique_fraudes`
- des dimensions : `dim_client`, `dim_marchand`, `dim_temps`, `dim_statut`
- une table de faits : `fait_transactions`
- un journal ETL : `log_etl`

Les vues principales utilisées par l'application sont :
- `v_transactions_enrichies`
- `v_alertes_urgentes`
- `v_kpi_mensuel`
- `v_top_clients_risque`
- `v_top_marchands_suspects`

### Règles de scoring fraude

Le score de risque est calculé en SQL par `sid_fraude.calcul_score_risque(...)` avec 5 règles :
- `R1` anomalie géographique : `+40`
- `R2` blacklist client ou marchand : `+50`
- `R3` montant anormal : `+30`
- `R4` fréquence élevée : `+20`
- `R5` horaire suspect : `+10`

Le score est plafonné à `100`, puis traduit en statut :
- `NORMAL`
- `SUSPECT`
- `RISQUE_ELEVE`
- `FRAUDULEUX`

## Deux mécanismes de démonstration

### 1. Import CSV

Usage recommandé quand on veut montrer le sérieux du pipeline.

Ce mode permet de démontrer :
- le chargement d'un fichier métier ;
- la validation des colonnes et des formats ;
- l'écriture en staging ;
- le traitement ETL SQL ;
- l'alimentation de l'entrepôt et des vues analytiques.

Colonnes minimales attendues :
- `transaction_id`
- `client_id`
- `merchant_id`
- `amount`
- `ville_achat`
- `transaction_date`

Colonnes optionnelles supportées :
- `merchant_name`
- `merchant_category`
- `residence_city`
- `channel`
- `currency`

Alias acceptés côté backend :
- `id_transaction` pour `transaction_id`
- `id_client` pour `client_id`
- `id_marchand` ou `marchand_id` pour `merchant_id`
- `montant` pour `amount`
- `date_transaction` pour `transaction_date`
- `canal` pour `channel`
- `devise` pour `currency`

Exemple de fichier disponible :
- [frontend/public/demo-transactions.csv](/home/xeon/Projects/SID/frontend/public/demo-transactions.csv)

### 2. Génération rapide de données

Usage recommandé quand on veut lancer une démo instantanée sans dépendre d'un fichier externe.

Ce mode génère un lot réaliste de transactions avec :
- transactions normales ;
- montants élevés ;
- cas blacklistés ;
- horaires inhabituels ;
- rafales de transactions suspectes.

Le backend normalise le volume demandé avec un maximum de `100` transactions par appel.

## Architecture technique

### Frontend

Stack :
- React `19`
- TypeScript
- Vite
- Tailwind CSS
- daisyUI
- Axios

Rôle :
- afficher les KPI, alertes, clients à risque et marchands suspects ;
- déclencher les imports CSV ;
- déclencher la génération rapide ;
- rafraîchir le dashboard via l'API.

Fichier principal :
- [frontend/src/App.tsx](/home/xeon/Projects/SID/frontend/src/App.tsx)

Client API :
- [frontend/src/api.ts](/home/xeon/Projects/SID/frontend/src/api.ts)

### Backend

Stack :
- Go `1.26`
- Gin
- pgx / `database/sql`

Rôle :
- exposer les endpoints HTTP ;
- valider les entrées ;
- parser les CSV ;
- insérer les données de staging ;
- déclencher le traitement ETL SQL ;
- relire les vues analytiques.

Point d'entrée :
- [backend/cmd/api/main.go](/home/xeon/Projects/SID/backend/cmd/api/main.go)

### Base de données

PostgreSQL `16-alpine` est lancé via Docker Compose.

Scripts exécutés à l'initialisation :
- [scriptSQL/01_create_warehouse_star_schema.sql](/home/xeon/Projects/SID/scriptSQL/01_create_warehouse_star_schema.sql)
- [scriptSQL/02_seed_demo_data.sql](/home/xeon/Projects/SID/scriptSQL/02_seed_demo_data.sql)
- [scriptSQL/03_process_staging_transactions.sql](/home/xeon/Projects/SID/scriptSQL/03_process_staging_transactions.sql)

## Installation et lancement

### Prérequis

Option recommandée :
- Docker
- Docker Compose

Option locale :
- Go `1.26+`
- Node `20+`
- pnpm
- PostgreSQL `16+`

### Lancement recommandé avec Docker

1. Copier la configuration :

```bash
cp .env.example .env
```

2. Construire et démarrer :

```bash
docker compose up --build -d
```

3. Ouvrir :
- frontend : `http://localhost:3000`
- backend : `http://localhost:8081/api/health`

4. Arrêter la stack :

```bash
docker compose down
```

Si vous voulez aussi supprimer le volume PostgreSQL :

```bash
docker compose down -v
```

Pour repartir d'une base propre avec réinitialisation complète des données :

```bash
docker compose down -v
docker compose up --build -d
```

### Lancement local sans Docker

1. Démarrer PostgreSQL et créer une base avec les variables de `.env.example`.
2. Exécuter les scripts SQL dans l'ordre :
   `01_create_warehouse_star_schema.sql`, `02_seed_demo_data.sql`, `03_process_staging_transactions.sql`
3. Lancer le backend :

```bash
cd backend
go run ./cmd/api
```

4. Lancer le frontend :

```bash
cd frontend
pnpm install
pnpm dev
```

Le frontend attend par défaut l'API sur :
- `http://localhost:8081/api`

## Variables d'environnement

Fichier exemple :
- [.env.example](/home/xeon/Projects/SID/.env.example)

Variables utilisées :

| Variable | Description | Valeur par défaut |
|---|---|---|
| `DB_HOST` | Hôte PostgreSQL | `db` via Docker, `localhost` côté backend si non défini |
| `DB_PORT` | Port PostgreSQL | `5432` |
| `DB_NAME` | Nom de la base | `sid_demo` |
| `DB_USER` | Utilisateur PostgreSQL | `sid_user` |
| `DB_PASSWORD` | Mot de passe PostgreSQL | `sid_password` |
| `PORT` | Port interne du backend | `8080` |
| `VITE_API_BASE_URL` | Base URL API frontend | `/api` en Docker, fallback `http://localhost:8081/api` |

## API exposée

Le projet n'utilise pas d'API tierce externe. Les API utilisées sont les endpoints HTTP du backend, consommés par le frontend.

Base URL :
- en Docker depuis le navigateur : `/api`
- depuis l'hôte : `http://localhost:8081/api`

### Santé

#### `GET /api/health`

Vérifie que l'API répond.

Réponse :

```json
{
  "status": "ok"
}
```

### Dashboard

#### `GET /api/dashboard/summary`

Retourne les KPI de synthèse :
- nombre total de transactions
- nombre de fraudes
- montant fraudé
- score de risque moyen
- nombre d'alertes urgentes

#### `GET /api/alerts/urgent?limit=8`

Retourne les alertes prioritaires issues de `v_alertes_urgentes`.

#### `GET /api/kpis/monthly`

Retourne les KPI mensuels issus de `v_kpi_mensuel`.

#### `GET /api/transactions?limit=12`

Retourne les transactions enrichies issues de `v_transactions_enrichies`.

#### `GET /api/clients/risky?limit=6`

Retourne les clients à risque issus de `v_top_clients_risque`.

#### `GET /api/merchants/suspicious?limit=6`

Retourne les marchands suspects issus de `v_top_marchands_suspects`.

### Pipeline

#### `POST /api/import/transactions`

Importe un CSV via `multipart/form-data`.

Champ attendu :
- `file`

Réponse type :

```json
{
  "message": "Import termine",
  "rows_imported": 4,
  "rows_processed": 4,
  "new_alerts": 2
}
```

#### `POST /api/demo/generate-transactions`

Génère un lot de transactions de démonstration.

Body JSON :

```json
{
  "count": 12
}
```

Réponse type :

```json
{
  "message": "Transactions de demo generees",
  "rows_generated": 12,
  "rows_processed": 12,
  "new_alerts": 5
}
```

## Exemples d'utilisation API

### Import CSV avec `curl`

```bash
curl -X POST http://localhost:8081/api/import/transactions \
  -F "file=@frontend/public/demo-transactions.csv"
```

### Génération rapide avec `curl`

```bash
curl -X POST http://localhost:8081/api/demo/generate-transactions \
  -H "Content-Type: application/json" \
  -d '{"count": 25}'
```

### Lecture des KPI

```bash
curl http://localhost:8081/api/dashboard/summary
curl http://localhost:8081/api/alerts/urgent?limit=5
curl http://localhost:8081/api/kpis/monthly
```

## Structure du dépôt

```text
.
├── backend/
│   ├── cmd/api
│   └── internal/
├── frontend/
│   ├── public/
│   └── src/
├── scriptSQL/
├── docker-compose.yml
└── .env.example
```

## Commandes utiles

### Backend

```bash
cd backend
go test ./...
go build ./...
```

### Frontend

```bash
cd frontend
pnpm install
pnpm lint
pnpm build
```

### Docker

```bash
docker compose ps
docker compose logs -f backend
docker compose logs -f frontend
docker compose logs -f db
```

## Tests et validation

Le projet contient :
- des tests Go ciblés sur le parseur CSV et la génération de transactions ;
- un build frontend Vite ;
- une stack complète exécutable via Docker Compose.

## Limites actuelles

- le frontend est une interface de démonstration, pas un back-office de production ;
- le scoring repose sur des règles déterministes SQL, pas sur un modèle ML ;
- le pipeline traite actuellement les transactions CSV, même si le schéma prépare aussi d'autres sources de staging ;
- l'authentification et la gestion fine des rôles ne sont pas implémentées.

## Fichiers importants

- [docker-compose.yml](/home/xeon/Projects/SID/docker-compose.yml)
- [backend/cmd/api/main.go](/home/xeon/Projects/SID/backend/cmd/api/main.go)
- [backend/internal/services/ingestion_service.go](/home/xeon/Projects/SID/backend/internal/services/ingestion_service.go)
- [backend/internal/repositories/warehouse_repository.go](/home/xeon/Projects/SID/backend/internal/repositories/warehouse_repository.go)
- [frontend/src/App.tsx](/home/xeon/Projects/SID/frontend/src/App.tsx)
- [frontend/src/api.ts](/home/xeon/Projects/SID/frontend/src/api.ts)
- [scriptSQL/01_create_warehouse_star_schema.sql](/home/xeon/Projects/SID/scriptSQL/01_create_warehouse_star_schema.sql)
- [scriptSQL/03_process_staging_transactions.sql](/home/xeon/Projects/SID/scriptSQL/03_process_staging_transactions.sql)
