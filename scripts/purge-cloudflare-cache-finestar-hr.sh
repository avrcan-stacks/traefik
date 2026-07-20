#!/bin/sh
set -eu

ENV_FILE="/opt/stacks/traefik/.env"

if [ ! -f "$ENV_FILE" ]; then
  echo "Missing env file: $ENV_FILE" >&2
  exit 1
fi

set -a
. "$ENV_FILE"
set +a

if [ -z "${CF_DNS_API_TOKEN:-}" ]; then
  echo "CF_DNS_API_TOKEN is not set in $ENV_FILE" >&2
  exit 1
fi

if [ -z "${CF_PURGE_CACHE_URL_FINESTAR_HR:-}" ]; then
  echo "CF_PURGE_CACHE_URL_FINESTAR_HR is not set in $ENV_FILE" >&2
  exit 1
fi

if [ "$#" -eq 0 ]; then
  payload='{"purge_everything":true}'
else
  files_json=""
  for url in "$@"; do
    if [ -n "$files_json" ]; then
      files_json="$files_json,"
    fi
    files_json="$files_json\"$url\""
  done
  payload="{\"files\":[${files_json}]}"
fi

curl --silent --show-error --fail \
  -X POST "$CF_PURGE_CACHE_URL_FINESTAR_HR" \
  -H "Authorization: Bearer $CF_DNS_API_TOKEN" \
  -H "Content-Type: application/json" \
  --data "$payload"

printf '\n'
