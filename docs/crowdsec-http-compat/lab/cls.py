import sys, json, ipaddress, collections
for d in sys.argv[1:]:
    al = json.load(open(d+'/alerts.json')) or []
    c = collections.Counter(); per = collections.defaultdict(set)
    for a in al:
        v = a['source']['value']
        try: ip = ipaddress.ip_address(v)
        except Exception: c['unparseable'] += 1; continue
        if v.startswith('198.18.') or v.startswith('198.19.'): k = 'stand-in for a client behind Cloudflare'
        elif ip.is_private: k = 'private (RFC1918/ULA)'
        elif ip in ipaddress.ip_network('100.64.0.0/10'): k = 'CGNAT 100.64/10 (Tailscale/Headscale range)'
        elif ip.is_loopback or ip.is_link_local: k = 'loopback/link-local'
        else: k = 'public, connected directly (no Cloudflare)'
        c[k] += 1; per[k].add((a['scenario'].split('/')[-1]))
    print(d); [print("  %-48s alerts %3d  scenarios %s" % (k, n, sorted(per[k]))) for k, n in c.most_common()]
