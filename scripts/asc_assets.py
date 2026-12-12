#!/usr/bin/env python3
"""Upload the App Store art in docs/launch/appstore to App Store Connect.

Idempotent: a slot that already holds the same file is left alone. Otherwise the old asset is
deleted and the new one takes its slot. Each step runs on its own. Never submits for review.

    screenshots  appScreenshotSets APP_IPHONE_67 (iphone-69/, 1320x2868), APP_IPHONE_61 (iphone-61/, 1206x2622)
                 and APP_IPAD_PRO_3GEN_129 (ipad-13/, 2064x2752)
    header       the product page header, through the asset library (header-3840x1646.png)
    search       the search results asset, through the asset library (search-3840x2560.png)

Every step works on the version editable_version() picks, and may create or rename it, so run this only once
that version is prepared, never while a version waits in App Review. A version with an iPad build needs the
13-inch iPad set; Shott supports iPad from 0.1.21 on, so every set is uploaded every time.

Auth (env, never printed): ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8_BASE64, as for asc_metadata.py.
Run:  uv run -q --with pyjwt --with cryptography python scripts/asc_assets.py [step ...]   (default: all)
"""
import hashlib
import sys
import time
import urllib.request
from pathlib import Path

import asc_metadata as m

ART = Path(__file__).resolve().parent.parent / "docs" / "launch" / "appstore"
SCREENSHOT_SETS = {"APP_IPHONE_67": "iphone-69", "APP_IPHONE_61": "iphone-61", "APP_IPAD_PRO_3GEN_129": "ipad-13"}
# What each folder must hold. App Store Connect files 6.9-inch (1320x2868) under APP_IPHONE_67 and the 6.3-inch
# 1206x2622 set under APP_IPHONE_61 (not confirmed by Apple's docs), and the 13-inch iPad's 2064x2752 under
# APP_IPAD_PRO_3GEN_129, so a wrong size fails here, not at upload.
SCREENSHOT_SIZES = {"iphone-69": (1320, 2868), "iphone-61": (1206, 2622), "ipad-13": (2064, 2752)}
PLACEMENTS = {"header": ("PRODUCT_PAGE_HEADER_ASSET", "header-3840x1646.png"),
              "search": ("APP_STORE_SEARCH_RESULTS_ASSET", "search-3840x2560.png")}


def png_size(path):
    head = path.read_bytes()[:24]
    if head[:8] != b"\x89PNG\r\n\x1a\n":
        raise m.ApiError(f"{path} is not a PNG")
    return int.from_bytes(head[16:20], "big"), int.from_bytes(head[20:24], "big")


def md5(data):
    return hashlib.md5(data).hexdigest()


def put_parts(operations, data):
    """Send each part to its upload URL. The URLs are pre-signed, so no token goes with them."""
    for op in operations:
        req = urllib.request.Request(op["url"], method=op["method"], data=data[op["offset"]:op["offset"] + op["length"]],
                                     headers={h["name"]: h["value"] for h in op["requestHeaders"]})
        with urllib.request.urlopen(req) as r:
            r.read()


def wait(path, state_of, pending, timeout=600):
    """Poll until the asset leaves its pending states. Returns the final state and attributes."""
    deadline = time.time() + timeout
    while True:
        attrs = m.call("GET", path)["data"]["attributes"]
        state = state_of(attrs)
        if state not in pending:
            return state, attrs
        if time.time() > deadline:
            raise m.ApiError(f"{path} is still {state} after {timeout}s")
        time.sleep(3)


