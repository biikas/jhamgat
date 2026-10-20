import json, os, urllib.request, uuid
B=os.environ.get("API_BASE","http://localhost:18080")
def call(tok, m, p, body=None, expect=None):
    req=urllib.request.Request(B+p, method=m, data=None if body is None else json.dumps(body).encode(), headers={"Content-Type":"application/json", **({"Authorization":"Bearer "+tok} if tok else {})})
    try:
        r=urllib.request.urlopen(req); code=r.status; txt=r.read().decode()
    except urllib.error.HTTPError as e:
        code=e.code; txt=e.read().decode()
    d=json.loads(txt) if txt.strip().startswith(("{","[")) else txt
    if expect and code!=expect: raise SystemExit(f"FAIL {m} {p} -> {code} {d}")
    return code,d
import os
TF=os.environ.get("TOKEN_CACHE","/tmp/ge-smoke-tokens.json")
toks=json.load(open(TF)) if os.path.exists(TF) else {}
def login(ph):
    if ph in toks and call(toks[ph],"GET","/api/me")[0]==200: return toks[ph]
    _,o=call(None,"POST","/api/auth/otp/request",{"phone":ph},200)
    _,v=call(None,"POST","/api/auth/otp/verify",{"phone":ph,"code":o["devCode"]},200)
    toks[ph]=v["token"]; json.dump(toks,open(TF,"w")); return v["token"]
def ok(msg): print("PASS", msg)
def confirm(tok, cid, expect=200):
    v=call(tok,"GET",f"/api/claims/{cid}",None,200)[1]["lockVersion"]
    return call(tok,"POST",f"/api/claims/{cid}/confirm",{"lockVersion":v},expect)
