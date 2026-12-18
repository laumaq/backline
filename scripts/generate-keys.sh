#!/usr/bin/env bash
# Génère JWT_SECRET + ANON_KEY + SERVICE_ROLE_KEY (HS256) pour le self-host
# de Backline. Sortie à copier dans .env :
#   ./scripts/generate-keys.sh >> .env
set -euo pipefail

SECRET=$(openssl rand -hex 32)
now=$(date +%s)
exp=$((now + 10 * 365 * 24 * 3600)) # validité 10 ans

b64url() {
  openssl enc -base64 -A | tr '+/' '-_' | tr -d '='
}

mk_jwt() { # $1 = rôle (anon | service_role)
  local header payload h p sig
  header='{"alg":"HS256","typ":"JWT"}'
  payload=$(printf '{"role":"%s","iss":"supabase","iat":%s,"exp":%s}' "$1" "$now" "$exp")
  h=$(printf '%s' "$header" | b64url)
  p=$(printf '%s' "$payload" | b64url)
  sig=$(printf '%s.%s' "$h" "$p" | openssl dgst -sha256 -hmac "$SECRET" -binary | b64url)
  echo "$h.$p.$sig"
}

echo "JWT_SECRET=$SECRET"
echo "ANON_KEY=$(mk_jwt anon)"
echo "SERVICE_ROLE_KEY=$(mk_jwt service_role)"
