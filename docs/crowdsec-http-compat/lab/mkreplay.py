import os
import sys, json, ipaddress, hashlib
mode = sys.argv[3]            # "zero-skip" | "zero-404"
cf = [ipaddress.ip_network(l.strip()) for l in open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'cf-nets.txt')) if l.strip()]
out = open(sys.argv[2], 'w'); n = 0
for l in open(sys.argv[1]):
    try: d = json.loads(l)
    except Exception: continue
    host = d.get('ClientAddr','').rsplit(':',1)[0].strip('[]')
    try: ip = ipaddress.ip_address(host)
    except Exception: continue
    if any(ip in c for c in cf):          # stand in for the real client behind the CDN: stable, non-CDN, distinct per edge address
        h = int(hashlib.sha256(host.encode()).hexdigest()[:8], 16)
        host = "198.%d.%d.%d" % (18 + (h >> 16) % 2, (h >> 8) & 255, 1 + h % 254)
    d['ClientHost'] = host
    s = d.get('OriginStatus', 0)
    d['DownstreamStatus'] = s if s else (404 if mode == 'zero-404' else 0)
    out.write(json.dumps(d) + "\n"); n += 1
print(n, "lines", mode)
