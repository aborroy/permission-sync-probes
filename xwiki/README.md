# XWiki probe

A probe, not the product. It answers the design questions for an XWiki connector for App for OpenArch:
who can read a page, whether the REST API exposes the rights rules, and which changes the
`/modifications` resource reports. It uses the REST API only, with no XWiki extension installed.

## What is here

- `probe/seed.sh`: starts `xwiki:18.4.8-postgres-tomcat` as `xw-probe` (PostgreSQL in `xw-probe-db`) on port
  18081, enables `superadmin`, skips the flavor wizard, and seeds users, groups, space rights and page rights.
  `FLAVOR=1 ./probe/seed.sh` first installs XWiki Standard through the REST jobs API (`probe/install-flavor.xml`, about 1.5 min).
  `VERSION=17.10.14-postgres-tomcat ./probe/seed.sh` for another XWiki version.
- `probe/xw.sh`: shell helpers (`xw`, `xml`, `pg`, `put_page`, `add_obj`, `can`). Source it after seeding.
- `probe/questions.sh`: prints the rights matrix, reads the rights objects as different users, makes six
  changes and shows what `/modifications` reports. It changes the fixture, so reseed before running it again.

## Run

```bash
./probe/seed.sh
./probe/questions.sh
docker rm -f -v xw-probe xw-probe-db && docker network rm xw-probe   # when done
```

The REST root is `http://localhost:18081/rest` (the image deploys XWiki in the ROOT context).

## Fixture

| Principal | Membership |
| --- | --- |
| Group Finance | bob, dave, sync |
| Group Legal | carol |
| Group Staff | group Finance, alice |
| Group XWikiAdminGroup | sync (admin right at wiki level) |

| Page | Rules |
| --- | --- |
| Public.WebHome | none |
| Finance.* | space: allow view, edit to Finance |
| Finance.Q3 | page: deny view to Finance, allow view to bob and dave |
| Finance.Reports.Annual | nested space, no own rules |
| Legal.Contract | space: allow view, edit to Legal |
| Staff.WebHome | space: allow view, edit to Staff |

## Results (XWiki 18.4.8, 2026-11-10)

Rights matrix, 200 = can view, 401 = cannot:

| Page | guest | alice | bob | carol | dave | sync |
| --- | --- | --- | --- | --- | --- | --- |
| Public.WebHome | 200 | 200 | 200 | 200 | 200 | 200 |
| Finance.Budget | 401 | 401 | 200 | 401 | 200 | 200 |
| Finance.Q3 | 401 | 401 | 200 | 401 | 200 | 200 |
| Finance.Reports.Annual | 401 | 401 | 200 | 401 | 200 | 200 |
| Legal.Contract | 401 | 401 | 401 | 200 | 401 | 200 |
| Staff.WebHome | 401 | 200 | 200 | 401 | 200 | 200 |

What this shows:

- No rule means everyone can view, guests included.
- An allow view rule for one group denies view to everyone else at that level (Finance, Legal, Staff spaces).
- A deny rule for one principal does not restrict others: after a page deny for XWikiGuest, Public.WebHome
  is still open to every user.
- User rules beat group rules: on Finance.Q3 the page deny for Finance loses to the user allow for bob and
  dave. Every Finance member is either allowed by name or an admin, so the fixture does not test a page rule
  against a space rule on its own.
- Nested spaces inherit, and nested groups work: bob and dave view Staff.WebHome through Finance.
- Admin right overrides page denies: sync is in Finance but views Finance.Q3.

Rights rules over REST:

- `objects/XWiki.XWikiRights` and `objects/XWiki.XWikiGlobalRights` return the raw rules to any caller who
  can view the page (bob reads the rules of Finance.Q3). The connector account, as admin, reads them all.
- Group pages (`XWiki.Finance` with `XWiki.XWikiGroups`) are readable by every user.
- `?checkRight=view` answers only for the calling user. A denied caller gets 401 before any answer.
- No REST resource lists the readers of a page.
- User password properties come back empty over REST.

`/modifications?date=t`:

- Reports page edits, attachment deletes (as a new page version), and rights or group changes (as new
  versions of the page that holds the object: the page, `WebPreferences`, `XWikiPreferences` or the group page).
- Does NOT report page deletes. A deleted page returns 404 to callers who can view its space, and 401 to
  others.
- Returns only page id, version and modifier. The connector must diff the objects to know that rights changed.
- Is filtered by the caller's view right: bob does not see the change to `Legal.WebPreferences`.

With XWiki Standard (`FLAVOR=1 ./seed.sh`, same version), steps 1 to 4 give the same results.
Step 5, `/rest/notifications` (`useUserPreferences=false`, own, minor and system events on):

- Reports `create`, `update` and `delete` events, also for restricted pages, when the request passes
  `userId`. Events are filtered by the view right of the `userId` user (and of the caller).
- Without `userId`, the filter runs as guest: only pages that guests can view are reported, even for an admin
  caller. Source: `DefaultParametrizedNotificationManager.isAllowed()` calls
  `hasAccess(Right.VIEW, parameters.user, document)`, and `parameters.user` is null when `userId` is empty.
- With `userId=xwiki:XWiki.sync`, `sync` (or `superadmin`) gets the create and delete of `Finance.N6Restricted`.
  `bob` (Finance) gets them with his own `userId`; `alice` (not in Finance) does not.
- So a connector can read page deletes from notifications, with `userId` set to its own admin account.
  This needs the notifications application (XWiki Standard), and `/modifications` still reports no deletes.

## What it means for the connector

- Content, attachments and versions: REST is enough.
- Change feed: `/modifications` polling works for edits. Deletes come from `/rest/notifications` with the
  connector account as `userId` (XWiki Standard), or from a full reconciliation.
- Readers: REST gives the raw rules, so the connector would have to rebuild the XWiki rights rules above
  (levels, allow and deny, user over group, nested groups, admin). A small XWiki extension (Java) that uses
  the XWiki authorization API is the safer way. This is the same bridge pattern as the Nextcloud connector.
- A rule change on `WebPreferences`, `XWikiPreferences` or a group page changes the readers of many pages.
  The connector must recompute the readers of the whole subtree or of every page that names the group.

## Not checked yet

- Page rename and move, translations, hidden pages, subwikis.
- How long notifications keep events (retention), and the Solr events core.