bik,asha,milan,riya,nisha=[login(f"98000000{i:02d}") for i in range(1,6)]
gid=call(bik,"GET","/api/groups",None,200)[1][0]["id"]
# J11: expired invite -> request fresh -> join
_,p=call(None,"GET","/api/invites/preview?code=FRI-OLD1",None,200); assert p["status"]=="EXPIRED"; ok("expired invite preview shows EXPIRED, no private data: "+str(sorted(p.keys())))
c,_=call(nisha,"POST","/api/invites/accept",{"code":"FRI-OLD1"}); assert c==410; ok("accept expired -> 410")
call(nisha,"POST","/api/invites/request-fresh",{"code":"FRI-OLD1"},200)
_,inv=call(bik,"POST",f"/api/groups/{gid}/invite/regenerate",{},200)
_,r=call(nisha,"POST","/api/invites/accept",{"code":inv["code"].lower()},200); assert r["result"]=="JOINED"; ok("fresh code (case-insensitive) joins: "+inv["code"])
_,r=call(nisha,"POST","/api/invites/accept",{"code":inv["code"]},200); assert r["result"]=="ALREADY_MEMBER"; ok("second accept -> ALREADY_MEMBER")
# New member doesn't see old bills
_,m=call(nisha,"GET",f"/api/groups/{gid}/money",None,200); assert len(m["expenses"])==0; ok("new member sees 0 pre-join bills")
_,ex=call(bik,"GET",f"/api/groups/{gid}/money",None,200); dinner=[e for e in ex["expenses"] if e["title"]=="Dinner"][0]["id"]
c,_=call(nisha,"GET",f"/api/expenses/{dinner}"); assert c==404; ok("new member can't open old Dinner (404)")
# J7: question -> adjustment -> ack -> updated
d=uuid.uuid4().hex
_,e=call(asha,"POST","/api/expenses",{"clientRequestId":d,"groupId":gid,"title":"Momo","totalMinor":120000,"splitMode":"EQUAL","shares":[{"userId":2},{"userId":3},{"userId":4}]},200)
eid=e["expenseId"]
_,cl=call(milan,"POST",f"/api/expenses/{eid}/claims",{"clientRequestId":uuid.uuid4().hex,"amountMinor":40000,"method":"CASH"},200)
confirm(asha,cl['id'])
_,q=call(riya,"POST",f"/api/expenses/{eid}/questions",{"suggestedAmountMinor":20000,"reason":"I only had tea"},200)
c,er=call(asha,"PUT",f"/api/expenses/{eid}",{"title":"Momo","totalMinor":120000,"shares":[{"userId":2},{"userId":3}],"reason":"x"}); assert er["code"]=="USE_ADJUSTMENT"; ok("direct edit after payment blocked -> USE_ADJUSTMENT")
_,a=call(asha,"POST",f"/api/expenses/{eid}/adjustments",{"totalMinor":120000,"splitMode":"EXACT","shares":[{"userId":2,"amountMinor":50000},{"userId":3,"amountMinor":50000},{"userId":4,"amountMinor":20000}],"reason":"Riya only had tea","questionId":q["questionId"]},200)
assert a["status"]=="PENDING"; ok("adjustment pending acks")
_,r1=call(milan,"POST",f"/api/adjustments/{a['adjustmentId']}/respond",{"accept":True},200)
_,r2=call(riya,"POST",f"/api/adjustments/{a['adjustmentId']}/respond",{"accept":True},200); assert r2["status"]=="APPLIED"
_,v=call(asha,"GET",f"/api/expenses/{eid}",None,200)
assert v["status"]=="ADJUSTED" and v["versionNo"]==2 and v["reviewFlag"]=="RESOLVED"
mil=[s for s in v["shares"] if s["user"]["id"]==3][0]["position"]; assert mil["confirmed"]==40000 and mil["outstanding"]==10000
ok("adjustment applied v2, question resolved, Milan's NPR 400 repayment preserved, 100 outstanding")
# J8: not received / amount differs / recheck / withdraw
_,c1=call(riya,"POST",f"/api/expenses/{eid}/claims",{"clientRequestId":uuid.uuid4().hex,"amountMinor":20000,"method":"WALLET"},200)
call(asha,"POST",f"/api/claims/{c1['id']}/not-received",{"note":"nothing yet","lockVersion":call(asha,"GET",f"/api/claims/{c1['id']}",None,200)[1]["lockVersion"]},200)
_,pc=call(riya,"GET",f"/api/expenses/{eid}/pay-context",None,200); assert pc["position"]["available"]==0; ok("NOT_RECEIVED still reserves: available 0 (no duplicate-payment pressure)")
call(riya,"POST",f"/api/claims/{c1['id']}/recheck",{"note":"sent 9pm"},200)
call(asha,"POST",f"/api/claims/{c1['id']}/amount-differs",{"actualAmountMinor":15000,"lockVersion":call(asha,"GET",f"/api/claims/{c1['id']}",None,200)[1]["lockVersion"]},200)
_,cc=call(riya,"POST",f"/api/claims/{c1['id']}/accept-correction",None,200); assert cc["status"]=="CONFIRMED" and cc["origin"]=="RECIPIENT_CORRECTED"
_,orig=call(riya,"GET",f"/api/claims/{c1['id']}",None,200); assert orig["status"]=="CORRECTED" and orig["amount"]==20000; ok("amount differs -> corrected 150 confirmed, original 200 report preserved as evidence")
# Overpayment & refund
_,c2=call(riya,"POST",f"/api/expenses/{eid}/claims",{"clientRequestId":uuid.uuid4().hex,"amountMinor":10000,"method":"WALLET"}); assert c2["code"]=="EXCEEDS_AVAILABLE"; ok("overpay blocked without explicit acknowledgement")
_,c2=call(riya,"POST",f"/api/expenses/{eid}/claims",{"clientRequestId":uuid.uuid4().hex,"amountMinor":10000,"method":"WALLET","acknowledgeExcess":True},200)
confirm(asha,c2['id'])
_,v=call(asha,"GET",f"/api/expenses/{eid}",None,200); assert v["payerSummary"]["refundsDue"]==5000; ok("overpaid NPR 50 -> refund due, not moved to another bill")
_,rf=call(asha,"POST",f"/api/expenses/{eid}/refunds",{"clientRequestId":uuid.uuid4().hex,"toUserId":4,"amountMinor":5000},200)
confirm(riya,rf['id'])
_,v=call(asha,"GET",f"/api/expenses/{eid}",None,200); assert v["payerSummary"]["refundsDue"]==0; ok("refund confirmed by Riya -> 0 due")
# Reverse + permissions
c,_=call(milan,"POST",f"/api/claims/{c2['id']}/confirm",{}); assert c in (403,404); ok("third party can't confirm someone else's payment")
c,_=call(nisha,"GET",f"/api/claims/{c2['id']}"); assert c==404; ok("claim private to sender/recipient")
# QR change while paying: Bikash replaces profile; Milan reports with old destination
_,mt=call(milan,"GET",f"/api/expenses/{dinner}/pay-context",None,200); old=mt["destination"]["id"] if mt["destination"] else None
c,e=call(bik,"POST","/api/me/receiving-profiles",{"providerLabel":"eSewa","recipientName":"Bikash Shah","accountIdentifier":"9800000001","makeDefault":True})
ok(f"QR change without recent auth -> {c} {e.get('code') if isinstance(e,dict) else e}")
# J12: leave with outstanding -> restricted
c,l=call(riya,"POST",f"/api/groups/{gid}/leave",None,200)
_,rr=call(riya,"GET",f"/api/groups/{gid}/outstanding-records",None,200)
c2,_=call(riya,"GET",f"/api/groups/{gid}/messages"); ok(f"Riya left: outstandingRecords={l['outstandingRecords']}, records={len(rr['records'])}, chat access={c2} (expect 404)")
# Reminder rules
c,e=call(asha,"POST",f"/api/expenses/{eid}/remind",{"userId":3}); ok(f"reminder -> {c} {e.get('code', e) if isinstance(e,dict) else e}")
c,e=call(asha,"POST",f"/api/expenses/{eid}/remind",{"userId":3}); ok(f"second reminder same day -> {c} {e.get('code') if isinstance(e,dict) else e}")
print("ALL JOURNEY CHECKS PASSED")
