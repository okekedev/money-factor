#!/usr/bin/env python3
"""Delete all existing screenshots on the iPhone 6.9" slot so we can
re-upload a fresh set without dupes."""
import json
import sys
import time
import urllib.request
from pathlib import Path

import jwt

KEY_ID    = "V8FBWK55MT"
ISSUER_ID = "196f43aa-4520-4178-a7df-68db3cf7ee76"
P8_PATH   = Path.home() / ".appstoreconnect/private_keys" / f"AuthKey_{KEY_ID}.p8"
BUNDLE_ID = "com.christianokeke.LeaseAPR"
API       = "https://api.appstoreconnect.apple.com"
DISPLAY_TYPE = "APP_IPHONE_67"

def token() -> str:
    pem = P8_PATH.read_text()
    now = int(time.time())
    return jwt.encode(
        {"iss": ISSUER_ID, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"},
        pem, algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"},
    )

def req(method, path, tok):
    r = urllib.request.Request(API + path, method=method,
                                headers={"Authorization": f"Bearer {tok}"})
    with urllib.request.urlopen(r) as resp:
        txt = resp.read()
        return json.loads(txt) if txt else {}

def main():
    tok = token()
    apps = req("GET", "/v1/apps?limit=200&fields[apps]=bundleId", tok)
    app_id = next(a["id"] for a in apps["data"] if a["attributes"]["bundleId"] == BUNDLE_ID)
    versions = req("GET", f"/v1/apps/{app_id}/appStoreVersions?limit=10&fields[appStoreVersions]=appStoreState", tok)
    editable = {"PREPARE_FOR_SUBMISSION", "WAITING_FOR_REVIEW", "DEVELOPER_REJECTED",
                "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
    ver_id = next(v["id"] for v in versions["data"] if v["attributes"]["appStoreState"] in editable)
    locs = req("GET", f"/v1/appStoreVersions/{ver_id}/appStoreVersionLocalizations?limit=50", tok)
    loc_id = next(l["id"] for l in locs["data"] if l["attributes"]["locale"] == "en-US")
    sets = req("GET", f"/v1/appStoreVersionLocalizations/{loc_id}/appScreenshotSets?limit=50", tok)
    for s in sets["data"]:
        if s["attributes"]["screenshotDisplayType"] != DISPLAY_TYPE:
            continue
        shots = req("GET", f"/v1/appScreenshotSets/{s['id']}/appScreenshots?limit=50", tok)
        for ss in shots["data"]:
            print(f"  deleting {ss['id']}")
            req("DELETE", f"/v1/appScreenshots/{ss['id']}", tok)
    print("Done.")

if __name__ == "__main__":
    sys.exit(main())
