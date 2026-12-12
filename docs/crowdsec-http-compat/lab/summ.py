import sys, json, collections
d = sys.argv[1]
al = json.load(open(d+'/alerts.json')) or []
dec = json.load(open(d+'/decisions.json')) or []
sc = collections.Counter(a['scenario'] for a in al)
ips = collections.defaultdict(set)
for a in al: ips[a['scenario']].add(a['source']['value'])
print(d, "alerts", len(al), "distinct IPs", len({a['source']['value'] for a in al}), "ban decisions", sum(len(a.get('decisions') or []) for a in al))
for s, c in sc.most_common(): print("  %-48s alerts %4d  ips %4d" % (s, c, len(ips[s])))
# router attribution from event meta
rt = collections.Counter(); 
for a in al:
    seen=set()
    for e in a.get('events') or []:
        m = {x['key']: x['value'] for x in e.get('meta', [])}
        r = m.get('traefik_router_name')
        if r and r not in seen: seen.add(r); rt[(a['scenario'].split('/')[-1], r)] += 1
print("  by router (scenario, router): alerts touching it")
for (s, r), c in rt.most_common(14): print("   %-34s %-34s %d" % (s, r, c))
