# Nextcloud bridge probe

A probe, not a product. It shows that a small Nextcloud app can give an admin caller the exact readers of a
file and every change that matters, with file ids. It was written to design a Nextcloud connector for App for
OpenArch.

## What is here

- `appinfo/`, `lib/`: app id `contentlake`, Nextcloud 31.
  - `GET /ocs/v2.php/apps/contentlake/api/v1/access/{fileId}`: candidate readers (mount cache, share
    access list of the owner's node, team folder group members), each checked with `isReadable()`.
  - `GET /ocs/v2.php/apps/contentlake/api/v1/browse?user=&path=`: lists any user's folder.
  - `ChangeListener` appends every node, share, group membership and groupfolders audit event to
    `/tmp/cl-changes.jsonl` inside the container.
- `probe/seed.sh`: starts `nextcloud:31-apache` as `nc-probe` on port 18080, seeds users, groups, shares and
  a team folder with ACL rules, and enables this app. `VERSION=32-apache ./probe/seed.sh` for Nextcloud 32.
- `probe/nc.sh`: shell helpers (`dav`, `ocs`, `pf`, `pfs`) used for the probes. Source it after seeding.

## Run

```bash
./probe/seed.sh
. ./probe/nc.sh
ocs admin "$B/ocs/v2.php/apps/contentlake/api/v1/access/<fileId>?format=json"
docker exec nc-probe cat /tmp/cl-changes.jsonl
docker rm -f -v nc-probe   # when done
```

After editing PHP in a running container, run `docker exec nc-probe apachectl -k graceful`, or opcache
keeps serving the old code.

## Known limits of the prototype

- `access` returns users only. The product returns groups outside ACL rule subtrees.
- Events go to a file, not a queue table, and are not scoped to selected roots.
- `IRootFolder::getFirstNodeById` returned null in an admin OCS request, so the node is resolved through a
  candidate user's folder.
