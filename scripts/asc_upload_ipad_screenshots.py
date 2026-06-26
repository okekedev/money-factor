#!/usr/bin/env python3
"""Upload 13-inch iPad screenshots (APP_IPAD_PRO_3GEN_129 slot, 2064×2752).
Mirrors asc_upload_screenshots.py but targets the iPad display type and
reads from deployment/screenshots/ipad/."""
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

DISPLAY_TYPE = "APP_IPAD_PRO_3GEN_129"  # 13" iPad: 2064×2752

REPO_ROOT = Path(__file__).resolve().parent.parent
SCREENSHOT_DIR = REPO_ROOT / "deployment" / "screenshots" / "ipad"


def token() -> str:
    pem = P8_PATH.read_text()
    now = int(time.time())
    return jwt.encode(
        {"iss": ISSUER_ID, "iat": now, "exp": now + 60 * 15, "aud": "appstoreconnect-v1"},
        pem, algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"},
    )


def call(method, path, tok, body=None):
    data = json.dumps(body).encode() if body is not None else None
    headers = {"Authorization": f"Bearer {tok}"}
    if data:
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(API + path, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req) as r:
            txt = r.read()
            return json.loads(txt) if txt else {}
    except urllib.error.HTTPError as e:
        print(f"  HTTP {e.code} {method} {path}\n  {e.read().decode()[:300]}")
        raise


def find_app(tok):
    data = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE_ID}&limit=1&fields[apps]=bundleId", tok)
    return data["data"][0]["id"]


def find_editable_version(tok, app_id):
    data = call("GET",
        f"/v1/apps/{app_id}/appStoreVersions?limit=10&fields[appStoreVersions]=appStoreState", tok)
    editable = {"PREPARE_FOR_SUBMISSION", "WAITING_FOR_REVIEW", "DEVELOPER_REJECTED",
                "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
    for v in data["data"]:
        if v["attributes"]["appStoreState"] in editable:
            return v["id"]
    raise SystemExit("No editable AppStoreVersion.")


def find_en_us_loc(tok, version_id):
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


def upload(tok, set_id, path: Path):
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
    ss_id = reservation["data"]["id"]
    for op in reservation["data"]["attributes"]["uploadOperations"]:
        chunk = raw[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], data=chunk, method=op["method"])
        for h in op.get("requestHeaders", []):
            req.add_header(h["name"], h["value"])
        urllib.request.urlopen(req).read()
    md5 = hashlib.md5(raw).hexdigest()
    call("PATCH", f"/v1/appScreenshots/{ss_id}", tok, body={
        "data": {
            "type": "appScreenshots",
            "id": ss_id,
            "attributes": {"uploaded": True, "sourceFileChecksum": md5}
        }
    })
    print(f"    ✓ committed id={ss_id}")


def main():
    tok = token()
    app_id = find_app(tok)
    ver_id = find_editable_version(tok, app_id)
    loc_id = find_en_us_loc(tok, ver_id)
    set_id = get_or_create_set(tok, loc_id)
    print(f"iPad 13\" set id={set_id}")
    pngs = sorted(SCREENSHOT_DIR.glob("*.png"))
    if not pngs:
        raise SystemExit(f"No PNGs in {SCREENSHOT_DIR}")
    print(f"Uploading {len(pngs)} iPad screenshots…")
    for path in pngs:
        upload(tok, set_id, path)
    print("Done.")


if __name__ == "__main__":
    sys.exit(main())
