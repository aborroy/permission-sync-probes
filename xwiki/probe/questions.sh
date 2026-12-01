#!/usr/bin/env bash
# Answers the connector design questions against the seeded XWiki. Run ./seed.sh first.
# Changes the fixture (step 3 edits and deletes pages), so reseed before running it again.
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/xw.sh"
PAGES="Public.WebHome Finance.Budget Finance.Q3 Finance.Reports.Annual Legal.Contract Staff.WebHome"
USERS="guest alice bob carol dave sync superadmin"

echo "## 1. Who can view each page (HTTP code of GET as that user; 200 = can view)"
printf '%-24s' page; for u in $USERS; do printf '%-11s' "$u"; done; echo
for p in $PAGES; do
  printf '%-24s' "$p"; for u in $USERS; do printf '%-11s' "$(can "$u" "$p")"; done; echo
done

echo; echo "## 2. Can a caller read the raw rights rules? (HTTP code, number of rights objects)"
for u in sync bob alice; do
  for r in Finance.Q3:XWiki.XWikiRights Finance.WebPreferences:XWiki.XWikiGlobalRights XWiki.Finance:XWiki.XWikiGroups; do
    url="$(pg "${r%%:*}")/objects/${r#*:}"
    code=$(xw "$u" -H 'Accept: application/json' -o /tmp/xw-o.json -w '%{http_code}' "$url")
    n=$(python3 -I -c "import json;print(len(json.load(open('/tmp/xw-o.json')).get('objectSummaries',[])))" 2>/dev/null || echo -)
    echo "$u ${r%%:*} ${r#*:}: $code objects=$n"
  done
done

echo; echo "## 3. Which changes does /modifications report?"
T0=$(( $(date +%s) * 1000 - 1000 )); sleep 2
put_page Finance.Budget "Budget" "Finance budget, edited."
xw superadmin -X DELETE "$(pg Finance.Budget)/attachments/budget.txt" -o /dev/null -w "%{http_code} DELETE attachment Finance.Budget budget.txt\n"
xw superadmin -X DELETE "$(pg Legal.Contract)" -o /dev/null -w "%{http_code} DELETE page Legal.Contract\n"
add_obj Public.WebHome XWiki.XWikiRights "groups=" "users=XWiki.XWikiGuest" "levels=view" "allow=0"
add_obj Legal.WebPreferences XWiki.XWikiGlobalRights "groups=" "users=XWiki.alice" "levels=view" "allow=1"
add_obj XWiki.Finance XWiki.XWikiGroups "member=XWiki.alice"
sleep 2
for u in superadmin sync bob; do
  echo "-- as $u"
  xw "$u" -H 'Accept: application/json' "$W/modifications?date=$T0&number=100" | python3 -I -c "
import sys,json
for m in json.load(sys.stdin).get('historySummaries',[]):
  print(' ', m.get('pageId'), m.get('version'), m.get('modifier'))"
done

echo; echo "## 4. After the changes: who can view (reruns step 1)"
printf '%-24s' page; for u in $USERS; do printf '%-11s' "$u"; done; echo
for p in $PAGES Legal.WebHome; do
  printf '%-24s' "$p"; for u in $USERS; do printf '%-11s' "$(can "$u" "$p")"; done; echo
done

echo; echo "## 5. Does the notifications REST API report deletes? (needs XWiki Standard: FLAVOR=1 ./seed.sh)"
for r in Finance.N5Restricted Public.N5Open; do put_page "$r" "$r" "x"; xw superadmin -X DELETE "$(pg "$r")" -o /dev/null -w "%{http_code} DELETE $r\n"; done
sleep 8
NQ="useUserPreferences=false&displayOwnEvents=true&displayMinorEvents=true&displaySystemEvents=true&displayReadEvents=true&count=200&currentWiki=xwiki&wikis=xwiki&async=false"
# The events are filtered by the view right of userId. Without userId the filter runs as guest.
for q in "superadmin:" "sync:" "sync:&userId=xwiki:XWiki.sync"; do
  u=${q%%:*}; echo "-- as $u ${q#*:}"
  xw "$u" -H 'Accept: application/json' "$B/notifications?$NQ${q#*:}" | python3 -I -c "
import sys,json
try: ns=json.load(sys.stdin)['notifications']
except Exception: print('  no notifications API (bare wiki?)'); sys.exit()
hits=[(n.get('type'),n.get('document')) for n in ns if 'N5' in str(n.get('document'))]
for h in hits: print(' ', *h)
if not any('Restricted' in str(d) for _,d in hits): print('  nothing for Finance.N5Restricted')"
done
