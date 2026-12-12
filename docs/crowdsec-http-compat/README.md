# CrowdSec HTTP monitoring compatibility (traefik#2, QE-PORTAL-06 dependency)

Status: **preparation PASS, production HOLD.** Nothing in this directory is applied. It is a local branch,
not pushed. Production Traefik, CrowdSec, bouncers, allowlists, routing and logs were only read.

Written for: the stack owner and the operators of the Traefik and CrowdSec stacks.

## 1. Finding, independently verified

Traefik keeps six access-log fields. CrowdSec's `crowdsecurity/traefik-logs` parser takes the source address from
`ClientHost` and the status from `DownstreamStatus`. Without them the line still counts as "parsed", but the event has
no `source_ip` and no `http_status`, so no HTTP scenario can attribute anything and none can ban.

| # | Evidence (read-only production, or isolated lab) | Result |
|---|---|---|
| E1 | Production access-log keys, last lines (names only) | `ClientAddr Duration OriginStatus RequestMethod RequestPath RouterName` + level/msg/time. No `ClientHost`, no `DownstreamStatus` |
| E2 | Production CrowdSec (read-only): every scenario uses `source_ip`, 14 use `http_status`; acquisition 99.3k read / 99.3k parsed / 17 unparsed; scenario metrics; alert list | HTTP scenarios have overflowed (`http-sensitive-files` 963×, `http-crawl-non_statics` 51×) yet the alerts and decisions are SSH only (QE-PORTAL-05 counted 826, all SSH): the overflows carry no address, so no decision exists |
| E3 | Same real parser (CrowdSec 1.7.6 image, `cscli explain`), identical request with today's fields vs with the two fields | today: no `source_ip`, no `http_status`. With: `source_ip` and `http_status` set |
| E4 | Same synthetic traffic (4 scanners, 1 normal user, 1 expired-token burst) replayed through the real scenarios and profiles | today's fields: **0** alerts. With the fields: attacker detected |

## 2. Proposed change (minimal)

`docker-compose.yml`, two flags (rendered `docker compose config` differs from `main` by exactly these two lines):

```diff
       - --accesslog.fields.names.ClientAddr=keep
+      - --accesslog.fields.names.ClientHost=keep
+      - --accesslog.fields.names.DownstreamStatus=keep
       - --accesslog.fields.names.RouterName=keep
```

**Deviation from the earlier proposal** (`qubitendpoint/portal` `docs/oidc/traefik-accesslog-crowdsec-fix.md`), which also
listed `RequestProtocol=keep`. Tested on the real parser: `ClientHost` alone gives `source_ip`; with `DownstreamStatus`
also `http_status`; `RequestProtocol` only fills `http_version`, which **no installed scenario or parser reads**. Dropped
as unneeded. Adding it later is harmless (about +30 B per line).

Preserved, and re-tested on real Traefik 3.8.0: `queryparameters.defaultmode=drop` (20bb480), `headers.defaultmode=drop`,
`defaultmode=drop`, `RequestPath`, the Keycloak edge attachment (3351d64, untouched). Query, header and cookie markers:
0 of 3 present in the new log. This change adds exactly one personal datum, the client IP (see section 6).

`ClientHost` is not spoofable by the client (real Traefik): a spoofed `X-Forwarded-For` from an untrusted source is
ignored (`ClientHost` = socket address). From a trusted proxy (the Cloudflare ranges) the header arrives as
`<client-supplied>, <real>`; the parser takes the **last** element, which is the address the trusted proxy appended.

## 3. CrowdSec-side proposals (files in this directory, not installed)

| File | Install path | Purpose |
|---|---|---|
| `http-never-ban.yaml` | `/etc/crowdsec/parsers/s02-enrich/http-never-ban.yaml` | whitelists the tailnet ranges (`100.64.0.0/10`, `fd7a:115c:a1e0::/48`); owner-supplied addresses (the Dell, monitoring) go in the commented `ip:` list. Private ranges are already whitelisted by `crowdsecurity/whitelists`; CGNAT is **not**. Existing `local/admin-whitelist` is unchanged |
| `acquis.d-headscale-registration.yaml` | `/etc/crowdsec/acquis.d/headscale-registration.yaml` | QE-PORTAL-06 step 4: reads the registration relay's redacted log. A separate additive file instead of replacing `traefik.yaml`; rollback is deleting one file |

## 4. Expected change in enforcement behavior

