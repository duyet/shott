#!/usr/bin/env python3
"""Fill App Store Connect metadata for Shott from scripts/asc_metadata.json.

Idempotent: every step reads the current state first and only writes what differs.
Each step runs on its own, so one Apple error does not stop the others.
Never submits for review, never uploads screenshots, never changes the app price.

Auth (env, never printed): ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8_BASE64 (base64 of the .p8).
Run:  uv run -q --with pyjwt --with cryptography python scripts/asc_metadata.py [step ...]
Steps: appinfo agerating contentrights version review iap testflight (default: all)
"""
import base64
import json
import os
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

import jwt

API = "https://api.appstoreconnect.apple.com"
CFG = json.loads((Path(__file__).with_name("asc_metadata.json")).read_text())
APP = CFG["appId"]
LOCALE = CFG["locale"]

_key = base64.b64decode(os.environ["ASC_KEY_P8_BASE64"]).decode()
_now = int(time.time())
TOKEN = jwt.encode(
    {"iss": os.environ["ASC_ISSUER_ID"], "iat": _now, "exp": _now + 1100, "aud": "appstoreconnect-v1"},
    _key,
    algorithm="ES256",
    headers={"kid": os.environ["ASC_KEY_ID"]},
)


class ApiError(Exception):
    pass


def call(method, path, body=None):
    url = path if path.startswith("http") else API + path
    req = urllib.request.Request(
        url,
        method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers={"Authorization": "Bearer " + TOKEN, "Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        try:
            errs = json.loads(e.read() or b"{}").get("errors", [])
        except ValueError:
            errs = []
        msg = "; ".join(f"{x.get('code')}: {x.get('title')} - {x.get('detail')}" for x in errs) or e.reason
        raise ApiError(f"{method} {path.split('?')[0]} -> {e.code} {msg}") from None


def get_all(path):
    out, url = [], path
    while url:
        j = call("GET", url)
        out += j.get("data", [])
        url = j.get("links", {}).get("next")
    return out


def upsert(kind, existing, attrs, create_body):
    """PATCH only the attributes that differ; POST create_body when nothing exists."""
    if existing is None:
        call("POST", f"/v1/{kind}", create_body)
        return "created"
    cur = existing["attributes"]
    diff = {k: v for k, v in attrs.items() if cur.get(k) != v}
    if not diff:
        return "unchanged"
    call("PATCH", f"/v1/{kind}/{existing['id']}", {"data": {"type": kind, "id": existing["id"], "attributes": diff}})
    return "updated " + ",".join(diff)


CONTACT = ("contactFirstName", "contactLastName", "contactPhone")


def missing_contact(attrs):
    """Apple rejects review details without name and phone (+country code). Skip instead of failing."""
    miss = [k for k in CONTACT if not attrs.get(k)]
    return ("SKIPPED, Apple requires " + ", ".join(miss) + " (set them in asc_metadata.json)") if miss else None


def one(items, **match):
    for i in items:
        if all(i["attributes"].get(k) == v for k, v in match.items()):
            return i
    return None


def editable_version():
    states = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
    vs = get_all(f"/v1/apps/{APP}/appStoreVersions?filter[platform]={CFG['platform']}&limit=50")
    for v in vs:
        if v["attributes"].get("appStoreState") in states:
            return v["id"], "found"
    r = call("POST", "/v1/appStoreVersions", {"data": {"type": "appStoreVersions",
        "attributes": {"platform": CFG["platform"], "versionString": CFG["versionString"]},
        "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})
    return r["data"]["id"], "created"


# ---- steps -------------------------------------------------------------

def step_appinfo():
    cfg = CFG["appInfo"]
    infos = get_all(f"/v1/apps/{APP}/appInfos")
    editable = [i for i in infos if i["attributes"].get("appStoreState") == "PREPARE_FOR_SUBMISSION"] or infos
    info = editable[0]["id"]
    j = call("GET", f"/v1/appInfos/{info}?include=primaryCategory,secondaryCategory")
    rels = j["data"]["relationships"]
    res = []
    patch = {}
    for rel, want in (("primaryCategory", cfg["primaryCategory"]), ("secondaryCategory", cfg["secondaryCategory"])):
        cur = (rels.get(rel, {}).get("data") or {}).get("id")
        if cur != want:
            patch[rel] = {"data": {"type": "appCategories", "id": want}}
        res.append(f"{rel}={want} " + ("set" if cur != want else "unchanged"))
    if patch:
        call("PATCH", f"/v1/appInfos/{info}", {"data": {"type": "appInfos", "id": info, "relationships": patch}})
    locs = get_all(f"/v1/appInfos/{info}/appInfoLocalizations?limit=50")
    loc = one(locs, locale=LOCALE)
    a = dict(cfg["localization"])
    res.append("appInfoLocalization: " + upsert("appInfoLocalizations", loc, a, {"data": {
        "type": "appInfoLocalizations", "attributes": {"locale": LOCALE, **a},
        "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info}}}}}))
    return res


NONE_ATTRS = ["alcoholTobaccoOrDrugUseOrReferences", "gunsOrOtherWeapons", "horrorOrFearThemes",
              "matureOrSuggestiveThemes", "medicalOrTreatmentInformation", "profanityOrCrudeHumor",
              "sexualContentGraphicAndNudity", "sexualContentOrNudity", "violenceCartoonOrFantasy",
              "violenceRealistic", "violenceRealisticProlongedGraphicOrSadistic", "contests",
              "gamblingSimulated"]
FALSE_ATTRS = ["gambling", "lootBox", "unrestrictedWebAccess", "userGeneratedContent", "messagingAndChat",
               "advertising", "parentalControls", "ageAssurance", "healthOrWellnessTopics", "sharedLocation", "socialMedia", "datingAndRelationships"]


def step_agerating():
    infos = get_all(f"/v1/apps/{APP}/appInfos")
    info = ([i for i in infos if i["attributes"].get("appStoreState") == "PREPARE_FOR_SUBMISSION"] or infos)[0]["id"]
    d = call("GET", f"/v1/appInfos/{info}/ageRatingDeclaration")["data"]
    cur = d["attributes"]
    want = {k: "NONE" for k in NONE_ATTRS if k in cur}
    want.update({k: False for k in FALSE_ATTRS if k in cur})
    diff = {k: v for k, v in want.items() if cur.get(k) != v}
    skipped = [k for k in cur if k not in want]
    if diff:
        call("PATCH", f"/v1/ageRatingDeclarations/{d['id']}", {"data": {"type": "ageRatingDeclarations", "id": d["id"], "attributes": diff}})
    return [("updated " + ",".join(diff)) if diff else "unchanged", "untouched attributes: " + ",".join(skipped)]


def step_contentrights():
    want = CFG["contentRightsDeclaration"]
    cur = call("GET", f"/v1/apps/{APP}")["data"]["attributes"].get("contentRightsDeclaration")
    if cur == want:
        return ["unchanged"]
    call("PATCH", f"/v1/apps/{APP}", {"data": {"type": "apps", "id": APP, "attributes": {"contentRightsDeclaration": want}}})
    return [f"set {want}"]


def step_version():
    vid, how = editable_version()
    res = [f"version {CFG['versionString']} {how} ({vid})"]
    v = call("GET", f"/v1/appStoreVersions/{vid}")["data"]
    res.append("copyright: " + upsert("appStoreVersions", v, {"copyright": CFG["version"]["copyright"]}, None))
    locs = get_all(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=50")
    a = dict(CFG["version"]["localization"])
    res.append("localization: " + upsert("appStoreVersionLocalizations", one(locs, locale=LOCALE), a, {"data": {
        "type": "appStoreVersionLocalizations", "attributes": {"locale": LOCALE, **a},
        "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}}))
    return res


def step_review():
    vid, _ = editable_version()
    a = dict(CFG["version"]["reviewDetail"])
    skip = missing_contact(a)
    if skip:
        return ["appStoreReviewDetail: " + skip]
    r = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
    return ["appStoreReviewDetail: " + upsert("appStoreReviewDetails", r, a, {"data": {
        "type": "appStoreReviewDetails", "attributes": a,
        "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})]


def step_iap():
    c = CFG["inAppPurchase"]
    res = []
    items = get_all(f"/v1/apps/{APP}/inAppPurchasesV2?filter[productId]={c['productId']}&limit=50")
    iap = next((i for i in items if i["attributes"]["productId"] == c["productId"]), None)
    attrs = {"name": c["referenceName"], "familySharable": c["familySharable"], "reviewNote": c["reviewNote"]}
    if iap is None:
        r = call("POST", "/v2/inAppPurchases", {"data": {"type": "inAppPurchases",
            "attributes": {**attrs, "productId": c["productId"], "inAppPurchaseType": "NON_CONSUMABLE"},
            "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})
        iap = r["data"]
        res.append("iap created " + iap["id"])
    else:
        diff = {k: v for k, v in attrs.items() if iap["attributes"].get(k) != v and k != "familySharable"}
        if diff:
            call("PATCH", "/v2/inAppPurchases/" + iap["id"], {"data": {"type": "inAppPurchases", "id": iap["id"], "attributes": diff}})
        res.append("iap exists " + iap["id"] + (" updated " + ",".join(diff) if diff else " unchanged"))
    iid = iap["id"]
    try:
        locs = get_all(f"/v2/inAppPurchases/{iid}/inAppPurchaseLocalizations?limit=50")
        a = dict(c["localization"])
        res.append("localization: " + upsert("inAppPurchaseLocalizations", one(locs, locale=LOCALE), a, {"data": {
            "type": "inAppPurchaseLocalizations", "attributes": {"locale": LOCALE, **a},
            "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iid}}}}}))
    except ApiError as e:
        res.append("localization ERROR " + str(e))
    try:
        try:
            sched = call("GET", f"/v2/inAppPurchases/{iid}/iapPriceSchedule").get("data")
            manual = call("GET", f"/v1/inAppPurchasePriceSchedules/{sched['id']}/manualPrices").get("data", []) if sched else []
        except ApiError as e:
            if "404" not in str(e):
                raise
            manual = []  # no schedule yet
        if manual:
            res.append("price schedule exists (not changed)")
        else:
            pts = get_all(f"/v2/inAppPurchases/{iid}/pricePoints?filter[territory]=USA&limit=200")
            pp = next((p for p in pts if p["attributes"].get("customerPrice") == c["usdPrice"]), None)
            if pp is None:
                raise ApiError("no USA price point with customerPrice " + c["usdPrice"])
            tmp = "${price}"
            call("POST", "/v1/inAppPurchasePriceSchedules", {
                "data": {"type": "inAppPurchasePriceSchedules", "relationships": {
                    "inAppPurchase": {"data": {"type": "inAppPurchases", "id": iid}},
                    "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
                    "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": tmp}]}}},
                "included": [{"type": "inAppPurchasePrices", "id": tmp, "attributes": {"startDate": None},
                    "relationships": {"inAppPurchasePricePoint": {"data": {"type": "inAppPurchasePricePoints", "id": pp["id"]}}}}]})
            res.append(f"price set USD {c['usdPrice']} (USA base)")
    except ApiError as e:
        res.append("price ERROR " + str(e))
    try:
        try:
            call("GET", f"/v2/inAppPurchases/{iid}/inAppPurchaseAvailability")
            res.append("availability exists (not changed)")
        except ApiError as e:
            if "404" not in str(e):
                raise
            terr = [t["id"] for t in get_all("/v1/territories?limit=200") if t["id"] not in c.get("excludeTerritories", [])]
            call("POST", "/v1/inAppPurchaseAvailabilities", {"data": {"type": "inAppPurchaseAvailabilities",
                "attributes": {"availableInNewTerritories": False},
                "relationships": {"inAppPurchase": {"data": {"type": "inAppPurchases", "id": iid}},
                    "availableTerritories": {"data": [{"type": "territories", "id": t} for t in terr]}}}})
            res.append(f"availability set: {len(terr)} territories")
    except ApiError as e:
        res.append("availability ERROR " + str(e))
    return res


def step_testflight():
    c = CFG["testFlight"]
    a = dict(c["localization"])
    locs = get_all(f"/v1/apps/{APP}/betaAppLocalizations?limit=50")
    res = ["betaAppLocalization: " + upsert("betaAppLocalizations", one(locs, locale=LOCALE), a, {"data": {
        "type": "betaAppLocalizations", "attributes": {"locale": LOCALE, **a},
        "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})]
    rd = dict(c["reviewDetail"])
    skip = missing_contact(rd)
    if skip:
        res.append("betaAppReviewDetail: " + skip)
    else:
        d = call("GET", f"/v1/apps/{APP}/betaAppReviewDetail")["data"]
        res.append("betaAppReviewDetail: " + upsert("betaAppReviewDetails", d, rd, None))
    return res


STEPS = {"appinfo": step_appinfo, "agerating": step_agerating, "contentrights": step_contentrights,
         "version": step_version, "review": step_review, "iap": step_iap, "testflight": step_testflight}

if __name__ == "__main__":
    failed = 0
    for name in sys.argv[1:] or STEPS:
        try:
            lines = STEPS[name]()
            print(f"[OK] {name}")
            for line in lines:
                print("     " + line)
        except ApiError as e:
            failed += 1
            print(f"[ERROR] {name}: {e}")
    sys.exit(1 if failed else 0)
