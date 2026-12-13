#!/usr/bin/python3 -I
"""Deliver Traefik's lecf turn.qubitendpoint.com PEM pair to the Coturn publisher inbox.

Reads one entry of the ACME store, never copies the store, and writes only
/etc/coturn/tls/incoming/{fullchain,privkey}.pem while holding the publisher's
lock. Trust validation, publication and rollback stay in publish-hel1-tls.py.
"""

import base64
import fcntl
import json
import os
from pathlib import Path
import sys
import time

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization


HOST = "turn.qubitendpoint.com"
RESOLVER = "lecf"
STORE = Path("/opt/stacks/traefik/letsencrypt/acme.json")
INCOMING = Path("/etc/coturn/tls/incoming")
LOCK = Path("/etc/coturn/tls/.publisher.lock")
PEM = serialization.Encoding.PEM


def require(condition, reason):
    if not condition:
        raise SystemExit(reason)


def read_entry():
    # Traefik rewrites acme.json in place; retry if we catch it mid-write.
    for _ in range(5):
        try:
            store = json.loads(STORE.read_bytes())
            break
        except ValueError:
            time.sleep(2)
    else:
        raise SystemExit("ACME store unreadable")
    entries = [c for c in ((store.get(RESOLVER) or {}).get("Certificates") or [])
               if c.get("domain", {}).get("main") == HOST and not c["domain"].get("sans")]
    require(len(entries) == 1, "Expected exactly one lecf entry for " + HOST)
    return base64.b64decode(entries[0]["certificate"]), base64.b64decode(entries[0]["key"])


def build_pair():
    raw_chain, raw_key = read_entry()
    certs = x509.load_pem_x509_certificates(raw_chain)
    leaf = certs[0]
    names = leaf.extensions.get_extension_for_class(x509.SubjectAlternativeName).value
    require(list(names) == [x509.DNSName(HOST)], "Store entry is not a dedicated TURN certificate")
    key = serialization.load_pem_private_key(raw_key, password=None)
    spki = serialization.PublicFormat.SubjectPublicKeyInfo
    require(key.public_key().public_bytes(PEM, spki) == leaf.public_key().public_bytes(PEM, spki),
            "Store key does not match certificate")
    # Canonical PEM: the publisher rejects blank lines between blocks.
    chain = b"".join(cert.public_bytes(PEM) for cert in certs)
    pkey = key.private_bytes(PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption())
    return leaf, {"fullchain.pem": chain, "privkey.pem": pkey}


def current(name):
    try:
        return (INCOMING / name).read_bytes()
    except FileNotFoundError:
        return None


def write_atomic(name, data):
    tmp = INCOMING / f".{name}.delivery"
    tmp.unlink(missing_ok=True)
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    try:
        os.fchown(fd, 0, 0)
        os.fchmod(fd, 0o600)
        os.write(fd, data)
        os.fsync(fd)
    finally:
        os.close(fd)
    os.replace(tmp, INCOMING / name)


def main():
    os.umask(0o077)
    leaf, pair = build_pair()
    summary = (f"{HOST} SHA256={leaf.fingerprint(hashes.SHA256()).hex()} "
               f"expires={leaf.not_valid_after_utc.isoformat()}")
    with LOCK.open("rb") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if all(current(name) == data for name, data in pair.items()):
            print("Unchanged " + summary)
            return
        for name, data in pair.items():
            write_atomic(name, data)
        dfd = os.open(INCOMING, os.O_RDONLY | os.O_DIRECTORY)
        try:
            os.fsync(dfd)
        finally:
            os.close(dfd)
    print("Delivered " + summary)


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception as error:
        # Class name only: never echo store or key material.
        sys.exit(f"Certificate delivery failed ({type(error).__name__}).")
