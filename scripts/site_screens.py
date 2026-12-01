#!/usr/bin/env python3
"""Build the website screenshots from the CI `ui-screenshots` artifact.

usage: site_screens.py SHOTS_DIR [OUT_DIR]

    gh run download <run-id> -n ui-screenshots -D /tmp/ui-shots
    uv run --with pillow python scripts/site_screens.py /tmp/ui-shots

Each file is a simulator screenshot taken by the UI tests. The script resizes
them and does not draw anything. OUT_DIR defaults to site/public/screens.
"""

import sys
from pathlib import Path

from PIL import Image

SCREENS = {
    "home": "Home-on-launch.png",
    "editor": "6-Ready-to-copy.png",
    "backdrop": "3-Backdrop-panel.png",
    "adjust": "5-Shadow-raised.png",
    "crop": "2-Crop-panel.png",
}
WIDTH = 640

shots = Path(sys.argv[1])
out = Path(sys.argv[2]) if len(sys.argv) > 2 else Path(__file__).resolve().parent.parent / "site" / "public" / "screens"
out.mkdir(parents=True, exist_ok=True)

missing = [name for name in SCREENS.values() if not (shots / name).exists()]
if missing:
    sys.exit(f"missing in {shots}: {', '.join(missing)}")

for slug, name in SCREENS.items():
    image = Image.open(shots / name).convert("RGB")
    height = round(image.height * WIDTH / image.width)
    image.resize((WIDTH, height), Image.LANCZOS).save(out / f"{slug}.jpg", quality=84, optimize=True)
    print(f"{slug}.jpg <- {name} ({WIDTH}x{height})")
