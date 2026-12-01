# Shell helpers for the XWiki probe. Source after ./seed.sh: . ./xw.sh
P='Xk9#vLq2-pW7z'; PORT=${PORT:-18081}; B=http://localhost:$PORT/rest; W=$B/wikis/xwiki
xw(){ local u=$1; shift; if [ "$u" = guest ]; then curl -s "$@"; else curl -s -u "$u:$P" "$@"; fi; }
# xml USER METHOD URL BODY [curl args]
xml(){ local u=$1 m=$2 url=$3 body=$4; shift 4
  xw "$u" -X "$m" -H 'Content-Type: application/xml' -H 'Accept: application/xml' --data-binary "$body" "$@" "$url"; }
# Page URL from a dotted reference: pg Finance.Reports.Annual -> .../spaces/Finance/spaces/Reports/pages/Annual
pg(){ local r=$1; local s=${r%.*} n=${r##*.}; echo "$W/spaces/${s//./\/spaces\/}/pages/$n"; }
put_page(){ xml superadmin PUT "$(pg "$1")" "<page xmlns=\"http://www.xwiki.org\"><title>$2</title><syntax>xwiki/2.1</syntax><content>$3</content></page>" -o /dev/null -w "%{http_code} PUT $1\n"; }
# add_obj Page.Ref Class.Name name=value ...
add_obj(){ local r=$1 c=$2 x="" kv; shift 2
  for kv in "$@"; do x="$x<property name=\"${kv%%=*}\"><value>${kv#*=}</value></property>"; done
  xml superadmin POST "$(pg "$r")/objects" "<object xmlns=\"http://www.xwiki.org\"><className>$c</className>$x</object>" -o /dev/null -w "%{http_code} OBJ $r $c\n"; }
# can USER Page.Ref -> HTTP code of GET page with checkRight=view as that user; body in /tmp/xw-can.json
can(){ xw "$1" -H 'Accept: application/json' "$(pg "$2")?checkRight=view" -o /tmp/xw-can.json -w '%{http_code}'; }
