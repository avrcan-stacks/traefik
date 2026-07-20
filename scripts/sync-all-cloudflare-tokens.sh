#!/usr/bin/env bash
# Zamijeni sve Cloudflare API tokene u stackovima valjanim all-zones tokenom.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STACKS_ROOT="$(cd "${ROOT}/.." && pwd)"
TOKEN_FILE="${ROOT}/secrets/cloudflare/cloudflare_certbot_allzones.api-token"

if [[ ! -f "${TOKEN_FILE}" ]]; then
  echo "Missing ${TOKEN_FILE}" >&2
  exit 1
fi

TOKEN="$(tr -d '[:space:]' < "${TOKEN_FILE}")"
if [[ -z "${TOKEN}" ]]; then
  echo "Token file is empty" >&2
  exit 1
fi

verify_resp=$(curl -sS "https://api.cloudflare.com/client/v4/user/tokens/verify" \
  -H "Authorization: Bearer ${TOKEN}")
if ! echo "${verify_resp}" | rg -q '"success"\s*:\s*true'; then
  echo "Token verify failed" >&2
  echo "${verify_resp}" >&2
  exit 1
fi
echo "Source token verify OK (cloudflare_certbot_allzones)"

VAR_NAMES=(
  CLOUDFLARE_API_TOKEN
  CF_DNS_API_TOKEN
  CF_API_TOKEN
  CLOUDFLARE_DNS_API_TOKEN
  CLOUDFLARE_APP_DNS_API_TOKEN
  DALEKOPRO_CLOUDFLARE_DNS_API_TOKEN
  DALEKOPRO_CLOUDFLARE_APP_DNS_API_TOKEN
  UZORITA_CLOUDFLARE_DNS_API_TOKEN
  UZORITA_CLOUDFLARE_APP_DNS_API_TOKEN
  VITALGROUPSA_CLOUDFLARE_DNS_API_TOKEN
  VITALGROUPSA_CLOUDFLARE_APP_DNS_API_TOKEN
)

replace_in_file() {
  local f="$1"
  local changed=0
  for var in "${VAR_NAMES[@]}"; do
    if rg -q "^${var}=" "${f}" 2>/dev/null; then
      sed -i "s|^${var}=.*|${var}=${TOKEN}|" "${f}"
      changed=1
    fi
  done
  if [[ "${changed}" -eq 1 ]]; then
    echo "  updated: ${f}"
  fi
}

echo "=== .env datoteke (DNS / ACME / skripte) ==="
for f in \
  "${ROOT}/.env" \
  "${STACKS_ROOT}/dalekopro/.env" \
  "${STACKS_ROOT}/mozart/.env" \
  "${STACKS_ROOT}/mailserver/.env" \
  "${STACKS_ROOT}/kuma/.env" \
  "${STACKS_ROOT}/qubit/user/.env"
do
  if [[ -f "${f}" ]]; then
    replace_in_file "${f}"
  fi
done

# Crowdsec edge bouncer treba Account Filter Lists + Firewall (ne samo DNS).
if [[ "${SYNC_CROWDSEC:-0}" == "1" ]]; then
  echo "=== Crowdsec (.cloudflare*) ==="
  for f in \
    "${STACKS_ROOT}/.cloudflare" \
    "${STACKS_ROOT}/.cloudflare-qubitsecured"
  do
    if [[ -f "${f}" ]]; then
      replace_in_file "${f}"
    fi
  done
else
  echo "=== Crowdsec: preskočeno (token mora imati Account Filter Lists + Firewall Edit; vidi secrets/cloudflare/README.md) ==="
fi

echo "=== secrets/cloudflare/*.api-token ==="
for f in "${ROOT}/secrets/cloudflare/"*.api-token; do
  [[ -f "${f}" ]] || continue
  printf '%s' "${TOKEN}" > "${f}"
  chmod 600 "${f}"
  echo "  wrote: $(basename "${f}")"
done

echo "Done. Preporuka: recreate traefik, crowdsec-cloudflare-bouncer, mailserver (ako koriste ugrađene tokene)."
