# Self-host de Backline

Backline se déploie en une commande avec Docker : la stack Supabase self-hosted
(Postgres, Auth, REST, Realtime, Storage, gateway Kong) + l'app web Next.js.

## Prérequis

- Docker + Docker Compose (v2)
- OpenSSL (pour générer les clés JWT)

## Installation

```bash
# 1. Variables d'environnement
cp .env.example .env
$EDITOR .env                       # changer POSTGRES_PASSWORD
./scripts/generate-keys.sh >> .env # génère JWT_SECRET, ANON_KEY, SERVICE_ROLE_KEY

# 2. Lancer la stack
docker compose up -d

# 3. Ouvrir l'app
#    web : http://localhost:3000   API : http://localhost:8000
```

Le schéma applicatif (`supabase/schema.sql`) est appliqué automatiquement au
premier démarrage de la base (monté dans `/docker-entrypoint-initdb.d`).

## Studio (interface admin Supabase, optionnel)

```bash
docker compose --profile studio up -d
# http://localhost:3001
```

## Services exposés

| Service | Port | Rôle |
|---|---|---|
| app (Next.js) | 3000 | interface web |
| kong | 8000 | API publique (REST/Auth/Storage/Realtime) |
| studio | 3001 (profil `studio`) | admin Supabase |
| db | 5432 | Postgres (exposé pour les backups `pg_dump`) |

## Backups

```bash
docker exec backline-db pg_dump -U postgres postgres > backup-$(date +%F).sql
```

## Mise à jour

```bash
git pull
docker compose pull
docker compose up -d --build
```

## Notes

- Les images Supabase sont épinglées dans `docker-compose.yml` ; pour les
  dernières versions stables, voir
  `github.com/supabase/supabase/tree/master/docker`.
- En production, terminaison TLS devant Kong (8000/8443), `SITE_URL` et
  `API_EXTERNAL_URL` sur le domaine public, SMTP configuré pour les emails
  d'auth.
- La clause de vidange des groupes inactifs (cloud) s'appuie sur `pg_cron`,
  préchargé dans le service `db`.
