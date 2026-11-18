#!/bin/bash
# Demo data for the ad: avatars for the five demo people and two friends' posts shared with Bikash.
cd /Users/mbank/Desktop/group-expenses
J='Content-Type: application/json'; B=localhost:18086
tok() { until curl -s -XPOST $B/api/auth/otp/request -H "$J" -d "{\"phone\":\"$1\"}" | grep -q expiresIn; do sleep 3; done
  curl -s -XPOST $B/api/auth/otp/verify -H "$J" -d "{\"phone\":\"$1\",\"code\":\"123456\"}" | python3 -c 'import sys,json;print(json.load(sys.stdin)["token"])'; }
up() { curl -s -XPOST $B/api/files -H "Authorization: Bearer $1" -F "file=@$2;type=$3" -F purpose=$4 | python3 -c 'import sys,json;print(json.load(sys.stdin)["id"])'; }
for pa in 9800000001:dhaka-topi-dai 9800000002:jamara-tika 9800000003:gurkha 9800000004:cricket-fan 9800000005:chiya; do
  P=${pa%%:*}; A=${pa#*:}; T=$(tok $P); F=$(up $T mobile/assets/avatars/$A.png image/png AVATAR)
  curl -s -XPUT $B/api/me/avatar -H "Authorization: Bearer $T" -H "$J" -d "{\"fileId\":$F}" >/dev/null
  case $P in
    9800000002) F=$(up $T brand/stories-ad/media/phewa-lake.jpg image/jpeg POST_IMAGE)
      curl -s -XPOST $B/api/posts -H "Authorization: Bearer $T" -H "$J" -d "{\"body\":\"Pokhara this weekend? Boating at Phewa, then dal bhat by the lake. Who is in? 🛶\",\"visibility\":\"SELECTED\",\"imageFileId\":$F,\"audienceIds\":[1]}" >/dev/null;;
    9800000003) F=$(up $T brand/stories-ad/media/momo-night.jpg image/jpeg POST_IMAGE)
      curl -s -XPOST $B/api/posts -H "Authorization: Bearer $T" -H "$J" -d "{\"body\":\"Momo night in Thamel was a hit 🥟 Bill is in the Friday Friends chat, split already!\",\"visibility\":\"SELECTED\",\"imageFileId\":$F,\"audienceIds\":[1]}" >/dev/null;;
  esac
  echo "$P done"
done
