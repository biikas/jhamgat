#!/usr/bin/env python3
"""Adds starter community posts for one user through the public API (no database access needed).

Signs in with the temporary fixed code (123456), posts, then signs that session out again.
Safe to run twice: posts whose text already exists for the user are skipped.

    python3 scripts/seed_community_posts.py http://103.198.9.103:7788 9814301921
"""
import json
import sys
import urllib.request

BASE, PHONE = sys.argv[1].rstrip("/"), sys.argv[2]

POSTS = [
    {"topic": "FOOD", "place": "Jhamsikhel, Lalitpur",
     "body": "Friday dinner idea: the Thakali set in Jhamsikhel is about NPR 650 a plate and easy to share. "
             "One person pays, adds the bill in Jhamgat, and everyone pays back by QR before dessert."},
    {"topic": "TRIP", "place": "Nagarkot",
     "body": "Nagarkot sunrise trip for 4: shared jeep from Bhaktapur about NPR 4,000 return, homestay about NPR 1,500 a room. "
             "With breakfast it comes to roughly NPR 2,500 each. Best in clear weather, October to November."},
    {"topic": "MONEY_TIP",
     "body": "Tip: add the bill the same night. Everyone still remembers what they had, and the \"who paid what\" chat never starts. "
             "Use \"Different amounts\" when someone only had tea."},
    {"topic": "PLAN_IDEA", "place": "Pokhara",
     "body": "Dashain-Tihar break plan: 3 nights in Pokhara, boating on Phewa, Sarangkot paragliding for whoever wants it. "
             "Make it a plan in your group so everyone RSVPs, then add bills as you go."},
    {"topic": "QUESTION",
     "body": "What's your group's rule for taxis: split equally between everyone, or only the people who rode? "
             "We do \"only riders\" and it has been fair so far."},
]


def call(method, path, body=None, token=None):
    req = urllib.request.Request(BASE + path, method=method, data=None if body is None else json.dumps(body).encode())
    req.add_header("Content-Type", "application/json")
    if token:
        req.add_header("Authorization", "Bearer " + token)
    with urllib.request.urlopen(req, timeout=20) as r:
        raw = r.read()
        return json.loads(raw) if raw else None


call("POST", "/api/auth/otp/request", {"phone": PHONE})
v = call("POST", "/api/auth/otp/verify", {"phone": PHONE, "code": "123456", "deviceName": "Community seed (admin)"})
token = v["token"]
try:
    me = call("GET", "/api/me", token=token)
    print("Signed in as", me.get("displayName") or "(no name yet)", me["phone"], "new account" if v["isNewUser"] else "existing account")
    existing = {p.get("body") for p in call("GET", "/api/feed?scope=MINE", token=token)["posts"]}
    for p in POSTS:
        if p["body"] in existing:
            print("skip (already posted):", p["body"][:50])
            continue
        r = call("POST", "/api/posts", dict(p, visibility="PUBLIC"), token=token)
        print("posted #%s %s" % (r["id"], p["body"][:50]))
finally:
    call("POST", "/api/auth/logout", token=token)  # don't leave a signed-in session behind
