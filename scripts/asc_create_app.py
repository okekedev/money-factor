#!/usr/bin/env python3
"""
Create the LeaseAPR App Store Connect record.

Requires the bundle ID `com.christianokeke.LeaseAPR` to already be registered
in Apple Developer (Identifiers). Idempotent: if the app already exists, prints
its id and exits.

Run once after the App ID is registered.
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
API       = "https://api.appstoreconnect.apple.com"

BUNDLE_ID         = "com.christianokeke.LeaseAPR"
APP_NAME          = "Money Factor: Lease & Loan"
SKU               = "LEASEAPR2026"
PRIMARY_LOCALE    = "en-US"


def token() -> str:
    pem = P8_PATH.read_text()
    now = int(time.time())
    return jwt.encode(
        {"iss": ISSUER_ID, "iat": now, "exp": now + 60 * 15, "aud": "appstoreconnect-v1"},
        pem, algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"},
    )


def call(method: str, path: str, tok: str, body=None):
    url = API + path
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
        err = e.read().decode("utf-8", "replace")
        print(f"  HTTP {e.code} {method} {url}")
        try:
            for entry in json.loads(err).get("errors", []):
                print(f"    {entry.get('title')} · {entry.get('detail')}")
        except Exception:
            print(f"    {err}")
        raise


def find_app(tok: str):
    data = call("GET", "/v1/apps?limit=200&fields[apps]=bundleId,name,sku", tok)
    for a in data.get("data", []):
        if a["attributes"]["bundleId"] == BUNDLE_ID:
            return a
    return None


def find_bundle_id_resource(tok: str):
    """Look up the BundleIds resource id — needed to associate with the App."""
    data = call(
        "GET",
        "/v1/bundleIds?limit=200&filter[identifier]=" + BUNDLE_ID,
        tok,
    )
    rows = data.get("data", [])
    return rows[0]["id"] if rows else None


def create_app(tok: str):
    print(f"Creating app: {APP_NAME!r} ({BUNDLE_ID})")
    body = {
        "data": {
            "type": "apps",
            "attributes": {
                "name": APP_NAME,
                "sku": SKU,
                "primaryLocale": PRIMARY_LOCALE,
                "bundleId": BUNDLE_ID,
            },
        }
    }
    resp = call("POST", "/v1/apps", tok, body=body)
    return resp["data"]


def main() -> int:
    if not P8_PATH.exists():
        print(f"FAIL: .p8 not found at {P8_PATH}")
        return 1
    tok = token()

    existing = find_app(tok)
    if existing:
        print(f"Already exists. App ID: {existing['id']}")
        print(f"  name: {existing['attributes']['name']}")
        print(f"  sku: {existing['attributes']['sku']}")
        return 0

    bundle_resource = find_bundle_id_resource(tok)
    if not bundle_resource:
        print(f"FAIL: Bundle ID {BUNDLE_ID} not registered yet in Apple Developer.")
        print("      Visit https://developer.apple.com/account/resources/identifiers/list")
        return 2

    created = create_app(tok)
    print(f"✓ Created. App ID: {created['id']}")
    print(f"  Bundle: {created['attributes']['bundleId']}")
    print(f"  Name:   {created['attributes']['name']}")
    print(f"  SKU:    {created['attributes']['sku']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
