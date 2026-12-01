#!/usr/bin/env bash
# Rebuilds the throwaway XWiki used to probe the connector design and seeds the fixture:
# users alice, bob, carol, dave, sync; groups Finance (bob, dave, sync), Legal (carol), Staff (group Finance, alice);
# spaces Public (no rules), Finance (Finance group), Finance.Reports (nested), Legal (Legal group), Staff (Staff group);
# page Finance.Q3 with page rules: deny group Finance, allow bob and dave. sync is in XWikiAdminGroup.
# Usage: ./seed.sh   (then: . ./xw.sh and use xw/pg/can). FLAVOR=1 ./seed.sh adds XWiki Standard.
set -euo pipefail
NAME=${NAME:-xw-probe}
VERSION=${VERSION:-18.4.8-postgres-tomcat}
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/xw.sh"

docker rm -f -v "$NAME" "$NAME-db" >/dev/null 2>&1 || true
docker network rm "$NAME" >/dev/null 2>&1 || true
docker network create "$NAME" >/dev/null
docker run -d --name "$NAME-db" --network "$NAME" -e POSTGRES_USER=xwiki -e POSTGRES_PASSWORD=xwiki \
  -e POSTGRES_DB=xwiki -e POSTGRES_INITDB_ARGS=--encoding=UTF8 postgres:17 >/dev/null
docker create --name "$NAME" --network "$NAME" -p "$PORT:8080" -e DB_HOST="$NAME-db" \
  -e DB_USER=xwiki -e DB_PASSWORD=xwiki -e DB_DATABASE=xwiki "xwiki:$VERSION" >/dev/null

# Enable superadmin (the probe's admin caller) and skip the flavor wizard: REST works on a bare wiki.
T=$(mktemp -d)
docker cp "$NAME:/usr/local/tomcat/webapps/ROOT/WEB-INF/xwiki.cfg" "$T/xwiki.cfg"
docker cp "$NAME:/usr/local/tomcat/webapps/ROOT/WEB-INF/xwiki.properties" "$T/xwiki.properties"
printf '\nxwiki.superadminpassword=%s\n' "$P" >> "$T/xwiki.cfg"
printf '\ndistribution.automaticStartOnMainWiki=false\n' >> "$T/xwiki.properties"
docker cp "$T/xwiki.cfg" "$NAME:/usr/local/tomcat/webapps/ROOT/WEB-INF/xwiki.cfg"
docker cp "$T/xwiki.properties" "$NAME:/usr/local/tomcat/webapps/ROOT/WEB-INF/xwiki.properties"
rm -rf "$T"
docker start "$NAME" >/dev/null
until [ "$(xw superadmin -o /dev/null -w '%{http_code}' "$W/spaces")" = 200 ]; do sleep 5; done

# FLAVOR=1 installs XWiki Standard (the main wiki flavor) through the REST jobs API before the fixture.
# It downloads the extensions from the XWiki repository and takes several minutes.
if [ -n "${FLAVOR:-}" ]; then
  FV=${VERSION%%-*}
  sed "s/VERSION/$FV/g" "$HERE/install-flavor.xml" | xw superadmin -X PUT -H 'Content-Type: text/xml' \
    --max-time 3600 --data-binary @- "$B/jobs?jobType=install&async=false" -o /tmp/xw-flavor.xml -w "%{http_code} FLAVOR $FV\n"
  grep -o '<state>[A-Z_]*</state>' /tmp/xw-flavor.xml || true
fi

for u in alice bob carol dave sync; do
  put_page "XWiki.$u" "$u" ""
  add_obj "XWiki.$u" XWiki.XWikiUsers "first_name=$u" "email=$u@example.org" "active=1" "password=$P"
done
grp(){ g=$1; shift; put_page "XWiki.$g" "$g" ""; for m in "$@"; do add_obj "XWiki.$g" XWiki.XWikiGroups "member=$m"; done; }
grp Finance XWiki.bob XWiki.dave XWiki.sync
grp Legal XWiki.carol
grp Staff XWiki.Finance XWiki.alice
grp XWikiAdminGroup XWiki.sync
# Wiki level: admin right for XWikiAdminGroup only. No wiki-level view rule.
add_obj XWiki.XWikiPreferences XWiki.XWikiGlobalRights "groups=XWiki.XWikiAdminGroup" "users=" "levels=admin" "allow=1"

put_page Public.WebHome "Public" "Open page, no rules."
for s in Finance Legal Staff; do
  put_page "$s.WebHome" "$s" "Space $s."
  put_page "$s.WebPreferences" "$s preferences" ""
  add_obj "$s.WebPreferences" XWiki.XWikiGlobalRights "groups=XWiki.$s" "users=" "levels=view,edit" "allow=1"
done
put_page Finance.Budget "Budget" "Finance budget."
echo "budget 2027" | xw superadmin -X PUT -H 'Content-Type: text/plain' --data-binary @- "$(pg Finance.Budget)/attachments/budget.txt" -o /dev/null -w "%{http_code} ATT Finance.Budget budget.txt\n"
put_page Finance.Q3 "Q3" "Q3 numbers."
add_obj Finance.Q3 XWiki.XWikiRights "groups=XWiki.Finance" "users=" "levels=view" "allow=0"
add_obj Finance.Q3 XWiki.XWikiRights "groups=" "users=XWiki.bob,XWiki.dave" "levels=view" "allow=1"
put_page Finance.Reports.WebHome "Reports" "Nested space."
put_page Finance.Reports.Annual "Annual" "Annual report."
put_page Legal.Contract "Contract" "Legal contract."

echo "Ready on http://localhost:$PORT. Accounts superadmin, alice, bob, carol, dave, sync; password in xw.sh."
echo "Rights matrix and change probe: ./questions.sh"
