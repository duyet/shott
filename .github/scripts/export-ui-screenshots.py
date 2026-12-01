#!/usr/bin/env python3
"""Export the PNG attachments of a UI-test xcresult under their readable names.

usage: export-ui-screenshots.py RESULT.xcresult OUT_DIR
"""

import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

result, out = Path(sys.argv[1]), Path(sys.argv[2])
if not result.exists():
    print(f"::warning::{result} not found, no screenshots to export")
    sys.exit(0)

out.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory() as tmp:
    subprocess.run(
        ["xcrun", "xcresulttool", "export", "attachments", "--path", str(result), "--output-path", tmp],
        check=True,
    )
    raw = Path(tmp)
    manifest = json.loads((raw / "manifest.json").read_text())
    count = 0
    for test in manifest:
        for item in test.get("attachments", []):
            source = raw / item["exportedFileName"]
            if source.suffix.lower() != ".png":
                continue
            name = re.sub(r"_\d+_[0-9A-Fa-f-]{36}$", "", Path(item["suggestedHumanReadableName"]).stem)
            name = re.sub(r"[^A-Za-z0-9 ._-]", "", name).strip().replace(" ", "-")
            target = out / f"{name}.png"
            index = 1
            while target.exists():
                index += 1
                target = out / f"{name}-{index}.png"
            shutil.copy(source, target)
            count += 1
print(f"Exported {count} screenshots to {out}")
