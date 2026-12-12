#!/bin/sh
# Build the isolated lab inputs from the RUNNING production CrowdSec container, read-only.
# Copies rule files only (parsers, scenarios, hub, patterns, data lists). Does not copy the database,
# credentials or bouncer keys. Everything runs later with --network none against throwaway copies.
set -eu
LAB=$(cd "$(dirname "$0")" && pwd); cd "$LAB"
IMG=crowdsecurity/crowdsec:rollback-v1.7.6
mkdir -p etc data
for d in hub parsers scenarios collections postoverflows patterns; do docker cp crowdsec:/etc/crowdsec/$d etc/; done
for f in config.yaml simulation.yaml console.yaml profiles.yaml; do docker cp crowdsec:/etc/crowdsec/$f etc/$f; done
docker exec crowdsec sh -c 'cd /var/lib/crowdsec/data && ls | grep -v "^crowdsec.db"' | while read -r f; do docker cp "crowdsec:/var/lib/crowdsec/data/$f" data/; done
# lab-only: fake local credentials, no Central API
printf 'url: http://127.0.0.1:8080\nlogin: lab\npassword: lab-not-a-secret-1\n' > etc/local_api_credentials.yaml
sed -i '/online_client:/,/credentials_path: \/etc\/crowdsec\/\/online_api_credentials.yaml/d' etc/config.yaml
for f in cloudflare_ips cloudflare_ip6s; do docker run --rm --entrypoint cat $IMG /staging/var/lib/crowdsec/data/$f.txt; echo; done > cf-nets.txt
# lab-only variant of the proposed never-ban list: adds a documentation address standing in for the owner/Dell
sed -e 's/^  # ip:.*/  ip:/' -e 's/^  #   - "<the Dell.*/    - "203.0.113.10"/' ../http-never-ban.yaml | grep -v '^  #   - "<uptime' > lab-never-ban.parser.yaml
python3 -I mksyn.py after syn-after.log; python3 -I mksyn.py before syn-before.log; python3 -I mkssh.py syn-ssh.log
echo ready
