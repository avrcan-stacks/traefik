#!/bin/sh
LAB=$(cd "$(dirname "$0")" && pwd)
[ -s "$LAB/syn-after.log" ] && [ -s "$LAB/syn-ssh.log" ] || { echo "missing syn-after.log or syn-ssh.log (run prepare.sh)" >&2; exit 1; }
W=$(mktemp -d -p $LAB run.XXXX); cp -a $LAB/etc $W/etc; cp -a $LAB/data $W/data
cp $LAB/lab-never-ban.parser.yaml $W/etc/parsers/s02-enrich/http-never-ban.yaml
docker run --rm --network none -v $W/etc:/etc/crowdsec -v $W/data:/var/lib/crowdsec/data -v $LAB:/lab:ro --entrypoint sh crowdsecurity/crowdsec:rollback-v1.7.6 -c '
sed -i "/prometheus:/,\$d" /etc/crowdsec/config.yaml
cscli machines add lab -p lab-not-a-secret-1 --force >/dev/null 2>&1
crowdsec -no-cs >/tmp/lapi.log 2>&1 &
i=0; while [ $i -lt 30 ]; do cscli lapi status >/dev/null 2>&1 && break; i=$((i+1)); sleep 1; done
echo "== SSH regression (syslog type) with never-ban parser loaded"
crowdsec -no-api -dsn file:///lab/syn-ssh.log -type syslog >/tmp/a1.log 2>&1
echo "== HTTP synthetic (traefik type)"
crowdsec -no-api -dsn file:///lab/syn-after.log -type traefik >/tmp/a2.log 2>&1
sleep 3
echo "decisions before rollback:"; cscli decisions list -o raw 2>/dev/null | cut -d, -f3,4,5 | sort | uniq -c | sort -rn | head
echo "== rollback: delete only HTTP-scenario decisions"
for s in $(cscli scenarios list -o raw 2>/dev/null | cut -d, -f1 | grep -E "^(crowdsecurity/(http-|CVE-|apache_|spring4|vmware|f5-|fortinet|grafana|jira|thinkphp|netgear)|LePresidente/|ltsich/)"); do cscli decisions delete -s $s >/dev/null 2>&1; done
echo "decisions after rollback:"; cscli decisions list -o raw 2>/dev/null | cut -d, -f3,4,5 | sort | uniq -c
if cscli decisions list -o raw 2>/dev/null | grep -q "ssh-" && ! cscli decisions list -o raw 2>/dev/null | grep -q -E "http-|CVE-"; then echo "ASSERT PASS: ssh decision kept, http decisions removed"; else echo "ASSERT FAIL"; exit 1; fi
' >$W.out 2>&1
rc=$?
grep -v -E "level=(warning|info)" $W.out
rm -rf $W $W.out
exit $rc
