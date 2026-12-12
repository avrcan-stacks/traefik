import json, datetime, random, sys
random.seed(7)
fmt = sys.argv[1]   # "after" (ClientHost+DownstreamStatus) | "before" (today's fields)
sens = ['/backup%d.sql' % i if i % 2 else '/old/dump%d.sql.gz' % i for i in range(40)]
t0 = datetime.datetime(2026, 12, 12, 2, 0, 0)
rows = []
def add(ip, path, status, t, router="lab-site@docker", method="GET"):
    d = {"ClientAddr": ip + ":40000", "Duration": 1000000, "OriginStatus": status, "RequestMethod": method,
         "RequestPath": path, "RouterName": router, "level": "info", "msg": "", "time": t.strftime("%Y-%m-%dT%H:%M:%SZ")}
    if fmt == "after": d["ClientHost"] = ip; d["DownstreamStatus"] = status
    rows.append(d)
actors = {"A_attacker": "198.51.100.50", "B_owner_whitelisted": "203.0.113.10", "C_cloudflare_edge": "104.16.1.1", "D_tailnet": "100.64.0.5"}
for name, ip in actors.items():
    for i, p in enumerate(sens): add(ip, p, 404, t0 + datetime.timedelta(seconds=i * 0.4))
for i in range(60): add("198.51.100.77", random.choice(["/", "/index.html", "/app.js", "/style.css", "/api/items", "/about"]), random.choice([200, 200, 200, 304]), t0 + datetime.timedelta(seconds=i * 1.5))
for i in range(14): add("198.51.100.88", "/api/v1/me", 401, t0 + datetime.timedelta(seconds=i * 0.5), router="lab-api@docker")   # expired-token burst
rows.sort(key=lambda r: r["time"])
open(sys.argv[2], "w").write("".join(json.dumps(r) + "\n" for r in rows)); print(len(rows), "lines", fmt)
