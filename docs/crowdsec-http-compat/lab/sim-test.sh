#!/bin/sh
# SIM=1: put the http scenarios in simulation mode first. Reports what a bouncer would receive.
LAB=$(cd "$(dirname "$0")" && pwd)
[ -s "$LAB/syn-after.log" ] || { echo "missing syn-after.log (run prepare.sh)" >&2; exit 1; }
W=$(mktemp -d -p $LAB run.XXXX); cp -a $LAB/etc $W/etc; cp -a $LAB/data $W/data
docker run --rm --network none -e SIM=$SIM -v $W/etc:/etc/crowdsec -v $W/data:/var/lib/crowdsec/data -v $LAB:/lab:ro --entrypoint sh crowdsecurity/crowdsec:rollback-v1.7.6 -c '
sed -i "/prometheus:/,\$d" /etc/crowdsec/config.yaml
cscli machines add lab -p lab-not-a-secret-1 --force >/dev/null 2>&1
cscli bouncers add labbouncer -k lab-bouncer-not-a-secret >/dev/null 2>&1
if [ "$SIM" = 1 ]; then
  for s in $(cscli scenarios list -o raw 2>/dev/null | cut -d, -f1 | grep -E "^(crowdsecurity/(http-|CVE-|apache_|spring4|vmware|f5-|fortinet|grafana|jira|thinkphp|netgear)|LePresidente/|ltsich/)"); do cscli simulation enable $s >/dev/null 2>&1; done
  echo "simulated scenarios: $(grep -c . /etc/crowdsec/simulation.yaml) lines; ssh simulated? $(grep -c ssh /etc/crowdsec/simulation.yaml)"
fi
crowdsec -no-cs >/tmp/lapi.log 2>&1 &
i=0; while [ $i -lt 30 ]; do cscli lapi status >/dev/null 2>&1 && break; i=$((i+1)); sleep 1; done
crowdsec -no-api -dsn file:///lab/syn-after.log -type traefik >/tmp/agent.log 2>&1
sleep 3
echo "alerts recorded: $(cscli alerts list -o json 2>/dev/null | grep -c "\"scenario\"")  (simulated flag per alert:)"; cscli alerts list -o json 2>/dev/null | grep -o "\"simulated\": *[a-z]*" | sort | uniq -c
echo "decisions visible to a bouncer (LAPI /v1/decisions, key auth): "
wget -q -O - --header "X-Api-Key: lab-bouncer-not-a-secret" http://127.0.0.1:8080/v1/decisions 2>&1 | head -c 400; echo
echo "--- rollback test: delete HTTP decisions only"
cscli decisions list --include-simulated -o raw 2>/dev/null | head -3
' 2>&1 | grep -v -E "level=(warning|info)"
rm -rf $W
