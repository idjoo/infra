"""Keep Ani-Sync limited to what is tagged `anime` in Jellyfin.

Ani-Sync 4.7 can only skip items carrying `jas-ignore` (its "only tagged" mode is unreleased),
and anime shares the Series/Movies libraries with everything else. So every series and movie
without an `anime` tag gets `jas-ignore`, and anything tagged `anime` has it removed.
"""

import json
import os
import urllib.request

BASE = os.environ["JELLYFIN_URL"].rstrip("/")
HEADERS = {
    "Authorization": f'MediaBrowser Token="{os.environ["JELLYFIN_API_KEY"]}"',
    "Content-Type": "application/json",
}
ANIME, IGNORE = "anime", "jas-ignore"


def call(path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(BASE + path, data=data, headers=HEADERS, method="POST" if data else "GET")
    with urllib.request.urlopen(req, timeout=60) as resp:
        raw = resp.read()
    return json.loads(raw) if raw else None


user = next(u for u in call("/Users") if u["Policy"]["IsAdministrator"])["Id"]
items = call("/Items?recursive=true&includeItemTypes=Series,Movie&fields=Tags")["Items"]

for summary in items:
    tags = summary.get("Tags") or []
    lowered = {t.lower() for t in tags}
    is_anime = ANIME in lowered
    if is_anime == (IGNORE not in lowered):
        continue  # already right
    item = call(f"/Users/{user}/Items/{summary['Id']}")
    if is_anime:
        item["Tags"] = [t for t in item.get("Tags") or [] if t.lower() != IGNORE]
    else:
        item["Tags"] = (item.get("Tags") or []) + [IGNORE]
    call(f"/Items/{summary['Id']}", item)
    print(f"{'unignored' if is_anime else 'ignored'}: {item['Name']}")
