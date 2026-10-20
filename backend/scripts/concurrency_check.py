import json, urllib.request, uuid, concurrent.futures as cf
import os
B=os.environ.get("API_BASE","http://localhost:18080")
def call(tok,m,p,body=None):
    req=urllib.request.Request(B+p,method=m,data=None if body is None else json.dumps(body).encode(),headers={"Content-Type":"application/json",**({"Authorization":"Bearer "+tok} if tok else {})})
    try: r=urllib.request.urlopen(req); return r.status,json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e: return e.code,json.loads(e.read() or b"{}")
def login(ph):
    _,o=call(None,"POST","/api/auth/otp/request",{"phone":ph}); _,v=call(None,"POST","/api/auth/otp/verify",{"phone":ph,"code":o["devCode"]}); return v["token"]
milan=login("9800000003")
gid=call(milan,"GET","/api/groups")[1][0]["id"]
dinner=[e for e in call(milan,"GET",f"/api/groups/{gid}/money")[1]["expenses"] if e["title"]=="Dinner"][0]["id"]
# 1) 8 different reports of NPR 500 at once: only NPR 500 is available, so exactly one may succeed.
with cf.ThreadPoolExecutor(8) as ex:
    res=list(ex.map(lambda _: call(milan,"POST",f"/api/expenses/{dinner}/claims",{"clientRequestId":uuid.uuid4().hex,"amountMinor":50000,"method":"QR"}),range(8)))
ok=[r for r in res if r[0]==200]; print("parallel different reports -> successes:",len(ok),"| others:",sorted({(c,d.get('code')) for c,d in res if c!=200}))
p=call(milan,"GET",f"/api/expenses/{dinner}")[1]["me"]; print("Milan after race: outstanding",p["outstanding"],"pending",p["pending"],"available",p["available"])
call(milan,"POST",f"/api/claims/{ok[0][1]['id']}/withdraw",{"note":"race test"})
# 2) 8 retries with the SAME request id at once: one claim, no 500s.
rid=uuid.uuid4().hex
with cf.ThreadPoolExecutor(8) as ex:
    res=list(ex.map(lambda _: call(milan,"POST",f"/api/expenses/{dinner}/claims",{"clientRequestId":rid,"amountMinor":50000,"method":"QR"}),range(8)))
ids={d.get("id") for c,d in res if c==200}; print("parallel same-id retries -> statuses:",sorted({c for c,_ in res}),"| distinct claims:",len(ids))
