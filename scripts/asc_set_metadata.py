#!/usr/bin/env python3
"""Push App Store Connect metadata for LeaseAPR (Money Factor).

App-level (en-US):  Name, Subtitle, Privacy URL, Primary Category
Version-level (en-US): Description, Promo, Keywords, Support URL,
                       Marketing URL, What's New

All copy is read from deployment/metadata/*.txt so those files are the
single source of truth.
"""
import json
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

import jwt

KEY_ID    = "V8FBWK55MT"
ISSUER_ID = "196f43aa-4520-4178-a7df-68db3cf7ee76"
P8_PATH   = Path.home() / ".appstoreconnect/private_keys" / f"AuthKey_{KEY_ID}.p8"
BUNDLE_ID = "com.christianokeke.LeaseAPR"
API       = "https://api.appstoreconnect.apple.com"

REPO_ROOT = Path(__file__).resolve().parent.parent
META = REPO_ROOT / "deployment" / "metadata"

def read(name: str) -> str:
    return (META / name).read_text().strip()

NAME             = read("app-store-title.txt")
SUBTITLE         = read("subtitle.txt")
DESCRIPTION      = read("description.txt")
KEYWORDS         = read("keywords.txt")
PROMO            = read("promotional-text.txt")
WHATS_NEW        = read("whats-new.txt")

PRIVACY_URL      = "https://okekedev.github.io/LeaseAPR/privacy.html"
SUPPORT_URL      = "https://okekedev.github.io/LeaseAPR/support.html"
MARKETING_URL    = "https://okekedev.github.io/LeaseAPR/"
PRIMARY_CATEGORY = "FINANCE"


def token() -> str:
    pem = P8_PATH.read_text()
    now = int(time.time())
    return jwt.encode(
        {"iss": ISSUER_ID, "iat": now, "exp": now + 60 * 15, "aud": "appstoreconnect-v1"},
        pem, algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"},
    )


def call(method, path, tok, body=None):
    url = API + path
    data = json.dumps(body).encode() if body is not None else None
    headers = {"Authorization": f"Bearer {tok}"}
    if data:
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req) as r:
            txt = r.read()
            return json.loads(txt) if txt else {}
    except urllib.error.HTTPError as e:
        err = e.read().decode("utf-8", "replace")
        print(f"  HTTP {e.code} {method} {url}")
        try:
            for entry in json.loads(err).get("errors", []):
                print(f"    {entry.get('title')} · {entry.get('detail')}")
        except Exception:
            print(f"    {err}")
        raise


def find_app(tok) -> str:
    data = call("GET", "/v1/apps?limit=200&fields[apps]=bundleId", tok)
    return next(a["id"] for a in data["data"] if a["attributes"]["bundleId"] == BUNDLE_ID)


def app_info_localization(tok, app_id):
    infos = call("GET", f"/v1/apps/{app_id}/appInfos?limit=10", tok)
    info = next(
        (i for i in infos["data"] if i["attributes"]["state"]
         in {"PREPARE_FOR_SUBMISSION", "WAITING_FOR_REVIEW", "DEVELOPER_REJECTED",
             "REJECTED", "METADATA_REJECTED"}),
        infos["data"][0],
    )
    info_id = info["id"]
    locs = call("GET", f"/v1/appInfos/{info_id}/appInfoLocalizations?limit=50", tok)
    en = next(l for l in locs["data"] if l["attributes"]["locale"] == "en-US")
    return info_id, en["id"]


def version_localization(tok, app_id):
    versions = call("GET",
        f"/v1/apps/{app_id}/appStoreVersions?limit=10&fields[appStoreVersions]=appStoreState,versionString",
        tok)
    editable_states = {"PREPARE_FOR_SUBMISSION", "WAITING_FOR_REVIEW",
                       "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED",
                       "INVALID_BINARY"}
    candidates = [v for v in versions["data"] if v["attributes"]["appStoreState"] in editable_states]
    if not candidates:
        raise SystemExit("No editable AppStoreVersion. Create one in ASC first.")
    v = candidates[0]
    locs = call("GET", f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations?limit=50", tok)
    en = next(l for l in locs["data"] if l["attributes"]["locale"] == "en-US")
    return en["id"]


def set_app_info_loc(tok, loc_id):
    call("PATCH", f"/v1/appInfoLocalizations/{loc_id}", tok, body={
        "data": {
            "type": "appInfoLocalizations", "id": loc_id,
            "attributes": {
                "name": NAME,
                "subtitle": SUBTITLE,
                "privacyPolicyUrl": PRIVACY_URL,
            }
        }
    })


def set_primary_category(tok, app_info_id):
    call("PATCH", f"/v1/appInfos/{app_info_id}", tok, body={
        "data": {
            "type": "appInfos", "id": app_info_id,
            "relationships": {
                "primaryCategory": {"data": {"type": "appCategories", "id": PRIMARY_CATEGORY}}
            }
        }
    })


def set_version_loc(tok, loc_id):
    # whatsNew is locked until a build is attached (1.0 first submission).
    call("PATCH", f"/v1/appStoreVersionLocalizations/{loc_id}", tok, body={
        "data": {
            "type": "appStoreVersionLocalizations", "id": loc_id,
            "attributes": {
                "description": DESCRIPTION,
                "keywords": KEYWORDS,
                "marketingUrl": MARKETING_URL,
                "promotionalText": PROMO,
                "supportUrl": SUPPORT_URL,
            }
        }
    })


def main():
    tok = token()
    print("Finding app…")
    app_id = find_app(tok)
    print(f"  app id={app_id}")

    print("App-level info + en-US localization…")
    info_id, loc_id = app_info_localization(tok, app_id)
    set_app_info_loc(tok, loc_id)
    set_primary_category(tok, info_id)
    print(f"  ✓ name={NAME!r} subtitle={SUBTITLE!r} category={PRIMARY_CATEGORY}")

    print("Version-level en-US localization…")
    vloc = version_localization(tok, app_id)
    set_version_loc(tok, vloc)
    print(f"  ✓ description ({len(DESCRIPTION)} chars), promo ({len(PROMO)} chars), keywords ({len(KEYWORDS)} chars)")
    print(f"  ✓ support={SUPPORT_URL}")
    print(f"  ✓ marketing={MARKETING_URL}")
    print()
    print("Done.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
