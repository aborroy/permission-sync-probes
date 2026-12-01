P='Xk9#vLq2-pW7z'; B=http://localhost:18080
dav(){ u=$1; shift; curl -s -u "$u:$P" "$@"; }
ocs(){ u=$1; shift; curl -s -u "$u:$P" -H 'OCS-APIRequest: true' "$@"; }
pf(){ # user path depth
dav $1 -X PROPFIND -H "Depth: ${3:-1}" "$B/remote.php/dav/files/$1/$2" --data '<?xml version="1.0"?><d:propfind xmlns:d="DAV:" xmlns:oc="http://owncloud.org/ns" xmlns:nc="http://nextcloud.org/ns"><d:prop><d:getetag/><oc:fileid/><oc:owner-id/><nc:share-types/><d:getlastmodified/></d:prop></d:propfind>'; }
pfs(){ pf "$@" | python3 -c '
import sys,xml.etree.ElementTree as E
ns={"d":"DAV:","oc":"http://owncloud.org/ns"}
for r in E.parse(sys.stdin).getroot().findall("d:response",ns):
  h=r.find("d:href",ns).text; e=r.find(".//d:getetag",ns); f=r.find(".//oc:fileid",ns)
  print(h.split("/files/",1)[1], f.text if f is not None else "-", e.text if e is not None else "-")'; }
