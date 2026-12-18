#!/usr/bin/env python3
"""After an upload, wait until the build is valid, write What to Test, and add it to the beta groups.

Internal testers can install as soon as the build is valid. External groups (the public beta) also get the build,
and it is submitted for Beta App Review, which they need first.
"""

import base64
import json
import os
import re
import subprocess
import time
import urllib.error
import urllib.request

BUNDLE_ID = "oneni.shott.app"
API = "https://api.appstoreconnect.apple.com"


def whats_new(changelog: str, version: str) -> str:
    """Tester-facing notes for one version. Links and commit ids are dropped."""
    start = changelog.find(f"## [{version}]")
    if start < 0:
        return f"What to try in {version}."
    rest = changelog[start:]
    nxt = rest.find("\n## [", 1)
    section = rest[:nxt] if nxt > 0 else rest
    bullets = []
    for line in section.splitlines():
        line = line.strip()
        if not line.startswith("*") and not line.startswith("-"):
            continue
        text = line[2:].strip() if line[:2] in {"* ", "- "} else line.lstrip("*-").strip()
        text = re.sub(r"\*\*[^*]+:\*\*\s*", "", text)
        text = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", text)
        text = re.sub(r"\(#\d+\)", "", text)
        text = re.sub(r"\([0-9a-f]{7,}\)", "", text)
        text = re.sub(r"\s+", " ", text).strip(" .")
        if text:
            bullets.append(text[0].upper() + text[1:] + ".")
    body = f"What to try in {version}."
    if bullets:
        body += "\n\n" + "\n".join(f"- {item}" for item in bullets)
    return body[:4000]


def b64url(data: bytes) -> bytes:
    return base64.urlsafe_b64encode(data).rstrip(b"=")


def der_to_raw(der: bytes) -> bytes:
    """OpenSSL ES256 signatures are DER. App Store Connect wants the raw 64 bytes."""
    if der[0] != 0x30:
        raise ValueError("not a DER signature")
    index = 2
    def read_int(buf, i):
        if buf[i] != 0x02:
            raise ValueError("not an integer")
        length = buf[i + 1]
        start = i + 2
        value = buf[start:start + length].lstrip(b"\x00")
        return value.rjust(32, b"\x00"), start + length
    r, index = read_int(der, index)
    s, _ = read_int(der, index)
    return r + s


def token(key_path: str, key_id: str, issuer: str) -> str:
    now = int(time.time())
    header = b64url(json.dumps({"alg": "ES256", "kid": key_id, "typ": "JWT"}).encode())
    payload = b64url(json.dumps({"iss": issuer, "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"}).encode())
    signing = header + b"." + payload
    der = subprocess.check_output(["openssl", "dgst", "-sha256", "-sign", key_path], input=signing)
    return (signing + b"." + b64url(der_to_raw(der))).decode()


