# Traefik stack — agent rules

## Environments

| Environment | Host | Compose |
|---|---|---|
| Production | `dedicated-hel1:/opt/stacks/traefik` | `docker-compose.yml` (Traefik + Tailscale, external `proxy`) |
| Local (Docker Desktop / WSL) | `/opt/stacks/traefik` | `docker-compose.yml` + `docker-compose.local.yml` (Traefik only; local `proxy` network) |

## Shared rules

- Use Docker container named `traefik`.
- Prefer safe, repeatable steps: verify → apply → verify.
- Log commands you run and paste key outputs.
- **Never commit secrets:** `.env`, `secrets/cloudflare/*.api-token`, `dynamic/*.crt` / `*.key`, `letsencrypt/`, `tailscale-state/` stay out of git. Track `.env.example` (keys only).
- Sync config via git (`git pull` / `git push`). Copy secrets with:
  `scp dedicated-hel1:/opt/stacks/traefik/.env /opt/stacks/traefik/.env`

## Production (`dedicated-hel1`)

```bash
cd /opt/stacks/traefik
docker compose up -d
```

- Network: external Docker network `proxy`.
- Volumes: `letsencrypt/`, `dynamic/`, `logs/`, `tailscale-state/`.
- Do **not** restart/recreate production `traefik` / `tailscale-traefik` unless explicitly instructed.
- Do not touch production ACME state (`letsencrypt/acme.json`) or Tailnet certs unless instructed.

## Local (WSL / Docker Desktop)

```bash
cd /opt/stacks/traefik
docker compose -f docker-compose.yml -f docker-compose.local.yml up -d
```

- Override disables Tailscale and binds `127.0.0.1:80`, `127.0.0.1:443`, `127.0.0.1:8080`.
- Creates a local Docker network named `proxy` (same name as prod, **not** `external: true`) so other local stacks can join.
- Local ACME / routers start empty — do **not** restore prod `acme.json` or Tailnet certs.

## Out of scope (for now)

- Syncing Tailnet wildcard certs (`wildcard.tailnet.{crt,key}`)
- Restoring production `letsencrypt/acme.json`
- Bringing Crowdsec (or other prod middleware backends) locally

## Cloudflare credentials: where they are (production)

Use these paths directly; do **not** search the filesystem for credentials again. This file is in a public repository: write paths and variable names here, never values.

| File | Variable | Scope |
|---|---|---|
| `/opt/stacks/traefik/.env` | `CF_DNS_API_TOKEN` | **Default for DNS work here**, including `qubitendpoint.com`. Also used by ACME. All zones |
| `secrets/cloudflare/cloudflare_certbot_allzones.api-token` | whole file | Source of the token above |
| `/opt/stacks/mozart/.secret/.env` | `CF_API_TOKEN` | `sibenik1983.hr` only |
| `/opt/stacks/costaproject/.env` | `CLOUDFLARE_API_TOKEN` | `costaproject.es` only |

- As of 2026-12-12 every `secrets/cloudflare/*.api-token` file holds the same all-zones token, whatever its name or the README says.
- The same token is also in `/opt/stacks/.cloudflare`, `/opt/stacks/.cloudflare-qubitsecured` (`CLOUDFLARE_API_TOKEN`), `dalekopro/.env`, `qubit/user/.env` (`CLOUDFLARE_API_TOKEN`) and `stay.hr/.env` (`CF_DNS_API_TOKEN`), all under `/opt/stacks/`.
- Read a token from its file into the script. Never print it or pass it as a command-line argument.
- Change DNS only when the owner asks for that change. Check for an existing record first.

## Cloudflare token rotation (production)

Canonical token file and sync scripts live under `secrets/cloudflare/` (prod host only):

- Details: `secrets/cloudflare/README.md`
- Propagate: `./scripts/sync-all-cloudflare-tokens.sh` (or `./scripts/sync-cf-dns-token.sh` for Traefik `.env` only)

Never commit token files. Revoke old tokens in the Cloudflare dashboard after a successful rotation.
