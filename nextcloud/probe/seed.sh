#!/usr/bin/env bash
# Rebuilds the throwaway Nextcloud used to probe the bridge design and seeds the fixture:
# users alice, bob, carol, dave, sync; groups finance, legal; folder shares; one team folder with ACL rules;
# and the prototype app enabled. Usage: ./seed.sh   (then: . ./nc.sh and use dav/ocs/pf/pfs)
set -euo pipefail
NAME=${NAME:-nc-probe}
PORT=${PORT:-18080}
VERSION=${VERSION:-31-apache}
HERE=$(cd "$(dirname "$0")" && pwd)
P='Xk9#vLq2-pW7z'
B=http://localhost:$PORT

docker rm -f -v "$NAME" >/dev/null 2>&1 || true
docker run -d --name "$NAME" -p "$PORT:80" -e SQLITE_DATABASE=nc \
  -e NEXTCLOUD_ADMIN_USER=admin -e NEXTCLOUD_ADMIN_PASSWORD="$P" \
  -e NEXTCLOUD_TRUSTED_DOMAINS=localhost "nextcloud:$VERSION" >/dev/null
until curl -s "$B/status.php" | grep -q '"installed":true'; do sleep 5; done

occ() { docker exec -u www-data "$NAME" php occ "$@"; }
dav() { u=$1; shift; curl -s -u "$u:$P" "$@"; }
ocs() { u=$1; shift; curl -s -u "$u:$P" -H 'OCS-APIRequest: true' "$@"; }

# A common password is rejected by the password policy, so every account uses $P.
for u in alice bob carol dave sync; do
  docker exec -u www-data -e OC_PASS="$P" "$NAME" php occ user:add --password-from-env "$u" >/dev/null
done
occ group:add finance >/dev/null; occ group:add legal >/dev/null
for u in bob dave sync; do occ group:adduser finance "$u"; done
occ group:adduser legal carol

# Personal folder of alice, shared with sync (user) and legal (group); one file shared with bob.
F=$B/remote.php/dav/files/alice
dav alice -X MKCOL "$F/Shared" -o /dev/null; dav alice -X MKCOL "$F/Shared/sub" -o /dev/null
echo hello > /tmp/probe-a.txt
dav alice -T /tmp/probe-a.txt "$F/Shared/sub/a.txt" -o /dev/null
dav alice -T /tmp/probe-a.txt "$F/Shared/b.txt" -o /dev/null
S=$B/ocs/v2.php/apps/files_sharing/api/v1/shares?format=json
ocs alice -X POST "$S" -d path=/Shared -d shareType=0 -d shareWith=sync -d permissions=1 -o /dev/null
ocs alice -X POST "$S" -d path=/Shared -d shareType=1 -d shareWith=legal -d permissions=1 -o /dev/null
ocs alice -X POST "$S" -d path=/Shared/b.txt -d shareType=0 -d shareWith=bob -d permissions=1 -o /dev/null

# Team folder with advanced ACL: finance read/write, legal read; rules on q3 deny finance, allow bob and dave.
occ app:install groupfolders >/dev/null
occ groupfolders:create Finance-Team >/dev/null
occ groupfolders:group 1 finance read write share delete >/dev/null
occ groupfolders:group 1 legal read >/dev/null
occ groupfolders:permissions 1 --enable >/dev/null
occ groupfolders:permissions 1 --manage-add --group admin >/dev/null
occ group:adduser finance admin
dav bob -X MKCOL "$B/remote.php/dav/files/bob/Finance-Team/q3" -o /dev/null
dav bob -T /tmp/probe-a.txt "$B/remote.php/dav/files/bob/Finance-Team/q3/old.txt" -o /dev/null
occ groupfolders:permissions 1 q3 --group finance -- -read >/dev/null
for u in admin bob dave; do occ groupfolders:permissions 1 q3 --user "$u" -- +read >/dev/null; done

# Prototype bridge app.
docker cp "$HERE/.." "$NAME:/var/www/html/custom_apps/contentlake"
docker exec "$NAME" sh -c 'rm -rf /var/www/html/custom_apps/contentlake/probe; chown -R www-data:www-data /var/www/html/custom_apps/contentlake'
occ app:enable contentlake

echo "Ready on $B. Accounts admin, alice, bob, carol, dave, sync; password in this script."
echo "Readers of a file: ocs admin \"$B/ocs/v2.php/apps/contentlake/api/v1/access/<fileId>?format=json\""