def call(auth: str, method: str, path: str, body=None):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(
        API + path, data=data, method=method,
        headers={"Authorization": f"Bearer {auth}", "Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            raw = resp.read().decode()
            return resp.status, json.loads(raw) if raw else {}
    except urllib.error.HTTPError as err:
        raw = err.read().decode()
        try:
            parsed = json.loads(raw)
        except json.JSONDecodeError:
            parsed = {"errors": [{"detail": raw[:300]}]}
        return err.code, parsed


def find_app_id(auth: str) -> str:
    code, data = call(auth, "GET", f"/v1/apps?filter[bundleId]={BUNDLE_ID}&limit=1")
    rows = data.get("data") or []
    if code != 200 or not rows:
        raise SystemExit(f"No App Store Connect app with bundle id {BUNDLE_ID} ({code}). Create the app record first, see docs/testflight.md")
    return rows[0]["id"]


def beta_groups(auth: str, app_id: str) -> tuple[dict, dict]:
    """Internal and external groups, each as {id: name}."""
    code, data = call(auth, "GET", f"/v1/apps/{app_id}/betaGroups?limit=200")
    if code != 200:
        raise SystemExit(f"Could not list beta groups ({code})")
    internal, external = {}, {}
    for g in data.get("data", []):
        (internal if g["attributes"].get("isInternalGroup") else external)[g["id"]] = g["attributes"]["name"]
    if not internal:
        raise SystemExit("No internal TestFlight group. Create one, see docs/testflight.md")
    return internal, external


def wait_for_build(auth: str, app_id: str, build_number: str) -> str:
    deadline = time.time() + 25 * 60
    while True:
        code, data = call(auth, "GET", f"/v1/builds?filter[app]={app_id}&filter[version]={build_number}&limit=1")
        if code != 200:
            raise SystemExit(f"Could not list builds ({code})")
        rows = data.get("data") or []
        if rows:
            state = rows[0]["attributes"].get("processingState")
            print(f"build {build_number} {state}")
            if state == "VALID":
                return rows[0]["id"]
            if state in {"FAILED", "INVALID"}:
                raise SystemExit(f"Build {build_number} is {state}")
        if time.time() > deadline:
            raise SystemExit(f"Build {build_number} was not ready after 25 minutes")
        time.sleep(30)


def set_whats_new(auth: str, build_id: str, text: str):
    code, data = call(auth, "GET", f"/v1/builds/{build_id}/betaBuildLocalizations")
    rows = data.get("data") or []
    if rows:
        loc_id = rows[0]["id"]
        code, data = call(auth, "PATCH", f"/v1/betaBuildLocalizations/{loc_id}", {
            "data": {"type": "betaBuildLocalizations", "id": loc_id, "attributes": {"whatsNew": text}},
        })
    else:
        code, data = call(auth, "POST", "/v1/betaBuildLocalizations", {
            "data": {
                "type": "betaBuildLocalizations",
                "attributes": {"locale": "en-US", "whatsNew": text},
                "relationships": {"build": {"data": {"type": "builds", "id": build_id}}},
            },
        })
    if code not in {200, 201}:
        detail = (data.get("errors") or [{}])[0].get("detail", "")
        print(f"What to Test was not saved ({code}) {detail[:180]}")
    else:
        print("What to Test saved")


def add_to_group(auth: str, group_id: str, name: str, build_id: str):
    """Apple's group endpoint 404s a build for a few minutes after it turns valid. Keep trying."""
    deadline = time.time() + 5 * 60
    while True:
        code, data = call(auth, "POST", f"/v1/betaGroups/{group_id}/relationships/builds", {
            "data": [{"type": "builds", "id": build_id}],
        })
        if code in {204, 200, 201, 409}:
            print(f"{name} group has the build")
            return
        detail = (data.get("errors") or [{}])[0].get("detail", "")
        if code == 404 and time.time() < deadline:
            print(f"{name} group is not ready yet, retrying")
            time.sleep(20)
            continue
        print(f"{name} group was not updated ({code}) {detail[:180]}")
        return


def submit_for_beta_review(auth: str, build_id: str):
    """External testers only get a build after Beta App Review. A build already submitted answers 409."""
    code, data = call(auth, "POST", "/v1/betaAppReviewSubmissions", {
        "data": {
            "type": "betaAppReviewSubmissions",
            "relationships": {"build": {"data": {"type": "builds", "id": build_id}}},
        },
    })
    if code in {200, 201, 409}:
        print("Submitted for Beta App Review" if code != 409 else "Already submitted for Beta App Review")
        return
    detail = (data.get("errors") or [{}])[0].get("detail", "")
    print(f"Beta App Review was not requested ({code}) {detail[:180]}")


def main():
    key = os.environ["ASC_KEY_PATH"]
    auth = token(key, os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"])
    build_number = os.environ["BUILD_NUMBER"]
    version = os.environ.get("TAG", "").removeprefix("v") or "this build"
    changelog = ""
    path = os.environ.get("CHANGELOG", "CHANGELOG.md")
    if os.path.exists(path):
        changelog = open(path, encoding="utf-8").read()
    notes = whats_new(changelog, version)
    app_id = find_app_id(auth)
    internal, external = beta_groups(auth, app_id)
    build_id = wait_for_build(auth, app_id, build_number)
    set_whats_new(auth, build_id, notes)
    for group_id, name in internal.items():
        add_to_group(auth, group_id, name, build_id)
    # The public beta: add the build to every external group and ask Apple to review it.
    for group_id, name in external.items():
        add_to_group(auth, group_id, name, build_id)
    if external:
        submit_for_beta_review(auth, build_id)


if __name__ == "__main__":
    main()
