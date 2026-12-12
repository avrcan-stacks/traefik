#!/bin/sh
# usage: explain.sh <logfile-in-lab-dir> [extra cscli args]   (isolated: no network, throwaway config copy, LAPI-only crowdsec)
LAB=$(cd "$(dirname "$0")" && pwd)
f=$1; shift
[ -s "$LAB/$f" ] || { echo "missing input $LAB/$f (run prepare.sh)" >&2; exit 1; }
W=$(mktemp -d -p $LAB run.XXXX); cp -a $LAB/etc $W/etc; cp -a $LAB/data $W/data
docker run --rm --network none -v $W/etc:/etc/crowdsec -v $W/data:/var/lib/crowdsec/data -v $LAB:/lab:ro --entrypoint sh crowdsecurity/crowdsec:rollback-v1.7.6 -c '
cscli machines add lab -p lab-not-a-secret-1 --force >/dev/null 2>&1
crowdsec -no-cs >/tmp/lapi.log 2>&1 &
i=0; while [ $i -lt 30 ]; do cscli lapi status >/dev/null 2>&1 && break; i=$((i+1)); sleep 1; done
f=$1; shift
cscli explain --file /lab/$f --type traefik "$@" 2>&1' sh "$f" "$@" | grep -v -E "level=(warning|info)"
rm -rf $W
