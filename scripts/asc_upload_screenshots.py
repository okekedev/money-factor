#!/usr/bin/env python3
"""Upload App Store screenshots to the iPhone 6.9" display slot
(APP_IPHONE_67 — accepts 1290×2796 and 1320×2868).

Reads PNGs from deployment/screenshots/iphone/ in lexical order. Run
after capturing them via simctl on iPhone 17 Pro Max simulator."""
import hashlib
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

DISPLAY_TYPE = "APP_IPHONE_67"

REPO_ROOT = Path(__file__).resolve().parent.parent
SCREENSHOT_DIR = REPO_ROOT / "deployment" / "screenshots" / "iphone"


def token() -> str:
    pem = P8_PATH.read_text()
    now = int(time.time())
    return jwt.encode(
        {"iss": ISSUER_ID, "iat": now, "exp": now + 60 * 15, "aud": "appstoreconnect-v1"},
        pem, algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"},
    )


def call(method, path, tok, body=None, raw_url=None):
    url = raw_url or (API + path)
    data = None
    headers = {"Authorization": f"Bearer {tok}"}
    if body is not None:
        data = json.dumps(body).encode()
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req) as r:
            txt = r.read()
            return json.loads(txt) if txt else {}
    except urllib.error.HTTPError as e:
        body_text = e.read().decode("utf-8", "replace")
        print(f"  HTTP {e.code} {method} {url}\n  {body_text}")
        raise


def find_app(tok):
    data = call("GET", "/v1/apps?limit=200&fields[apps]=bundleId,name", tok)
    for a in data["data"]:
        if a["attributes"]["bundleId"] == BUNDLE_ID:
            return a["id"]
    raise SystemExit(f"No app for {BUNDLE_ID}")


def find_editable_version(tok, app_id):
    data = call(
        "GET",
        f"/v1/apps/{app_id}/appStoreVersions?limit=10&fields[appStoreVersions]=versionString,appStoreState",
        tok,
    )
    editable = {"PREPARE_FOR_SUBMISSION", "WAITING_FOR_REVIEW", "DEVELOPER_REJECTED",
                "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
    for v in data["data"]:
        if v["attributes"]["appStoreState"] in editable:
            print(f"  version={v['id']} state={v['attributes']['appStoreState']} v={v['attributes']['versionString']}")
            return v["id"]
    raise SystemExit("No editable AppStoreVersion. Create one in ASC first.")


def find_en_us_localization(tok, version_id):
    data = call("GET", f"/v1/appStoreVersions/{version_id}/appStoreVersionLocalizations?limit=50", tok)
    for loc in data["data"]:
        if loc["attributes"]["locale"] == "en-US":
            return loc["id"]
    raise SystemExit("No en-US localization.")


def get_or_create_set(tok, loc_id):
    data = call("GET", f"/v1/appStoreVersionLocalizations/{loc_id}/appScreenshotSets?limit=50", tok)
    for s in data["data"]:
        if s["attributes"]["screenshotDisplayType"] == DISPLAY_TYPE:
            return s["id"]
    created = call("POST", "/v1/appScreenshotSets", tok, body={
        "data": {
            "type": "appScreenshotSets",
            "attributes": {"screenshotDisplayType": DISPLAY_TYPE},
            "relationships": {
                "appStoreVersionLocalization": {
                    "data": {"type": "appStoreVersionLocalizations", "id": loc_id}
                }
            }
        }
    })
    return created["data"]["id"]


def upload_screenshot(tok, set_id, path: Path):
    raw = path.read_bytes()
    size = len(raw)
    print(f"  → {path.name} ({size} bytes)")
    reservation = call("POST", "/v1/appScreenshots", tok, body={
        "data": {
            "type": "appScreenshots",
            "attributes": {"fileName": path.name, "fileSize": size},
            "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}
        }
    })
    screenshot_id = reservation["data"]["id"]
    ops = reservation["data"]["attributes"]["uploadOperations"]
    for op in ops:
        chunk = raw[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], data=chunk, method=op["method"])
        for h in op.get("requestHeaders", []):
            req.add_header(h["name"], h["value"])
        urllib.request.urlopen(req).read()
    md5 = hashlib.md5(raw).hexdigest()
    call("PATCH", f"/v1/appScreenshots/{screenshot_id}", tok, body={
        "data": {
            "type": "appScreenshots",
            "id": screenshot_id,
            "attributes": {"uploaded": True, "sourceFileChecksum": md5}
        }
    })
    print(f"    ✓ committed id={screenshot_id}")


def main():
    tok = token()
    print("Finding app…")
    app_id = find_app(tok)
    print(f"  app id={app_id}")
    print("Finding editable version…")
    version_id = find_editable_version(tok, app_id)
    print("Finding en-US localization…")
    loc_id = find_en_us_localization(tok, version_id)
    print(f"  loc id={loc_id}")
    print(f"Resolving screenshot set for {DISPLAY_TYPE}…")
    set_id = get_or_create_set(tok, loc_id)
    print(f"  set id={set_id}")

    pngs = sorted(SCREENSHOT_DIR.glob("*.png"))
    if not pngs:
        raise SystemExit(f"No PNGs in {SCREENSHOT_DIR}")
    print(f"Uploading {len(pngs)} screenshots…")
    for path in pngs:
        upload_screenshot(tok, set_id, path)
    print("Done.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
