#!/usr/bin/env python3
"""End-to-end submit to App Review for LeaseAPR.

Steps (from ~/dev/Apple Developer/upload/README.md §15 update flow,
minus the IAP attachment dance since this is a paid-app-no-IAP build):

1. Wait until the latest build's processingState == VALID
2. PATCH /v1/builds/{id}  usesNonExemptEncryption=false
3. PATCH /v1/apps/{id}    contentRightsDeclaration=DOES_NOT_USE_THIRD_PARTY_CONTENT
4. PATCH /v1/appStoreVersions/{verId}/relationships/build → build id
5. POST  /v1/reviewSubmissions       platform=IOS, app relationship
6. POST  /v1/reviewSubmissionItems   submission + version relationships
7. PATCH /v1/reviewSubmissions/{subId} submitted=true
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


def token() -> str:
    pem = P8_PATH.read_text()
    now = int(time.time())
    return jwt.encode(
        {"iss": ISSUER_ID, "iat": now, "exp": now + 60 * 15, "aud": "appstoreconnect-v1"},
        pem, algorithm="ES256", headers={"kid": KEY_ID, "typ": "JWT"},
    )


def call(method, path, tok, body=None, *, raw_url=None):
    url = raw_url or (API + path)
    data = json.dumps(body).encode() if body is not None else None
    headers = {"Authorization": f"Bearer {tok}"}
    if data:
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req) as r:
            txt = r.read()
            # PATCH on relationship endpoints returns 204 + empty body.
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
    data = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE_ID}&limit=1&fields[apps]=bundleId,name", tok)
    return data["data"][0]["id"]


def editable_version(tok, app_id):
    data = call(
        "GET",
        f"/v1/apps/{app_id}/appStoreVersions?limit=10&fields[appStoreVersions]=appStoreState,versionString",
        tok,
    )
    editable = {"PREPARE_FOR_SUBMISSION", "WAITING_FOR_REVIEW", "DEVELOPER_REJECTED",
                "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
    for v in data["data"]:
        if v["attributes"]["appStoreState"] in editable:
            print(f"  version id={v['id']}  v={v['attributes']['versionString']}  state={v['attributes']['appStoreState']}")
            return v["id"]
    raise SystemExit("No editable AppStoreVersion.")


def latest_build(tok, app_id, *, wait_for_valid=True):
    """Find the highest-versionNumber build. Poll until VALID if needed."""
    for attempt in range(60):  # 30 min cap
        data = call(
            "GET",
            f"/v1/builds?filter[app]={app_id}&limit=10"
            f"&sort=-version"
            f"&fields[builds]=version,processingState,uploadedDate,usesNonExemptEncryption",
            tok,
        )
        if not data["data"]:
            raise SystemExit("No builds uploaded.")
        b = data["data"][0]
        state = b["attributes"]["processingState"]
        print(f"  [{attempt+1:02d}] build v={b['attributes']['version']}  state={state}")
        if state == "VALID":
            return b
        if not wait_for_valid:
            return b
        if state in {"FAILED", "INVALID"}:
            raise SystemExit(f"Build {b['attributes']['version']} processing FAILED.")
        time.sleep(30)
    raise SystemExit("Timed out waiting for build to become VALID.")


def set_export_compliance(tok, build_id):
    b = call("GET", f"/v1/builds/{build_id}?fields[builds]=usesNonExemptEncryption", tok)
    current = b["data"]["attributes"].get("usesNonExemptEncryption")
    if current is False:
        print("  (already set)")
        return
    call("PATCH", f"/v1/builds/{build_id}", tok, body={
        "data": {
            "type": "builds",
            "id": build_id,
            "attributes": {"usesNonExemptEncryption": False},
        }
    })


def set_content_rights(tok, app_id):
    a = call("GET", f"/v1/apps/{app_id}?fields[apps]=contentRightsDeclaration", tok)
    if a["data"]["attributes"].get("contentRightsDeclaration") == "DOES_NOT_USE_THIRD_PARTY_CONTENT":
        print("  (already set)")
        return
    call("PATCH", f"/v1/apps/{app_id}", tok, body={
        "data": {
            "type": "apps",
            "id": app_id,
            "attributes": {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"},
        }
    })


def fill_age_rating(tok, app_id):
    """For a calculator app: NONE/false on every content question."""
    infos = call("GET", f"/v1/apps/{app_id}/appInfos?limit=10", tok)
    editable = {"PREPARE_FOR_SUBMISSION", "WAITING_FOR_REVIEW", "DEVELOPER_REJECTED",
                "REJECTED", "METADATA_REJECTED"}
    info_id = next((i["id"] for i in infos["data"] if i["attributes"]["state"] in editable),
                    infos["data"][0]["id"])
    # The declaration entity has the same id as its parent appInfo per Apple's model.
    decl_id = info_id
    # Mix of enum (NONE/INFREQUENT/FREQUENT) and boolean fields. For a
    # calculator app every answer is "no/none/false".
    attrs = {
        # Frequency-enum fields
        "alcoholTobaccoOrDrugUseOrReferences": "NONE",
        "gamblingSimulated": "NONE",
        "horrorOrFearThemes": "NONE",
        "matureOrSuggestiveThemes": "NONE",
        "medicalOrTreatmentInformation": "NONE",
        "profanityOrCrudeHumor": "NONE",
        "sexualContentGraphicAndNudity": "NONE",
        "sexualContentOrNudity": "NONE",
        "violenceCartoonOrFantasy": "NONE",
        "violenceRealistic": "NONE",
        "violenceRealisticProlongedGraphicOrSadistic": "NONE",
        "contests": "NONE",
        "gunsOrOtherWeapons": "NONE",
        "ageAssurance": False,
        # Boolean fields — does the app contain/use X?
        "advertising": False,
        "gambling": False,
        "healthOrWellnessTopics": False,
        "lootBox": False,
        "messagingAndChat": False,
        "parentalControls": False,
        "unrestrictedWebAccess": False,
        "userGeneratedContent": False,
        # Special — no override / not applicable
        "ageRatingOverride": "NONE",
    }
    call("PATCH", f"/v1/ageRatingDeclarations/{decl_id}", tok, body={
        "data": {
            "type": "ageRatingDeclarations",
            "id": decl_id,
            "attributes": attrs,
        }
    })


def set_no_idfa(tok, version_id):
    v = call("GET", f"/v1/appStoreVersions/{version_id}?fields[appStoreVersions]=usesIdfa", tok)
    if v["data"]["attributes"].get("usesIdfa") is False:
        print("  (already set)")
        return
    call("PATCH", f"/v1/appStoreVersions/{version_id}", tok, body={
        "data": {
            "type": "appStoreVersions",
            "id": version_id,
            "attributes": {"usesIdfa": False},
        }
    })


def attach_build(tok, version_id, build_id):
    call("PATCH", f"/v1/appStoreVersions/{version_id}/relationships/build", tok, body={
        "data": {"type": "builds", "id": build_id}
    })


def find_or_create_submission(tok, app_id):
    """Reuse an in-progress submission if one exists; else POST."""
    data = call(
        "GET",
        f"/v1/apps/{app_id}/reviewSubmissions?limit=10&filter[state]=READY_FOR_REVIEW",
        tok,
    )
    if data.get("data"):
        sub = data["data"][0]
        print(f"  reusing existing reviewSubmission id={sub['id']}")
        return sub["id"]
    created = call("POST", "/v1/reviewSubmissions", tok, body={
        "data": {
            "type": "reviewSubmissions",
            "attributes": {"platform": "IOS"},
            "relationships": {
                "app": {"data": {"type": "apps", "id": app_id}}
            }
        }
    })
    print(f"  created reviewSubmission id={created['data']['id']}")
    return created["data"]["id"]


def add_version_item(tok, submission_id, version_id):
    items = call(
        "GET",
        f"/v1/reviewSubmissions/{submission_id}/items?limit=20",
        tok,
    )
    for item in items.get("data", []):
        rel = item.get("relationships", {}).get("appStoreVersion", {}).get("data")
        if rel and rel.get("id") == version_id:
            print(f"  version already attached as item id={item['id']}")
            return item["id"]
    created = call("POST", "/v1/reviewSubmissionItems", tok, body={
        "data": {
            "type": "reviewSubmissionItems",
            "relationships": {
                "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": submission_id}},
                "appStoreVersion": {"data": {"type": "appStoreVersions", "id": version_id}},
            }
        }
    })
    print(f"  added version as item id={created['data']['id']}")
    return created["data"]["id"]


def submit(tok, submission_id):
    call("PATCH", f"/v1/reviewSubmissions/{submission_id}", tok, body={
        "data": {
            "type": "reviewSubmissions",
            "id": submission_id,
            "attributes": {"submitted": True},
        }
    })


def main():
    tok = token()
    print("Finding app + version…")
    app_id = find_app(tok)
    version_id = editable_version(tok, app_id)
    print(f"  app id={app_id}")

    print("\nWaiting for latest build to be VALID…")
    build = latest_build(tok, app_id)
    build_id = build["id"]
    print(f"  ✓ build {build['attributes']['version']} ({build_id}) VALID")

    print("\nSetting export compliance (no encryption)…")
    set_export_compliance(tok, build_id)
    print("  ✓ usesNonExemptEncryption=false")

    print("\nSetting content rights (no third-party content)…")
    set_content_rights(tok, app_id)
    print("  ✓ contentRightsDeclaration=DOES_NOT_USE_THIRD_PARTY_CONTENT")

    print("\nFilling age rating questionnaire (calculator: NONE everywhere)…")
    fill_age_rating(tok, app_id)
    print("  ✓ all questions answered NONE/false")

    print("\nSetting IDFA declaration (no advertising)…")
    set_no_idfa(tok, version_id)
    print("  ✓ usesIdfa=false")

    print("\nAttaching build to version…")
    attach_build(tok, version_id, build_id)
    print(f"  ✓ build {build['attributes']['version']} attached to v1.0")

    print("\nCreating review submission…")
    submission_id = find_or_create_submission(tok, app_id)

    print("\nAdding version as submission item…")
    add_version_item(tok, submission_id, version_id)

    print("\nSubmitting for review…")
    submit(tok, submission_id)
    print(f"  ✓ submission {submission_id} submitted")

    print()
    print("Done. Version is now WAITING_FOR_REVIEW.")
    print("Track at: https://appstoreconnect.apple.com/apps/6784068163/distribution")
    return 0


if __name__ == "__main__":
    sys.exit(main())
