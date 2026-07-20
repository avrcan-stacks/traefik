#!/usr/bin/env bash
set -euo pipefail

CERT_DIR="/opt/stacks/core-traefik/dynamic"
CRT_OUT="${CERT_DIR}/wildcard.tailnet.crt"
KEY_OUT="${CERT_DIR}/wildcard.tailnet.key"

CN="*.tailnet.qubitsecured.online"

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

crt_tmp_container="/tmp/wildcard.tailnet.$$.crt"
key_tmp_container="/tmp/wildcard.tailnet.$$.key"

echo "[renew] Issuing new cert from step-ca..."
docker exec -u 0 step-ca sh -lc \
  "grep -q 'stepca.tailnet.qubitsecured.online' /etc/hosts || echo '127.0.0.1 stepca.tailnet.qubitsecured.online' >> /etc/hosts
   step ca certificate \
    --ca-url https://stepca.tailnet.qubitsecured.online:9000 \
    --root /home/step/certs/root_ca.crt \
    --provisioner mdm \
    --provisioner-password-file /home/step/secrets/password.txt \
    --san '${CN}' \
    --san tailnet.qubitsecured.online \
    '${CN}' '${crt_tmp_container}' '${key_tmp_container}'"

docker cp "step-ca:${crt_tmp_container}" "${tmpdir}/wildcard.tailnet.crt"
docker cp "step-ca:${key_tmp_container}" "${tmpdir}/wildcard.tailnet.key"
docker exec step-ca sh -lc "rm -f '${crt_tmp_container}' '${key_tmp_container}'" >/dev/null 2>&1 || true

echo "[renew] Verifying cert..."
openssl x509 -in "${tmpdir}/wildcard.tailnet.crt" -noout -subject -issuer -dates >/dev/null
openssl pkey -in "${tmpdir}/wildcard.tailnet.key" -noout >/dev/null

echo "[renew] Installing (atomic replace)..."
install -m 0644 "${tmpdir}/wildcard.tailnet.crt" "${CRT_OUT}.new"
install -m 0600 "${tmpdir}/wildcard.tailnet.key" "${KEY_OUT}.new"
mv -f "${CRT_OUT}.new" "${CRT_OUT}"
mv -f "${KEY_OUT}.new" "${KEY_OUT}"

echo "[renew] Done. Traefik file provider should pick this up automatically."