def localization():
    vid, _ = m.editable_version()
    locs = m.get_all(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=50")
    loc = m.one(locs, locale=m.LOCALE)
    if loc is None:
        raise m.ApiError(f"version {vid} has no {m.LOCALE} localization, run asc_metadata.py version first")
    return loc["id"]


def delivery(attrs):
    return (attrs.get("assetDeliveryState") or {}).get("state")


def upload_screenshot(kind, parent, path):
    """Reserve, upload and commit one file. Works for appScreenshots."""
    data = path.read_bytes()
    r = m.call("POST", f"/v1/{kind}", {"data": {"type": kind,
        "attributes": {"fileName": path.name, "fileSize": len(data)}, "relationships": parent}})["data"]
    put_parts(r["attributes"]["uploadOperations"], data)
    m.call("PATCH", f"/v1/{kind}/{r['id']}", {"data": {"type": kind, "id": r["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": md5(data)}}})
    state, attrs = wait(f"/v1/{kind}/{r['id']}", delivery, {"AWAITING_UPLOAD", "UPLOAD_COMPLETE"})
    if state != "COMPLETE":
        raise m.ApiError(f"{path.name}: delivery {state} {(attrs.get('assetDeliveryState') or {}).get('errors')}")
    return r["id"]


def same(current, files):
    """True when the slot already holds exactly these files, in this order, fully delivered."""
    have = [(c["attributes"].get("sourceFileChecksum"), delivery(c["attributes"])) for c in current]
    return have == [(md5(f.read_bytes()), "COMPLETE") for f in files]


# ---- steps -------------------------------------------------------------

def step_screenshots():
    loc = localization()
    sets = {s["attributes"]["screenshotDisplayType"]: s["id"]
            for s in m.get_all(f"/v1/appStoreVersionLocalizations/{loc}/appScreenshotSets?limit=50")}
    res = []
    for display, folder in SCREENSHOT_SETS.items():
        files = sorted((ART / folder).glob("*.png"))
        if not files:
            raise m.ApiError(f"{ART / folder} has no PNG, run scripts/appstore_screens.py first")
        for f in files:
            if png_size(f) != SCREENSHOT_SIZES[folder]:
                raise m.ApiError(f"{f} is {png_size(f)}, {display} needs {SCREENSHOT_SIZES[folder]}")
        sid = sets.get(display) or m.call("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets",
            "attributes": {"screenshotDisplayType": display}, "relationships": {
                "appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc}}}}})["data"]["id"]
        current = m.get_all(f"/v1/appScreenshotSets/{sid}/appScreenshots?limit=50")
        if same(current, files):
            res.append(f"{display}: unchanged, {len(files)} screenshots COMPLETE")
            continue
        for c in current:
            m.call("DELETE", f"/v1/appScreenshots/{c['id']}")
        parent = {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": sid}}}
        ids = [upload_screenshot("appScreenshots", parent, f) for f in files]
        m.call("PATCH", f"/v1/appScreenshotSets/{sid}/relationships/appScreenshots",
               {"data": [{"type": "appScreenshots", "id": i} for i in ids]})
        res.append(f"{display}: replaced {len(current)} with {len(ids)} screenshots, all COMPLETE ({', '.join(f.name for f in files)})")
    return res


def place(key):
    """Put one creative asset in the app's asset library and place it on the version localization.

    A placement can not be edited, and the library has no checksum, so the upload is named after the
    content. A placement that already shows that name is current.
    """
    placement_type, name = PLACEMENTS[key]
    path = ART / name
    data = path.read_bytes()
    file_name = f"{path.stem}-{md5(data)[:12]}{path.suffix}"
    loc = localization()
    r = m.call("GET", f"/v1/appStoreVersionLocalizations/{loc}/placements"
                      f"?filter[placementType]={placement_type}&include=image&limit=50")
    images = {i["id"]: i for i in r.get("included", [])}
    stale = []
    for p in r["data"]:
        image = images.get(((p["relationships"].get("image") or {}).get("data") or {}).get("id"))
        if image and image["attributes"].get("fileName") == file_name:
            return [f"{placement_type}: unchanged ({file_name}, placement {p['attributes'].get('state')})"]
        stale.append((p["id"], image))
    for pid, image in stale:
        m.call("DELETE", f"/v1/appAssetLibraryPlacements/{pid}")
        if image:
            try:
                m.call("DELETE", f"/v1/appAssetLibraryImages/{image['id']}")
            except m.ApiError as e:
                # Apple keeps an image that went to App Review; the placement is gone, which is enough.
                if "ASSET_PREVIOUSLY_SUBMITTED_FOR_REVIEW" not in str(e):
                    raise
    library = m.call("GET", f"/v1/apps/{m.APP}/assetLibrary")["data"]["id"]
    image = m.call("POST", "/v1/appAssetLibraryImages", {"data": {"type": "appAssetLibraryImages",
        "attributes": {"fileName": file_name, "fileSize": len(data), "category": "CREATIVE_ASSETS"},
        "relationships": {"assetLibrary": {"data": {"type": "appAssetLibraries", "id": library}}}}})["data"]
    put_parts(image["attributes"]["uploadOperations"], data)
    m.call("PATCH", f"/v1/appAssetLibraryImages/{image['id']}", {"data": {"type": "appAssetLibraryImages",
        "id": image["id"], "attributes": {"uploaded": True}}})
    state, attrs = wait(f"/v1/appAssetLibraryImages/{image['id']}", lambda a: a.get("state"),
                        {"AWAITING_UPLOAD", "UPLOAD_COMPLETE"})
    if attrs.get("specId") is None:
        raise m.ApiError(f"{file_name}: the library did not accept it, state {state} {attrs.get('stateDetails')}")
    placed = m.call("POST", "/v1/appAssetLibraryPlacements", {"data": {"type": "appAssetLibraryPlacements",
        "attributes": {"placementType": placement_type},
        "relationships": {"image": {"data": {"type": "appAssetLibraryImages", "id": image["id"]}},
            "appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc}}}}})["data"]
    return [f"{placement_type}: {'replaced' if stale else 'placed'} {file_name}, image {state}, "
            f"placement {placed['attributes'].get('state')}"]


STEPS = {"screenshots": step_screenshots, "header": lambda: place("header"),
         "search": lambda: place("search")}

if __name__ == "__main__":
    failed = 0
    for name in sys.argv[1:] or STEPS:
        try:
            lines = STEPS[name]()
            print(f"[OK] {name}")
            for line in lines:
                print("     " + line)
        except m.ApiError as e:
            failed += 1
            print(f"[ERROR] {name}: {e}")
    sys.exit(1 if failed else 0)
