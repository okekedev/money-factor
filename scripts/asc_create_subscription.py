#!/usr/bin/env python3
"""
Provisions the LeaseAPR monthly subscription in App Store Connect:

  1. Subscription group "LeaseAPR Plus"
  2. Subscription product com.christianokeke.LeaseAPR.monthly @ $2.99/month
  3. en-US localization (display name + description)
  4. USA price point at $2.99/month
  5. NO introductory offer — paywall bills immediately (per product spec)

Run after the App Store Connect app record exists and the Paid Apps
Agreement is signed. Idempotent: re-running skips already-created entities.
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

GROUP_REFERENCE   = "LeaseAPR Plus"
PRODUCT_ID        = "com.christianokeke.LeaseAPR.monthly"
PRODUCT_REFERENCE = "LeaseAPR Monthly"
DISPLAY_NAME      = "LeaseAPR Plus"
DESCRIPTION       = "Unlimited real APR calculations on any lease or loan."
SUBSCRIPTION_PERIOD = "ONE_MONTH"
REVIEW_NOTE       = (
    "Single auto-renewing monthly subscription. The paywall appears when the user "
    "taps Calculate / the locked APR field. Subscription billing is immediate — "
    "no introductory offer or free trial. Cancel anytime via iOS Settings."
)

PRICE_USD = "2.99"


def token() -> str:
    pem = P8_PATH.read_text()
    now = int(time.time())
    return jwt.encode(
        {"iss": ISSUER_ID, "iat": now, "exp": now + 60 * 15, "aud": "appstoreconnect-v1"},
        pem, algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"},
    )


def call(method: str, path: str, tok: str, body=None, *, raw_url=None):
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
        err = e.read().decode("utf-8", "replace")
        print(f"  HTTP {e.code} {method} {url}")
        try:
            for entry in json.loads(err).get("errors", []):
                print(f"    {entry.get('title')} · {entry.get('detail')}")
        except Exception:
            print(f"    {err}")
        raise


def find_app(tok: str) -> str:
    data = call("GET", "/v1/apps?limit=200&fields[apps]=bundleId,name", tok)
    for a in data["data"]:
        if a["attributes"]["bundleId"] == BUNDLE_ID:
            return a["id"]
    raise SystemExit(f"App {BUNDLE_ID} not found.")


def find_or_create_group(tok: str, app_id: str) -> str:
    data = call("GET", f"/v1/apps/{app_id}/subscriptionGroups?limit=50", tok)
    for g in data["data"]:
        if g["attributes"]["referenceName"] == GROUP_REFERENCE:
            return g["id"]
    created = call("POST", "/v1/subscriptionGroups", tok, body={
        "data": {
            "type": "subscriptionGroups",
            "attributes": {"referenceName": GROUP_REFERENCE},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
        }
    })
    return created["data"]["id"]


def ensure_group_localization(tok: str, group_id: str):
    existing = call("GET", f"/v1/subscriptionGroups/{group_id}/subscriptionGroupLocalizations", tok)
    for loc in existing["data"]:
        if loc["attributes"]["locale"] == "en-US":
            return
    call("POST", "/v1/subscriptionGroupLocalizations", tok, body={
        "data": {
            "type": "subscriptionGroupLocalizations",
            "attributes": {
                "name": GROUP_REFERENCE,
                "locale": "en-US",
            },
            "relationships": {
                "subscriptionGroup": {"data": {"type": "subscriptionGroups", "id": group_id}}
            }
        }
    })


def find_or_create_subscription(tok: str, group_id: str) -> str:
    existing = call("GET", f"/v1/subscriptionGroups/{group_id}/subscriptions?limit=50", tok)
    for s in existing["data"]:
        if s["attributes"]["productId"] == PRODUCT_ID:
            return s["id"]
    created = call("POST", "/v1/subscriptions", tok, body={
        "data": {
            "type": "subscriptions",
            "attributes": {
                "name": PRODUCT_REFERENCE,
                "productId": PRODUCT_ID,
                "subscriptionPeriod": SUBSCRIPTION_PERIOD,
                "familySharable": False,
                "reviewNote": REVIEW_NOTE,
            },
            "relationships": {
                "group": {"data": {"type": "subscriptionGroups", "id": group_id}},
            }
        }
    })
    return created["data"]["id"]


def ensure_subscription_localization(tok: str, sub_id: str):
    existing = call("GET", f"/v1/subscriptions/{sub_id}/subscriptionLocalizations", tok)
    for loc in existing["data"]:
        if loc["attributes"]["locale"] == "en-US":
            return
    call("POST", "/v1/subscriptionLocalizations", tok, body={
        "data": {
            "type": "subscriptionLocalizations",
            "attributes": {
                "name": DISPLAY_NAME,
                "description": DESCRIPTION,
                "locale": "en-US",
            },
            "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sub_id}}}
        }
    })


def find_price_point(tok: str, sub_id: str) -> str:
    url = (f"{API}/v1/subscriptions/{sub_id}/pricePoints"
           f"?filter[territory]=USA&limit=200")
    while url:
        data = call("GET", "", tok, raw_url=url)
        for pp in data["data"]:
            if pp["attributes"]["customerPrice"] == PRICE_USD:
                return pp["id"]
        url = data.get("links", {}).get("next")
    raise SystemExit(f"No USA price point at ${PRICE_USD}/month for {PRODUCT_ID}.")


def set_price(tok: str, sub_id: str, price_point_id: str):
    prices = call("GET", f"/v1/subscriptions/{sub_id}/prices?limit=50", tok)
    if prices["data"]:
        return
    from datetime import datetime, timezone, timedelta
    start_date = (datetime.now(timezone.utc) + timedelta(days=1)).strftime("%Y-%m-%d")
    call("POST", "/v1/subscriptionPrices", tok, body={
        "data": {
            "type": "subscriptionPrices",
            "attributes": {
                "startDate": start_date,
            },
            "relationships": {
                "subscription": {"data": {"type": "subscriptions", "id": sub_id}},
                "subscriptionPricePoint": {
                    "data": {"type": "subscriptionPricePoints", "id": price_point_id}
                },
                "territory": {"data": {"type": "territories", "id": "USA"}},
            }
        }
    })


def main() -> int:
    tok = token()

    print("Finding app…")
    app_id = find_app(tok)
    print(f"  app id={app_id}")

    print("Subscription group…")
    group_id = find_or_create_group(tok, app_id)
    print(f"  group id={group_id}")
    ensure_group_localization(tok, group_id)

    print("Subscription product…")
    sub_id = find_or_create_subscription(tok, group_id)
    print(f"  sub id={sub_id}")
    ensure_subscription_localization(tok, sub_id)

    print("Price point…")
    price_id = find_price_point(tok, sub_id)
    print(f"  price point id={price_id}  ({PRICE_USD} USD)")
    set_price(tok, sub_id, price_id)

    print()
    print("Done.")
    print(f"Subscription provisioned: {PRODUCT_ID}  @ ${PRICE_USD}/month  (no intro offer).")
    print("Next: upload a paywall review screenshot and submit for review.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
