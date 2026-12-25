# Plan 042: The App Store step picks the version that already matches

> **Executor instructions**: Follow this plan step by step. Run every
> verification command and confirm the expected result before moving on.
> If a STOP condition occurs, stop and report. Do not update `plans/README.md`.
>
> **Drift check**: `git diff --stat bc7cf31..HEAD -- scripts/asc_metadata.py`
> On a mismatch with the excerpts, STOP.

## Status

- **Priority**: P1
- **Effort**: M
- **Risk**: LOW
- **Depends on**: none
- **Category**: bug
- **Planned at**: commit `bc7cf31`, 2026-12-25

## Why this matters

`editable_version()` walks the version list and renames the first editable row whose name is not `MARKETING_VERSION`. A later row that already matches is never considered. `step_submit` then takes the first Prepare-for-Submission row, and if a review submission is already `READY_FOR_REVIEW` and already has items, it marks that submission submitted without adding this version. A hand run can retitle the wrong draft and send a different version to review. The pure choice is untested because `scripts/asc_metadata.py` builds an App Store Connect token at import time.

## Current state

`scripts/asc_metadata.py` (token setup is at module import, around line 46; do not print or copy the key):

```python
def editable_version():
    states = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
    vs = get_all(...)
    for v in vs:
        if v["attributes"].get("appStoreState") in states:
            if v["attributes"].get("versionString") != CFG["versionString"]:
                call("PATCH", ...)  # renames this row
                return v["id"], f"renamed from {v['attributes'].get('versionString')}"
            return v["id"], "found"
    # else POST a new version
```

`step_whatsnew` and `step_build` call `editable_version()`. `step_submit` uses the first `PREPARE_FOR_SUBMISSION` row and does not compare it to `CFG["versionString"]`. When `open_subs` is non-empty it reuses that submission, and it adds the version only when `items` is empty.

There is no `scripts/test_*.py`. `python3 -m py_compile scripts/asc_metadata.py` is the local syntax check. Do not call the network.

## Commands you will need

| Purpose | Command | Expected on success |
|---|---|---|
| Syntax | `python3 -m py_compile scripts/asc_metadata.py scripts/asc_version.py` | exit 0 |
| Tests | `python3 -m unittest scripts/test_asc_version.py` | exit 0, the new tests pass |

Run both from the repo root.

## Scope

**In scope**:

- `scripts/asc_version.py` (new)
- `scripts/test_asc_version.py` (new)
- `scripts/asc_metadata.py` (call the pure functions; do not change other steps)

**Out of scope**:

- `scripts/asc_metadata.json` — do not change What's New or any listing text.
- `.github/workflows/appstore.yml`
- Any HTTP call, and any use of `ASC_KEY_P8_BASE64`.

## Git workflow

- Branch: `advisor/042-version-pick`
- One commit: `fix(scripts): pick the App Store version that already matches`
- Do not push.

## Steps

### Step 1: A pure picker

Create `scripts/asc_version.py` with no imports besides the standard library, and no environment reads.

```python
EDITABLE_STATES = {
    "PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED",
    "METADATA_REJECTED", "INVALID_BINARY",
}

def pick_editable(versions, wanted):
    """Return (row or None, how). how is 'found', 'rename', or 'create'.

    An editable row whose versionString is already `wanted` wins, even when an
    earlier editable row has a different name. Otherwise the first editable row
    is the one to rename. No editable row means create.
    """
```

`versions` are dicts shaped like the API: `{"id": "...", "attributes": {"versionString": "...", "appStoreState": "..."}}`.

Also:

```python
def submission_version_ids(items):
    """The appStoreVersion ids on review submission items.

    Each item may carry relationships.appStoreVersion.data.id. Missing relationship yields nothing for that item.
    """

def submit_decision(version_name, wanted, attached_train, item_version_ids, version_id):
    """Return 'submit' or a short error string. Never raises.

    Refuse when version_name != wanted, when attached_train != version_name,
    or when item_version_ids is non-empty and does not contain version_id.
    'submit' means the caller may add the version when item_version_ids is empty, then set submitted.
    """
```

**Verify**: `python3 -m py_compile scripts/asc_version.py` → exit 0.

### Step 2: Tests

`scripts/test_asc_version.py` uses `unittest`. Cases:

- An earlier `REJECTED` row named `0.1.1` and a later `PREPARE_FOR_SUBMISSION` row named `0.1.45`: `pick_editable(..., "0.1.45")` returns the `0.1.45` row and `"found"`.
- Only a `PREPARE_FOR_SUBMISSION` row named `0.1.42`: returns that row and `"rename"`.
- No editable row: `(None, "create")`.
- `READY_FOR_SALE` is not editable.
- `submit_decision("0.1.42", "0.1.45", "0.1.42", [], "id")` is an error.
- `submit_decision("0.1.45", "0.1.45", "0.1.42", [], "id")` is an error (train mismatch).
- `submit_decision("0.1.45", "0.1.45", "0.1.45", ["other"], "id")` is an error.
- `submit_decision("0.1.45", "0.1.45", "0.1.45", [], "id")` is `"submit"`.
- `submit_decision("0.1.45", "0.1.45", "0.1.45", ["id"], "id")` is `"submit"`.
- `submission_version_ids` reads `relationships.appStoreVersion.data.id` and skips an item without it.

**Verify**: `python3 -m unittest scripts/test_asc_version.py` → OK.

### Step 3: Use the picker

In `editable_version()`:

- Call `pick_editable(vs, CFG["versionString"])`.
- `"found"`: return that id and `"found"`. Do not PATCH.
- `"rename"`: PATCH only that row's `versionString`, return its id and `renamed from <old>`.
- `"create"`: keep the existing POST.

In `step_submit`:

- After reading the version name, the build, and the train, collect item version ids with `submission_version_ids`.
- Call `submit_decision(name, CFG["versionString"], train_version, ids, vid)`.
- If the result is not `"submit"`, `raise ApiError(result)`.
- If it is `"submit"` and `ids` is empty, POST the review submission item as today.
- If it is `"submit"` and `ids` already contains `vid`, do not POST another item.
- Then PATCH `submitted: True` as today.

Do not change `step_whatsnew` or `step_build` except that they already call `editable_version()`, which now picks correctly.

**Verify**: `python3 -m py_compile scripts/asc_metadata.py scripts/asc_version.py` → exit 0, and `python3 -m unittest scripts/test_asc_version.py` → OK.

## Done criteria

- [ ] Both commands above exit 0
- [ ] `editable_version` no longer renames the first editable row when a later row already matches
- [ ] `step_submit` refuses a version name other than `CFG["versionString"]`, a train that does not match the version name, and a submission whose items are for some other version
- [ ] `git status` shows only the three in-scope files

## STOP conditions

- `editable_version` in the live file does not match the excerpt (someone already changed the picker).
- Importing `asc_version` requires `ASC_KEY_P8_BASE64` or any other secret.
- The fix seems to require editing `asc_metadata.json` or the workflow.

## Maintenance notes

`step_version` still rewrites the whole listing. This plan does not change that. A future caller must keep using `pick_editable` rather than walking `appStoreState` inline.
