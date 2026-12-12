#!/bin/sh
# usage: replay.sh <replay-file> <outdir-name> [extra whitelist ip]   isolated, no network
LAB=$(cd "$(dirname "$0")" && pwd)
f=$1; o=$2
[ -s "$LAB/$f" ] || { echo "missing input $LAB/$f (run prepare.sh)" >&2; exit 1; }
W=$(mktemp -d -p $LAB run.XXXX); cp -a $LAB/etc $W/etc; cp -a $LAB/data $W/data; mkdir -p $LAB/$o
docker run --rm --network none -e EXTRA=${EXTRA:-} -v $W/etc:/etc/crowdsec -v $W/data:/var/lib/crowdsec/data -v $LAB:/lab:ro -v $LAB/$o:/out --entrypoint sh crowdsecurity/crowdsec:rollback-v1.7.6 -c '
cscli machines add lab -p lab-not-a-secret-1 --force >/dev/null 2>&1
crowdsec -no-cs >/tmp/lapi.log 2>&1 &
i=0; while [ $i -lt 30 ]; do cscli lapi status >/dev/null 2>&1 && break; i=$((i+1)); sleep 1; done
[ -n "$EXTRA" ] && cp /lab/$EXTRA /etc/crowdsec/parsers/s02-enrich/; crowdsec -no-api -dsn file:///lab/'"$f"' -type traefik >/out/agent.log 2>&1
sleep 2
cscli alerts list -l 0 -o json > /out/alerts.json 2>/dev/null
cscli decisions list -l 0 -o json > /out/decisions.json 2>/dev/null
cscli metrics show parsers -o json > /out/parsers.json 2>/dev/null
' >/dev/null 2>&1
rm -rf $W
ls -la $LAB/$o
