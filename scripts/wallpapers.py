"""Imports Shott's wallpapers into the asset catalog.

The wallpapers are generated art: design/wallpapers/prompts.md holds the prompt for each one. Generate each image at
2048 x 2048, save it as <id>.png in one folder, then run:

    uv run --with pillow python scripts/wallpapers.py <folder>

Each wallpaper is written at 2048 px with a 160 px thumbnail for the Backdrop panel's tiles. The ids are stored in
documents and Recents (ShottKit/Presets/BackdropPresets.swift), so keep them when replacing an image.
"""
from pathlib import Path
import json
import sys
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "App/Resources/Assets.xcassets"
IDS = ["dune", "bloom", "launch", "meadow", "pixel-sky", "canyon", "mist", "aurora"]
N = 2048
THUMB = 160
INFO = {"info": {"author": "xcode", "version": 1}}


def write_json(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2) + "\n")


def write_image(img, name, size):
    folder = ASSETS / f"Wallpapers/{name}.imageset"
    folder.mkdir(parents=True, exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(folder / f"{name}.jpg", "JPEG", quality=85, optimize=True)
    write_json(folder / "Contents.json", {"images": [{"filename": f"{name}.jpg", "idiom": "universal"}], **INFO})


def square(img):
    side = min(img.size)
    left, top = (img.width - side) // 2, (img.height - side) // 2
    return img.convert("RGB").crop((left, top, left + side, top + side))


def build_wallpapers(source):
    write_json(ASSETS / "Wallpapers/Contents.json", {**INFO, "properties": {"provides-namespace": False}})
    for name in IDS:
        img = square(Image.open(source / f"{name}.png"))
        write_image(img, name, N)
        # A small copy for the panel's tiles. Eight full 2048 px decodes would not fit the share extension's memory.
        write_image(img, f"{name}-thumb", THUMB)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: wallpapers.py <folder with one <id>.png per wallpaper>")
    build_wallpapers(Path(sys.argv[1]))
