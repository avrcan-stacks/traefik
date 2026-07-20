#!/usr/bin/env bash
# Kopira all-zones Cloudflare token u traefik/.env (CF_DNS_API_TOKEN) za ACME DNS-01.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOKEN_FILE="${ROOT}/secrets/cloudflare/cloudflare_certbot_allzones.api-token"
ENV_FILE="${ROOT}/.env"

if [[ ! -f "${TOKEN_FILE}" ]]; then
  echo "Missing ${TOKEN_FILE}" >&2
  exit 1
fi

TOKEN="$(tr -d '[:space:]' < "${TOKEN_FILE}")"
if [[ -z "${TOKEN}" ]]; then
  echo "Token file is empty: ${TOKEN_FILE}" >&2
  exit 1
fi

verify_resp=$(curl -sS "https://api.cloudflare.com/client/v4/user/tokens/verify" \
  -H "Authorization: Bearer ${TOKEN}")
if ! echo "${verify_resp}" | rg -q '"success"\s*:\s*true'; then
  echo "Token verify failed for ${TOKEN_FILE}" >&2
  echo "${verify_resp}" >&2
  exit 1
fi

if [[ -f "${ENV_FILE}" ]]; then
  if rg -q '^CF_DNS_API_TOKEN=' "${ENV_FILE}"; then
    sed -i "s|^CF_DNS_API_TOKEN=.*|CF_DNS_API_TOKEN=${TOKEN}|" "${ENV_FILE}"
  else
    printf '\nCF_DNS_API_TOKEN=%s\n' "${TOKEN}" >> "${ENV_FILE}"
  fi
else
  printf 'CF_DNS_API_TOKEN=%s\n' "${TOKEN}" > "${ENV_FILE}"
fi

echo "CF_DNS_API_TOKEN synced from cloudflare_certbot_allzones.api-token (verify OK)"
echo "Restart Traefik: cd ${ROOT} && docker compose up -d --force-recreate traefik"
