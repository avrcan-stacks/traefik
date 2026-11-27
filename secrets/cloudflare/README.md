## Cloudflare API token secrets (per-domain)

This folder stores **one Cloudflare API token per domain**.

### Cloudflare token admin (create other tokens)

- **Token file**: `cloudflare_token_admin_create_tokens.api-token`
- **Purpose**: Cloudflare API token used **only** for creating/scoping other API tokens we need (do not use it for day-to-day DNS changes).

### Cloudflare global token (all zones)

- **Token file**: `cloudflare_global_allzones.api-token`
- **Purpose**: High-privilege credential intended for emergencies/bootstrap only (eg. issuing/expanding certs across many zones). Prefer per-zone least-privilege tokens for normal DNS operations.
- **Note**: This must be a Cloudflare **API Token** usable with `Authorization: Bearer ...` (often starts with `cfut_`). If it is an **API key** (often starts with `cfk_`), it will not work with Bearer auth.

### Cloudflare certbot token (all zones)

- **Token file**: `cloudflare_certbot_allzones.api-token`
- **Purpose**: Multi-zone **API Token** for Let’s Encrypt DNS-01 (Traefik `lecf` / `cloudflare` resolver, certbot, DNS upsert skripte).
- **Traefik / svi stackovi**: nakon rotacije tokena u ovoj datoteci pokreni `scripts/sync-all-cloudflare-tokens.sh` pa recreate servise koji koriste Cloudflare API.
- **Permissions (DNS/ACME)**: Zone → DNS → Edit + Zone → Zone → Read na **All zones**.
- **Turnstile (racunai app login)**: dodatno **Account → Turnstile → Edit** na isti certbot token. Zatim u ERP repou: `/opt/stacks/finestar/erp/scripts/cloudflare_turnstile_provision.sh`.
- **Crowdsec bouncer** (`.cloudflare`, `.cloudflare-qubitsecured`): isti token **mora dodatno** imati Account → Filter Lists → Edit, Account → Firewall Access Rules → Edit, Zone → Firewall Services → Edit. Inače `crowdsec-cloudflare-bouncer` pada s `Authentication error (10000)`. Nakon proširenja dozvola u Cloudflare dashboardu: `SYNC_CROWDSEC=1 ./scripts/sync-all-cloudflare-tokens.sh` i recreate bouncera.

### sibenik1983.hr

- **Token file**: `sibenik1983.hr.api-token`
- **Purpose**: Cloudflare API token **exclusively for** the zone `sibenik1983.hr`
- **Used for**: Traefik ACME DNS-01 (Cloudflare), and scripted DNS management for that zone.

### barakags.hr

- **Token file**: `barakags.hr.api-token`
- **Purpose**: Cloudflare API token **exclusively for** the zone `barakags.hr`
- **Used for**: Scripted DNS management for that zone (and optional per-zone tooling). Mail SAN certificates for multi-zone setups still use `cloudflare_certbot_allzones.api-token` from the mailserver `.env`.

### stay.hr

- **Token file**: `stay.hr.api-token`
- **Purpose**: DNS management for zone `stay.hr` (currently a copy of the multi-zone certbot token until a zone-scoped token is issued).
- **Used for**: Mail DNS (`mail.stay.hr`, MX, SPF, DMARC, DKIM TXT) and stay.hr stack scripts.

### omnimsg.io

- **Zone**: active (`darl` / `elinore.ns.cloudflare.com`); no dedicated per-zone token yet.
- **DNS API / ACME**: use `cloudflare_certbot_allzones.api-token` (Traefik `lecf`).
- **Public API host**: `api.omnimsg.io` → `dedicated-hel1` (`65.108.196.92` / `2a01:4f9:1a:9840::2`), proxied.

### Notes

- Keep token files mode `600` (root-readable only).
- Prefer scoping each token to a single zone with the minimum permissions needed (usually Zone:Read + DNS:Edit).
