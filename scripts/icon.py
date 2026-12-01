#!/usr/bin/env python3
"""Render design/icon/*.svg into the asset catalog and the site.

    uv run --with resvg-py --with cairosvg --with pillow python scripts/icon.py
"""

import io
from pathlib import Path

import cairosvg
import resvg_py
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "design/icon"
ASSETS = ROOT / "App/Resources/Assets.xcassets"
SITE = ROOT / "site/public"


def render(name, size=1024):
    png = resvg_py.svg_to_bytes(svg_path=str(SRC / name), width=size, height=size)
    return Image.open(io.BytesIO(bytes(png))).convert("RGB")


def main():
    appicon = ASSETS / "AppIcon.appiconset"
    light = render("icon.svg")
    light.save(appicon / "AppIcon.png", optimize=True)
    render("icon-dark.svg").save(appicon / "AppIcon-Dark.png", optimize=True)
    render("icon-tinted.svg").convert("L").convert("RGB").save(appicon / "AppIcon-Tinted.png", optimize=True)

    cairosvg.svg2pdf(url=str(SRC / "mark.svg"), write_to=str(ASSETS / "Mark.imageset/Mark.pdf"))

    light.resize((180, 180), Image.LANCZOS).save(SITE / "apple-touch-icon.png", optimize=True)
    light.resize((48, 48), Image.LANCZOS).save(SITE / "favicon.png", optimize=True)
    light.save(SITE / "favicon.ico", sizes=[(16, 16), (32, 32), (48, 48)])


if __name__ == "__main__":
    main()