| Area | Today | After |
|---|---|---|
| HTTP scenarios (8 fired in replay) | evaluate, never ban | ban the source for 4h (default profile) |
| Estimated rate | 0 HTTP bans | **~170-230 HTTP ban decisions/day, upper bound** (replay of 2 days / 150k production lines: 332-456 alerts, 186-203 sources; one Cloudflare edge address stands in for many users, so this over-counts) |
| Routers behind the alerts | | public web sites (roamkit, finestar, snappymail, omnimsgio, tablio, pdf); Headscale 2-3, `crowdsec-portal` 6; Keycloak 0 |
| Traefik bouncer plugin (all `websecure`) | enforces SSH bans only | also 403s HTTP-banned clients, on **every** site behind this Traefik, for 4h |
| Firewall bouncer (INPUT, DOCKER-USER) | SSH bans | HTTP bans also DROP that IP on **every port, including SSH**, for direct connections |
| Cloudflare bouncers | none running (worker bouncer profile disabled) | unchanged |
| Private clients (about 30% of lines) | n/a | still whitelisted; 0 alerts in replay |
| Access log | 224 B/line | +23% (+52 B), about +4 MB/day |
| Existing log lines | n/a | not re-read: CrowdSec tails from the end of the file (lab: `offset 0, whence 2`), so no retroactive bans |

False-positive classes found: public sites that return many 404s to ordinary visitors or crawlers (`http-probing`,
`http-crawl-non_statics`); tailnet clients (CGNAT range, not whitelisted by default); the Dell if its public address is
not whitelisted; a Cloudflare edge address (suppressed by the existing CDN postoverflow in test; keep that list current).
An expired-token burst (14 × 401 in 7 s) did **not** trigger `http-generic-401-bf`.

## 5. Controlled rollout (every step needs explicit owner approval; none has been run)

Operators: CrowdSec stack (steps 1, 3-5), Traefik stack (step 2). Do not change anything else in the window.

| # | Action | Verify | Back out |
|---|---|---|---|
| 0 | Owner decisions, section 7 | n/a | n/a |
| 1 | CrowdSec: install `http-never-ban.yaml` (with the owner's addresses). **Put the HTTP scenarios in simulation mode first**: `cscli simulation enable <scenario>` for each HTTP/CVE scenario (loop in `lab/sim-test.sh`; **not** the SSH ones). Reload: `docker kill -s HUP crowdsec` | `cscli parsers list` shows `local/http-never-ban`; `cscli simulation status` lists HTTP only; CrowdSec still running, acquisition metrics unchanged | `cscli simulation disable ...`; delete the parser file; HUP |
| 2 | Traefik: apply the two-flag commit, `docker compose up -d traefik` (recreates Traefik only; `tailscale-traefik` untouched). One brief restart of every site | Traefik healthy; one benign request: log line has `ClientHost` and `DownstreamStatus`, no query marker; CrowdSec acquisition read/parsed rising, unparsed near 17; sites answer; Keycloak and Headscale health 200 | revert the two flags, recreate Traefik |
| 3 | Observe **24 h** in simulation: alerts are recorded, bouncers receive nothing (lab: 12 alerts, `simulated: true`, bouncer API `null`) | `cscli alerts list`: no owner/Dell/monitoring/tailnet/Cloudflare-edge address; rate near the estimate; per-router review; extend the never-ban list | n/a |
| 4 | Owner approves enforcement: `cscli simulation disable` for the HTTP scenarios, HUP | decisions appear; spot-check one synthetic ban; no decision inside Cloudflare or tailnet ranges | re-enable simulation (stops new bans); remove HTTP decisions, below |
| 5 | QE-PORTAL-06 step 4 only: after the relay creates (or an operator creates) `headscale-registration.log`, install the acquisition file, HUP | acquisition metrics show the file read and parsed | delete the file, HUP |

Tested rollback of issued bans (`lab/rb-test.sh`, asserts SSH decisions survive):
`for s in <http scenarios>; do cscli decisions delete -s $s; done`. Delete by scenario **name**, not by what the list
shows (CrowdSec keeps overlapping decisions per IP; deleting only the listed ones left one behind in the first test).
A single false positive: `cscli decisions delete -i <ip>`, add the address to `http-never-ban.yaml`, HUP.

Monitoring after step 4: new decisions per day against the estimate; any decision whose address is in a Cloudflare or
tailnet range (this would be an outage for that edge, treat as incident); Traefik and CrowdSec health; `unparsed` count.

## 6. Privacy and retention

`ClientHost` records the visitor's IP for Cloudflare-proxied requests (today the log holds only Cloudflare edge
addresses for them). It is the minimum CrowdSec needs and nothing else is added. `access.log` is 3.3 GB and has not been
rotated since 2026-11-19, so the retention period is currently unbounded. Existing lines are unchanged.

