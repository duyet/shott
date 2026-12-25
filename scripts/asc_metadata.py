#!/usr/bin/env python3
"""Fill App Store Connect metadata for Shott from scripts/asc_metadata.json.

Idempotent: every step reads the current state first and only writes what differs.
Each step runs on its own, so one Apple error does not stop the others.
Never submits for review unless the submit step is named, never uploads screenshots, never changes the app price.
Removes the territories in excludeTerritories from sale (China mainland needs a security assessment
and an AIGC filing first) and attaches the newest processed build to the version in Prepare for Submission.

Auth (env, never printed): ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8_BASE64 (base64 of the .p8).
Run:  uv run -q --with pyjwt --with cryptography python scripts/asc_metadata.py [step ...]
Steps: appinfo agerating contentrights version review testflight availability build (default: all)
       submit (only when named): sends the version in Prepare for Submission, as it is, to App Review.
       cancel (only when named): takes a submission that is waiting for review out of the queue.
       status (only when named, read only): version states, release type, builds and review submissions.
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

from asc_version import pick_editable, submission_version_ids, submit_decision

API = "https://api.appstoreconnect.apple.com"
CFG = json.loads((Path(__file__).with_name("asc_metadata.json")).read_text())


def build_version():
    """MARKETING_VERSION from Config/Base.xcconfig, the version release-please stamps on every build."""
    xcconfig = Path(__file__).resolve().parent.parent / "Config" / "Base.xcconfig"
    for line in xcconfig.read_text().splitlines():
        if line.strip().startswith("MARKETING_VERSION"):
            return line.split("=", 1)[1].split("//", 1)[0].strip()
    raise SystemExit("MARKETING_VERSION not found in Config/Base.xcconfig")


# "auto" keeps the App Store version equal to the build's, so the build can always be attached.
if CFG["versionString"] == "auto":
    CFG["versionString"] = build_version()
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
        msg = "; ".join(f"{x.get('code')}: {x.get('title')} - {x.get('detail')}"
                        + (f" {json.dumps(x['meta'].get('associatedErrors'))}" if x.get("meta") else "")
                        for x in errs) or e.reason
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
    return ("SKIPPED, Apple requires " + ", ".join(miss) + " (none in asc_metadata.json or App Store Connect)") if miss else None


def one(items, **match):
    for i in items:
        if all(i["attributes"].get(k) == v for k, v in match.items()):
            return i
    return None


def editable_version():
    vs = get_all(f"/v1/apps/{APP}/appStoreVersions?filter[platform]={CFG['platform']}&limit=50")
    row, how = pick_editable(vs, CFG["versionString"])
    if how == "found":
        return row["id"], "found"
    if how == "rename":
        old = row["attributes"].get("versionString")
        call("PATCH", f"/v1/appStoreVersions/{row['id']}", {"data": {"type": "appStoreVersions", "id": row["id"],
            "attributes": {"versionString": CFG["versionString"]}}})
        return row["id"], f"renamed from {old}"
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


def known_contact(attrs, *sources):
    """Fills the contact fields asc_metadata.json leaves out (the repo is public) from App Store Connect itself."""
    a = dict(attrs)
    for src in sources:
        for k in CONTACT:
            if not a.get(k) and src and src["attributes"].get(k):
                a[k] = src["attributes"][k]
    return a


def previous_review_detail(vid):
    """The review detail of the newest other version, so a new version keeps the contact App Review already has."""
    vs = get_all(f"/v1/apps/{APP}/appStoreVersions?filter[platform]={CFG['platform']}&limit=50")
    for v in sorted(vs, key=lambda v: v["attributes"].get("createdDate") or "", reverse=True):
        if v["id"] != vid:
            r = call("GET", f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail").get("data")
            if r:
                return r
    return None


def step_review():
    vid, _ = editable_version()
    r = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
    a = known_contact(CFG["version"]["reviewDetail"], r, previous_review_detail(vid))
    skip = missing_contact(a)
    if skip:
        return ["appStoreReviewDetail: " + skip]
    return ["appStoreReviewDetail: " + upsert("appStoreReviewDetails", r, a, {"data": {
        "type": "appStoreReviewDetails", "attributes": a,
        "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})]


def step_testflight():
    c = CFG["testFlight"]
    a = dict(c["localization"])
    locs = get_all(f"/v1/apps/{APP}/betaAppLocalizations?limit=50")
    res = ["betaAppLocalization: " + upsert("betaAppLocalizations", one(locs, locale=LOCALE), a, {"data": {
        "type": "betaAppLocalizations", "attributes": {"locale": LOCALE, **a},
        "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})]
    d = call("GET", f"/v1/apps/{APP}/betaAppReviewDetail")["data"]
    rd = known_contact(c["reviewDetail"], d)
    skip = missing_contact(rd)
    res.append("betaAppReviewDetail: " + (skip or upsert("betaAppReviewDetails", d, rd, None)))
    return res


def step_availability():
    """Takes each territory in excludeTerritories off sale; leaves every other territory as it is."""
    av = call("GET", f"/v1/apps/{APP}/appAvailabilityV2")["data"]["id"]
    tas = get_all(f"/v2/appAvailabilities/{av}/territoryAvailabilities?include=territory&limit=200")
    res = []
    for code in CFG["excludeTerritories"]:
        ta = next((t for t in tas if t["relationships"]["territory"]["data"]["id"] == code), None)
        if ta is None:
            res.append(f"{code}: not listed")
        elif not ta["attributes"].get("available"):
            res.append(f"{code}: already off sale")
        else:
            call("PATCH", f"/v1/territoryAvailabilities/{ta['id']}", {"data": {
                "type": "territoryAvailabilities", "id": ta["id"], "attributes": {"available": False}}})
            res.append(f"{code}: taken off sale")
    return res


def step_whatsnew():
    """Sets What's New and nothing else in the listing. The description, keywords and subtitle stay as they are."""
    vid, how = editable_version()
    text = CFG["version"]["localization"]["whatsNew"]
    locs = get_all(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=50")
    loc = one(locs, locale=LOCALE)
    if loc is None:
        raise ApiError(f"version has no {LOCALE} localization to put What's New on")
    if loc["attributes"].get("whatsNew") == text:
        return [f"whatsNew: already set ({how})"]
    call("PATCH", f"/v1/appStoreVersionLocalizations/{loc['id']}", {"data": {
        "type": "appStoreVersionLocalizations", "id": loc["id"], "attributes": {"whatsNew": text}}})
    return [f"whatsNew: updated ({how})"]


def step_build():
    """Attaches the newest VALID build of this version, so the version is ready for review."""
    vid, _ = editable_version()
    builds = call("GET", f"/v1/builds?filter[app]={APP}&filter[preReleaseVersion.version]={CFG['versionString']}"
                         "&filter[processingState]=VALID&sort=-uploadedDate&limit=1")["data"]
    if not builds:
        return [f"no processed build of {CFG['versionString']} yet"]
    bid, number = builds[0]["id"], builds[0]["attributes"].get("version")
    cur = call("GET", f"/v1/appStoreVersions/{vid}/relationships/build").get("data")
    if cur and cur.get("id") == bid:
        return [f"build {number}: already attached"]
    call("PATCH", f"/v1/appStoreVersions/{vid}/relationships/build", {"data": {"type": "builds", "id": bid}})
    return [f"build {number}: attached"]


def step_submit():
    """Submits the version waiting in Prepare for Submission with the build it has. Never renames it."""
    vs = get_all(f"/v1/apps/{APP}/appStoreVersions?filter[platform]={CFG['platform']}"
                 "&filter[appStoreState]=PREPARE_FOR_SUBMISSION&limit=5")
    if not vs:
        return ["no version in Prepare for Submission"]
    vid, name = vs[0]["id"], vs[0]["attributes"]["versionString"]
    build = call("GET", f"/v1/appStoreVersions/{vid}/build").get("data")
    if not build:
        raise ApiError(f"version {name} has no build attached; run the build step first")
    train = call("GET", f"/v1/builds/{build['id']}/preReleaseVersion").get("data") or {}
    train_version = train.get("attributes", {}).get("version")
    open_subs = get_all(f"/v1/reviewSubmissions?filter[app]={APP}&filter[platform]={CFG['platform']}"
                        "&filter[state]=READY_FOR_REVIEW&limit=5")
    if open_subs:
        sid = open_subs[0]["id"]
        items = get_all(f"/v1/reviewSubmissions/{sid}/items?limit=20")
    else:
        sid = None
        items = []
    ids = submission_version_ids(items)
    decision = submit_decision(name, CFG["versionString"], train_version, ids, vid)
    if decision != "submit":
        raise ApiError(decision)
    if sid is None:
        sid = call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions",
            "attributes": {"platform": CFG["platform"]},
            "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})["data"]["id"]
    if not ids:
        call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
            "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sid}},
            "appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
    call("PATCH", f"/v1/reviewSubmissions/{sid}", {"data": {"type": "reviewSubmissions", "id": sid,
        "attributes": {"submitted": True}}})
    return [f"version {name} build {build['attributes'].get('version')} submitted for review ({sid})"]


STEPS = {"appinfo": step_appinfo, "agerating": step_agerating, "contentrights": step_contentrights,
         "version": step_version, "review": step_review, "testflight": step_testflight,
         "availability": step_availability, "build": step_build}

def step_status():
    """Read only: each version's state, release type and build, and every review submission's state."""
    res = []
    for v in get_all(f"/v1/apps/{APP}/appStoreVersions?filter[platform]={CFG['platform']}&limit=5"):
        a = v["attributes"]
        build = call("GET", f"/v1/appStoreVersions/{v['id']}/build").get("data")
        res.append(f"version {a.get('versionString')}: {a.get('appStoreState')}, release {a.get('releaseType')}, "
                   f"build {build['attributes'].get('version') if build else 'none'}")
    for s in get_all(f"/v1/reviewSubmissions?filter[app]={APP}&filter[platform]={CFG['platform']}&limit=10"):
        a = s["attributes"]
        res.append(f"review submission {s['id']}: {a.get('state')}, submitted {a.get('submittedDate')}")
    return res


def step_cancel():
    """Takes a submission that is waiting for review out of the queue. Named only, never part of the default run."""
    subs = get_all(
        f"/v1/reviewSubmissions?filter[app]={APP}&filter[platform]={CFG['platform']}"
        "&filter[state]=WAITING_FOR_REVIEW&limit=5")
    if not subs:
        return ["no submission waiting for review"]
    res = []
    for submission in subs:
        call("PATCH", f"/v1/reviewSubmissions/{submission['id']}", {"data": {
            "type": "reviewSubmissions", "id": submission["id"], "attributes": {"canceled": True}}})
        res.append(f"canceled review submission {submission['id']}")
    return res


ON_REQUEST = {"submit": step_submit, "status": step_status, "whatsnew": step_whatsnew, "cancel": step_cancel}

if __name__ == "__main__":
    failed = 0
    STEPS_RUN = {**STEPS, **ON_REQUEST}
    for name in sys.argv[1:] or STEPS:
        try:
            lines = STEPS_RUN[name]()
            print(f"[OK] {name}")
            for line in lines:
                print("     " + line)
        except ApiError as e:
            failed += 1
            print(f"[ERROR] {name}: {e}")
    sys.exit(1 if failed else 0)
