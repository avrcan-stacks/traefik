#!/bin/sh
set -eu

# Cloudflare origin proxy ranges, fetched from https://www.cloudflare.com/ips-v4
# and https://www.cloudflare.com/ips-v6 on 2026-03-22.
CF_IPV4_RANGES="
173.245.48.0/20
103.21.244.0/22
103.22.200.0/22
103.31.4.0/22
141.101.64.0/18
108.162.192.0/18
190.93.240.0/20
188.114.96.0/20
197.234.240.0/22
198.41.128.0/17
162.158.0.0/15
104.16.0.0/13
104.24.0.0/14
172.64.0.0/13
131.0.72.0/22
"

CF_IPV6_RANGES="
2400:cb00::/32
2606:4700::/32
2803:f800::/32
2405:b500::/32
2405:8100::/32
2a06:98c0::/29
2c0f:f248::/32
"

# Local exceptions keep internal Docker and tailnet-origin traffic working if it
# reaches the published ports from local networks instead of through Cloudflare.
LOCAL_IPV4_RANGES="
10.0.0.0/8
100.64.0.0/10
172.16.0.0/12
192.168.0.0/16
"

LOCAL_IPV6_RANGES="
fc00::/7
fd7a:115c:a1e0::/48
"

pick_iptables() {
  base="$1"

  if command -v "$base" >/dev/null 2>&1 && "$base" -S DOCKER-USER >/dev/null 2>&1; then
    echo "$base -w"
    return
  fi

  if command -v "$base-legacy" >/dev/null 2>&1 && "$base-legacy" -S DOCKER-USER >/dev/null 2>&1; then
    echo "$base-legacy -w"
    return
  fi

  if command -v "$base" >/dev/null 2>&1; then
    echo "$base -w"
    return
  fi

  echo "$base-legacy -w"
}

IPTABLES="$(pick_iptables iptables)"
IP6TABLES="$(pick_iptables ip6tables)"
CHAIN_V4="TRAEFIK-CLOUDFLARE-ONLY"
CHAIN_V6="TRAEFIK-CLOUDFLARE-ONLY-V6"

ensure_chain() {
  tool="$1"
  chain="$2"

  if ! sh -c "$tool -nL $chain" >/dev/null 2>&1; then
    sh -c "$tool -N $chain"
  fi
  sh -c "$tool -F $chain"
}

MARKER_FILE="/opt/stacks/traefik/config/allow-direct-origin-http.enabled"

ensure_direct_public_bypass() {
  tool="$1"
  comment="eracun-mps-as4-direct"

  while sh -c "$tool -C DOCKER-USER -p tcp -m multiport --dports 80,443 -m comment --comment \"$comment\" -j RETURN" >/dev/null 2>&1; do
    sh -c "$tool -D DOCKER-USER -p tcp -m multiport --dports 80,443 -m comment --comment \"$comment\" -j RETURN"
  done

  if [ -f "$MARKER_FILE" ]; then
    sh -c "$tool -I DOCKER-USER 1 -p tcp -m multiport --dports 80,443 -m comment --comment \"$comment\" -j RETURN"
    echo "Direct public tcp/80,443 allowed (marker: $MARKER_FILE) — required for mps/as4-test DNS-only hosts."
  fi
}

ensure_jump() {
  tool="$1"
  chain="$2"

  while sh -c "$tool -C DOCKER-USER -p tcp -m multiport --dports 80,443 -j $chain" >/dev/null 2>&1; do
    sh -c "$tool -D DOCKER-USER -p tcp -m multiport --dports 80,443 -j $chain"
  done
  sh -c "$tool -I DOCKER-USER 1 -p tcp -m multiport --dports 80,443 -j $chain"
}

populate_chain() {
  tool="$1"
  chain="$2"
  allow_ranges="$3"

  echo "$allow_ranges" | while IFS= read -r cidr; do
    [ -n "$cidr" ] || continue
    sh -c "$tool -A $chain -s $cidr -j RETURN"
  done
  sh -c "$tool -A $chain -j DROP"
}

ensure_chain "$IPTABLES" "$CHAIN_V4"
ensure_chain "$IP6TABLES" "$CHAIN_V6"

populate_chain "$IPTABLES" "$CHAIN_V4" "$LOCAL_IPV4_RANGES
$CF_IPV4_RANGES"
populate_chain "$IP6TABLES" "$CHAIN_V6" "$LOCAL_IPV6_RANGES
$CF_IPV6_RANGES"

ensure_jump "$IPTABLES" "$CHAIN_V4"
ensure_jump "$IP6TABLES" "$CHAIN_V6"
ensure_direct_public_bypass "$IPTABLES"
ensure_direct_public_bypass "$IP6TABLES"

echo "Applied Cloudflare-only origin guard rules for Traefik on tcp/80,443."
