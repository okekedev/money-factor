#!/usr/bin/env python3
"""Sets Copyright on the editable AppStoreVersion and the App Review
Contact Information (AppStoreReviewDetail). Both are required before
submission. Notes read from deployment/metadata/review-notes.txt."""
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
REVIEW_NOTES = (REPO_ROOT / "deployment" / "metadata" / "review-notes.txt").read_text().strip()

COPYRIGHT = "© 2026 Okeke LLC"

CONTACT_FIRST = "Christian"
CONTACT_LAST  = "Okeke"
CONTACT_PHONE = "9403376016"
CONTACT_EMAIL = "contact@okeke.us"
DEMO_REQUIRED = False


def token() -> str:
    pem = P8_PATH.read_text()
    now = int(time.time())
    return jwt.encode(
        {"iss": ISSUER_ID, "iat": now, "exp": now + 60 * 15, "aud": "appstoreconnect-v1"},
        pem, algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"},
    )


def call(method, path, tok, body=None):
    url = API + path
    data = json.dumps(body).encode() if body else None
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


def find_app(tok):
    data = call("GET", "/v1/apps?limit=200&fields[apps]=bundleId", tok)
    return next(a["id"] for a in data["data"] if a["attributes"]["bundleId"] == BUNDLE_ID)


def editable_version(tok, app_id):
    versions = call("GET", f"/v1/apps/{app_id}/appStoreVersions?limit=10", tok)
    editable = {"PREPARE_FOR_SUBMISSION", "WAITING_FOR_REVIEW", "DEVELOPER_REJECTED",
                "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
    candidates = [v for v in versions["data"] if v["attributes"]["appStoreState"] in editable]
    if not candidates:
        raise SystemExit("No editable AppStoreVersion. Create one in ASC first.")
    return candidates[0]["id"]


def set_copyright(tok, ver_id):
    call("PATCH", f"/v1/appStoreVersions/{ver_id}", tok, body={
        "data": {
            "type": "appStoreVersions",
            "id": ver_id,
            "attributes": {"copyright": COPYRIGHT},
        }
    })


def upsert_review_detail(tok, ver_id):
    related = call("GET", f"/v1/appStoreVersions/{ver_id}/appStoreReviewDetail", tok)
    body_attrs = {
        "contactFirstName": CONTACT_FIRST,
        "contactLastName": CONTACT_LAST,
        "contactPhone": CONTACT_PHONE,
        "contactEmail": CONTACT_EMAIL,
        "demoAccountRequired": DEMO_REQUIRED,
        "notes": REVIEW_NOTES,
    }
    if related.get("data"):
        detail_id = related["data"]["id"]
        call("PATCH", f"/v1/appStoreReviewDetails/{detail_id}", tok, body={
            "data": {
                "type": "appStoreReviewDetails",
                "id": detail_id,
                "attributes": body_attrs,
            }
        })
    else:
        call("POST", "/v1/appStoreReviewDetails", tok, body={
            "data": {
                "type": "appStoreReviewDetails",
                "attributes": body_attrs,
                "relationships": {
                    "appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver_id}}
                }
            }
        })


def main():
    tok = token()
    print("Finding app + version…")
    app_id = find_app(tok)
    ver_id = editable_version(tok, app_id)
    print(f"  app={app_id}  version={ver_id}")

    print("Setting copyright…")
    set_copyright(tok, ver_id)
    print(f"  ✓ copyright={COPYRIGHT!r}")

    print("Setting App Review contact information…")
    upsert_review_detail(tok, ver_id)
    print(f"  ✓ {CONTACT_FIRST} {CONTACT_LAST}  {CONTACT_PHONE}  {CONTACT_EMAIL}")

    print()
    print("Done.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
