#!/bin/sh
LAB=$(cd "$(dirname "$0")" && pwd)
mkdir -p $LAB/acq $LAB/out-acq; W=$(mktemp -d -p $LAB run.XXXX); cp -a $LAB/etc $W/etc; cp -a $LAB/data $W/data
docker run --rm --network none -v $W/etc:/etc/crowdsec -v $W/data:/var/lib/crowdsec/data -v $LAB/acq:/acq -v $LAB/out-acq:/out --entrypoint sh crowdsecurity/crowdsec:rollback-v1.7.6 -c '
cscli machines add lab -p lab-not-a-secret-1 --force >/dev/null 2>&1
sed -i "/prometheus:/,\$d" /etc/crowdsec/config.yaml
crowdsec -no-cs >/tmp/lapi.log 2>&1 &
i=0; while [ $i -lt 30 ]; do cscli lapi status >/dev/null 2>&1 && break; i=$((i+1)); sleep 1; done
mkdir -p /etc/crowdsec/acquis.d; : > /acq/access.log
printf "filenames:\n  - /acq/access.log\nlabels:\n  type: traefik\n" > /etc/crowdsec/acquis.d/traefik.yaml
crowdsec -no-api >/out/agent.log 2>&1 &
APID=$!; sleep 6; echo "agent up: $(kill -0 $APID && echo yes)"
echo "== A: add acquisition for a file that does not exist yet, then SIGHUP"
printf "filenames:\n  - /acq/headscale-registration.log\nlabels:\n  type: traefik\n" > /etc/crowdsec/acquis.d/headscale-registration.yaml
kill -HUP $APID; sleep 8
echo "agent alive after reload: $(kill -0 $APID 2>/dev/null && echo yes || echo NO)"
echo "== B: create the empty file, SIGHUP, then append relay-format scan lines"
: > /acq/headscale-registration.log; kill -HUP $APID; sleep 8
echo "agent alive: $(kill -0 $APID 2>/dev/null && echo yes || echo NO)"
n=0; while [ $n -lt 40 ]; do
 printf "{\"ClientAddr\":\"198.51.100.60:0\",\"ClientHost\":\"198.51.100.60\",\"DownstreamStatus\":404,\"OriginStatus\":404,\"Duration\":0,\"RequestMethod\":\"GET\",\"RequestPath\":\"/backup$n.sql\",\"RequestProtocol\":\"HTTP/1.1\",\"RouterName\":\"headscale-qe-registration@file\",\"level\":\"info\",\"msg\":\"\",\"time\":\"%s\"}\n" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >> /acq/headscale-registration.log
 n=$((n+1)); done
sleep 12
echo "== alerts from the relay-format file:"; cscli alerts list -o raw 2>/dev/null | cut -d, -f2-4 | head -5
echo "== agent log (acquisition / reload lines)"; grep -i -E "headscale-registration|reload|no matching|not found|error|fatal" /out/agent.log | cut -c1-220 | head -14
'
rm -rf $W
