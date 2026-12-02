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
    action_icon(ASSETS / "ActionIcon.appiconset")

    light.resize((180, 180), Image.LANCZOS).save(SITE / "apple-touch-icon.png", optimize=True)
    light.resize((48, 48), Image.LANCZOS).save(SITE / "favicon.png", optimize=True)
    light.save(SITE / "favicon.ico", sizes=[(16, 16), (32, 32), (48, 48)])


def action_icon(folder):
    """The share sheet draws "Edit in Shott" from the extension's icon as a template: only its alpha counts. So the
    mark goes in black on a clear square, with the same margin a system glyph has."""
    folder.mkdir(exist_ok=True)
    size, mark = 1024, 720
    png = resvg_py.svg_to_bytes(svg_path=str(SRC / "mark.svg"), width=mark, height=mark)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    canvas.alpha_composite(Image.open(io.BytesIO(bytes(png))).convert("RGBA"), ((size - mark) // 2, (size - mark) // 2))
    canvas.save(folder / "ActionIcon.png", optimize=True)
    (folder / "Contents.json").write_text(
        '{\n  "images" : [\n    {\n      "filename" : "ActionIcon.png",\n      "idiom" : "universal",\n'
        '      "platform" : "ios",\n      "size" : "1024x1024"\n    }\n  ],\n'
        '  "info" : {\n    "author" : "xcode",\n    "version" : 1\n  }\n}\n'
    )


if __name__ == "__main__":
    main()
