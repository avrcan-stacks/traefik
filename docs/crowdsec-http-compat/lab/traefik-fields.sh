#!/bin/sh
# Real traefik:v3.8.0, isolated network, before/after the two flags. Needs: traefik/whoami, curlimages/curl images.
# Network 10.213.97.0/28 must be free (host has every default Docker pool in use; explicit --subnet is required).
set -eu
LAB=$(cd "$(dirname "$0")" && pwd); T=$LAB/tl; mkdir -p $T/dyn $T/logs-before $T/logs-after
cat > $T/dyn/lab.yml <<'Y'
http:
  routers: {lab: {rule: "Host(`lab.test`)", entryPoints: [web], service: whoami}}
  services: {whoami: {loadBalancer: {servers: [{url: "http://10.213.97.3:80"}]}}}
Y
docker network create --subnet 10.213.97.0/28 lab-cs06-net >/dev/null
trap 'docker rm -f lab-cs06-whoami lab-cs06-traefik >/dev/null 2>&1; docker network rm lab-cs06-net >/dev/null 2>&1' EXIT
docker run -d --name lab-cs06-whoami --network lab-cs06-net --ip 10.213.97.3 traefik/whoami:v1.11 >/dev/null
common="--entrypoints.web.address=:80 --entrypoints.web.forwardedHeaders.trustedIPs=10.213.97.5/32 --providers.file.directory=/dyn --accesslog=true --accesslog.filepath=/logs/access.log --accesslog.format=json --accesslog.fields.defaultmode=drop --accesslog.fields.names.StartUTC=drop --accesslog.fields.names.Duration=keep --accesslog.fields.names.OriginStatus=keep --accesslog.fields.names.RequestMethod=keep --accesslog.fields.names.RequestPath=keep --accesslog.fields.queryparameters.defaultmode=drop --accesslog.fields.names.ClientAddr=keep --accesslog.fields.names.RouterName=keep --accesslog.fields.headers.defaultmode=drop"
for v in before after; do
  extra=""; [ $v = after ] && extra="--accesslog.fields.names.ClientHost=keep --accesslog.fields.names.DownstreamStatus=keep"
  docker run -d --name lab-cs06-traefik --network lab-cs06-net --ip 10.213.97.2 -v $T/dyn:/dyn:ro -v $T/logs-$v:/logs traefik:v3.8.0 $common $extra >/dev/null; sleep 4
  docker run --rm --network lab-cs06-net --ip 10.213.97.4 --entrypoint sh curlimages/curl:8.5.0 -c 'H="Host: lab.test"; U=http://10.213.97.2
    curl -s -o /dev/null -H "$H" $U/.env
    curl -s -o /dev/null -H "$H" -H "X-Forwarded-For: 203.0.113.99" "$U/health?token=QUERYMARKER-1"
    curl -s -o /dev/null --http2-prior-knowledge -H "$H" -H "Authorization: Bearer HDRMARKER-1" -H "Cookie: s=COOKIEMARKER-1" $U/ok'
  docker run --rm --network lab-cs06-net --ip 10.213.97.5 --entrypoint sh curlimages/curl:8.5.0 -c 'H="Host: lab.test"; U=http://10.213.97.2
    curl -s -o /dev/null -H "$H" -H "X-Forwarded-For: 198.51.100.50" $U/wp-login.php
    curl -s -o /dev/null -H "$H" -H "X-Forwarded-For: 203.0.113.99, 198.51.100.51" $U/x'
  sleep 2; docker rm -f lab-cs06-traefik >/dev/null
done
echo "markers in logs (expect 0 0):"; grep -c -E "QUERYMARKER|HDRMARKER|COOKIEMARKER" $T/logs-before/access.log $T/logs-after/access.log || true
