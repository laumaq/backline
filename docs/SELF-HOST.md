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
./scripts/generate-keys.sh >> .env # génère JWT_SECRET, ANON_KEY, SERVICE_ROLE_KEY (HS256)
# copier aussi ANON_KEY dans NEXT_PUBLIC_SUPABASE_ANON_KEY

# 2. Lancer la stack
docker compose up -d
# Si le port 3000 est déjà pris (ex. `next dev` local) :
APP_PORT=3080 docker compose up -d

# 3. Ouvrir l'app
#    web : http://localhost:3000 (ou APP_PORT)   API : http://localhost:8000
```

Le schéma est appliqué automatiquement au premier démarrage de la base, dans
l'ordre : init interne de l'image Postgres → `supabase/init/zz-00-init.sh`
(rôles applicatifs + stubs auth/storage + pg_cron) → `supabase/base.sql`
(tables de base) → `supabase/schema.sql` (schéma complémentaire) →
`supabase/init/zz-03-grants.sql` → `supabase/tenants.sql` (multi-tenant) →
`supabase/vidange.sql` → `supabase/auth_hook.sql` → `supabase/community.sql`
(finances + forum communautaire) → `supabase/quotas.sql` (quotas de stockage,
appliqués aussi par trigger en base). Les fichiers montés doivent être lisibles
par tous (`chmod 644`) sinon les conteneurs (user différent) ne les voient pas.

Testé de bout en bout (déc. 2026) : app web 200, auth (signup + health),
REST (select/insert), storage (buckets + upload + URL signée), realtime up.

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

## Stockage : disque du VPS ou objet S3 (Scaleway)

Par défaut, les fichiers audio/partitions restent sur le disque du VPS
(`STORAGE_BACKEND: file`, volume Docker `storage-data`). Si le disque local
manque de place, on branche le service `storage` sur un stockage objet
S3-compatible européen, par exemple **Scaleway Object Storage**
(région `fr-par`, ~0,01 €/Go/mois, pas de frais de sortie depuis Scaleway).

### Procédure (validée en local avec un S3-compatible Docker)

1. **Côté Scaleway** : console → Object Storage → créer un bucket `backline`
   (privé) → créer une clé API dédiée (Access Key + Secret Key).
2. **Côté serveur** : override Compose (ne touche pas au fichier de base) :

```yaml
# docker-compose.s3.yml
services:
  storage:
    environment:
      STORAGE_BACKEND: s3
      GLOBAL_S3_BUCKET: backline
      GLOBAL_S3_ENDPOINT: https://s3.fr-par.scw.cloud
      GLOBAL_S3_FORCE_PATH_STYLE: "true"   # obligatoire chez Scaleway/MinIO
      AWS_ACCESS_KEY_ID: ${S3_ACCESS_KEY:?}
      AWS_SECRET_ACCESS_KEY: ${S3_SECRET_KEY:?}
      REGION: fr-par
    volumes: []                            # le volume local n'est plus utilisé
```

```bash
echo "S3_ACCESS_KEY=..." >> .env; echo "S3_SECRET_KEY=..." >> .env
docker compose -f docker-compose.yml -f docker-compose.s3.yml up -d storage
```

3. **Vérifier** : upload d'un morceau via l'app (passe par
   `/api/upload/signed`), puis lister le bucket :

```bash
aws --endpoint-url https://s3.fr-par.scw.cloud s3 ls s3://backline --recursive
# -> stub/tracks/<morceau>/<uuid>-<fichier>
```

Validé en local : avec un serveur S3-compatible (SeaweedFS en Docker),
`STORAGE_BACKEND=s3` + `GLOBAL_S3_FORCE_PATH_STYLE=true`, l'upload signé
(PUT 200) dépose bien l'objet dans le bucket, et la lecture par URL signée
reste identique (le backend est transparent pour l'API).

### Points d'attention

- `GLOBAL_S3_FORCE_PATH_STYLE=true` est **obligatoire** avec Scaleway
  (adressement path-style `endpoint/bucket/obj`), sinon signature invalide.
- Ne mettez **jamais** les clés S3 dans le dépôt : uniquement dans `.env`.
- Les quotas d'upload (`docs/LEGAL.md`) continuent de s'appliquer : la
  barrière `/api/upload/signed` vérifie type/taille/quota avant signature,
  quel que soit le backend.
- Coût indicatif : un groupe Pro plein (20 Go) ≈ 0,20 €/mois de stockage.

## Coût indicatif d'un VPS loué

| Élément | Exemple | Prix |
|---|---|---|
| VPS (4 vCPU, 8 Go RAM, 80 Go SSD) | Hetzner CX32 / OVH VPS Comfort | ~7-10 €/mois |
| Stockage objet (si disque insuffisant) | Scaleway Object Storage | ~0,01 €/Go/mois |
| Nom de domaine | .fr/.app | ~10 €/an |
| **Total** | | **~8-11 €/mois** |

À comparer à Supabase Cloud (25 $/mois dès le plan Pro) : le self-host sur
VPS revient moins cher dès quelques groupes payants, et toutes les données
restent sous ton contrôle (les quotas de `docs/LEGAL.md` s'appliquent aussi).