**Proposed retention: 30 days** for `access.log` (daily rotation, 30 rotated files, compressed), in force before step 2
so that no visitor IP is kept longer than 30 days. Rotation must not be introduced silently: it is part of the owner
approval, runs in the same window, and the first rotation is a verification step (Traefik keeps writing to the new file,
CrowdSec acquisition counters keep rising, no lines lost). The rotation mechanics (reopen on signal versus copy and
truncate) are **not tested** here and the choice is made by the Traefik operator in the window. The rotated files that
already exist (3.3 GB, pre-change, only edge addresses) are covered by the same 30-day rule once the owner approves it.

## 7. Trusted addresses (identified from evidence, none guessed, no existing exception widened)

`local/admin-whitelist` (two SSH admin addresses) and `crowdsecurity/whitelists` (private ranges) stay unchanged. They
already apply to HTTP events once `source_ip` exists. Read-only evidence, last 400k access-log lines (about 4.5 days),
counts only, no address values recorded:

| Source class | Evidence | Needed in `http-never-ban.yaml`? |
|---|---|---|
| Private ranges | 121k lines (about 30%) | No. Already whitelisted |
| Cloudflare edge | 264k lines; the existing CDN postoverflow handles them; ban of an edge is an incident | No. Not whitelisted; the visitor behind it is what is judged |
| Two SSH admin addresses | 0 lines in this window | No. Already whitelisted, unchanged |
| Tailnet `100.64.0.0/10`, `fd7a:115c:a1e0::/48` | 0 lines in this window; prefixes equal `config/config.yaml` of Headscale; not whitelisted by default | **Owner decision.** No evidence of need today. Listed because a ban of a tailnet address would cut the admin path. Narrower option: omit, and let the 24 h simulation show whether any appears |
| This server's own public addresses (2) | 29 direct lines, 16 on the Headscale router: the host calls its own public name | **Yes, required.** Take them from the host interfaces at install time (`ip -o addr show scope global`, non-private only); the owner confirms the list |
| The Dell's public egress address | The Headscale control host is **not** behind Cloudflare (DNS points at this server), so the Dell arrives as its own public address, and an HTTP ban would also block it on every port. Its value is **not in the repository or a log**: 69 distinct direct sources hit the Headscale router, so it cannot be told apart | **Yes, required. Owner supplies.** Read it from the Dell at the window (address changes if the link is dynamic) |
| Monitoring or uptime probes | No monitoring container is running here; external probes are unknown | **Owner supplies, or states there are none** |

Nothing is added for any address the owner does not confirm. An address never confirmed stays out, and the 24 h
simulation shows whether it would have been banned.

## 8. Consolidated owner approval (one decision, all outstanding items)

Posted on traefik#2. Proposed approach: **simulation first, 24 h observation, 30-day access-log retention.**

| # | Decision | Proposed answer |
|---|---|---|
| A1 | Two-flag Traefik change, merge PR #3 | Approve |
| A2 | Window, and who runs each step (CrowdSec operator: steps 1, 3-5; Traefik operator: step 2 and rotation) | Owner names |
| A3 | Rollout mode | Simulation first (step 1), 24 h observation (step 3), enforcement only after a separate approval (step 4) |
| A4 | Trusted addresses (section 7) | Owner supplies the Dell, monitoring (or none), confirms this server's two public addresses, decides tailnet range |
| A5 | Accept blast radius: an HTTP ban acts on every site behind Traefik and, for direct connections, every port including SSH | Accept |
| A6 | `access.log` retention | 30 days, rotation in the same window |
| A7 | QE-PORTAL-06 gate G3: relay-log acquisition file, additive, step 5 only after the relay log exists | Confirm |

Approval of A1-A7 authorises steps 0-3 only. Step 4 (enforcement) needs its own approval after the observation.

## 9. What was not tested

- The Traefik CrowdSec bouncer plugin and the firewall bouncer enforcing real decisions (lab bouncer API only).
- Cloudflare behavior; the lab stands in for it with a trusted-proxy address and the published edge ranges.
- Real client addresses: the false-positive estimate uses stand-ins and `OriginStatus` for `DownstreamStatus` (status 0
  treated two ways, 332 and 456 alerts). It bounds the count; it does not identify real people or hosts.
- Parser or scenario updates from the hub after this date.

## 10. Reproduce

`lab/prepare.sh` builds the inputs from the running CrowdSec container, read-only (rule files only; no database,
credentials or bouncer keys). Every test then runs with `--network none` on throwaway copies:
`replay.sh`, `explain.sh`, `sim-test.sh`, `rb-test.sh`, `acq-test.sh`; `traefik-fields.sh` runs real Traefik 3.8.0 in
an isolated network (`10.213.97.0/28`; the host needs an explicit `--subnet`). Live log contents are not stored here.
