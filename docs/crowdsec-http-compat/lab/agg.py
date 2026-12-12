import os
import sys, json, collections, ipaddress
cf = [ipaddress.ip_network(l.split('#')[0].strip()) for l in open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'cf-nets.txt')) if l.strip()]
st = collections.Counter(); rt = collections.Counter(); ips=set(); cfn=0; n=0; bad=0; first=last=None
cfips=set(); direct=set()
for l in open(sys.argv[1]):
    try: d=json.loads(l)
    except Exception: bad+=1; continue
    n+=1; st[d.get('OriginStatus')]+=1; rt[d.get('RouterName')]+=1
    a=d.get('ClientAddr','').rsplit(':',1)[0].strip('[]')
    try:
        ip=ipaddress.ip_address(a)
        if any(ip in c for c in cf): cfips.add(a)
        else: direct.add(a)
    except Exception: pass
    t=d.get('time'); first=first or t; last=t
print("lines",n,"nonjson",bad,"window",first,"->",last)
print("distinct ClientAddr: cloudflare-edge",len(cfips),"direct/other",len(direct))
print("status top:",st.most_common(8))
print("routers top:",[(k,v) for k,v in rt.most_common(12)])
