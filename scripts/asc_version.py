"""Pure App Store version choice. No network and no secrets."""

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
    rename = None
    for row in versions:
        attributes = row["attributes"]
        if attributes.get("appStoreState") not in EDITABLE_STATES:
            continue
        if attributes.get("versionString") == wanted:
            return row, "found"
        if rename is None:
            rename = row
    if rename is not None:
        return rename, "rename"
    return None, "create"


def submission_version_ids(items):
    """The appStoreVersion ids on review submission items.

    Each item may carry relationships.appStoreVersion.data.id. Missing relationship yields nothing for that item.
    """
    ids = []
    for item in items:
        relationships = item.get("relationships")
        if not isinstance(relationships, dict):
            continue
        version = relationships.get("appStoreVersion")
        if not isinstance(version, dict):
            continue
        data = version.get("data")
        if not isinstance(data, dict):
            continue
        version_id = data.get("id")
        if version_id:
            ids.append(version_id)
    return ids


def submit_decision(version_name, wanted, attached_train, item_version_ids, version_id):
    """Return 'submit' or a short error string. Never raises.

    Refuse when version_name != wanted, when attached_train != version_name,
    or when item_version_ids is non-empty and does not contain version_id.
    'submit' means the caller may add the version when item_version_ids is empty, then set submitted.
    """
    if version_name != wanted:
        return f"version {version_name} is not {wanted}"
    if attached_train != version_name:
        return f"attached build train {attached_train} is not version {version_name}"
    try:
        has_items = bool(item_version_ids)
        contains = version_id in item_version_ids if has_items else False
    except TypeError:
        return "review submission items are for a different version"
    if has_items and not contains:
        return "review submission items are for a different version"
    return "submit"
