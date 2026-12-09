"""Imports Shott's wallpapers into App/Resources/Wallpapers.xcassets, the catalog only the app compiles.

The wallpapers are generated art: design/wallpapers/prompts.md holds the prompt for each one. Generate each image at
2048 x 2048, save it as <id>.png in one folder, then run:

    uv run --with pillow python scripts/wallpapers.py <folder>

Each wallpaper is written at 2048 px with a 160 px thumbnail for the Backdrop panel's tiles. The ids are stored in
documents and Recents (ShottKit/Presets/BackdropPresets.swift), so keep them when replacing an image.
"""
from pathlib import Path
import json
import sys
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "App/Resources/Wallpapers.xcassets"
IDS = ["meadow", "sorbet", "launch", "holo", "dune", "lagoon", "bloom", "pixel-sky", "mist", "mint", "canyon", "aurora"]
# Smooth color fields turned into coarse halftone pixels by an ordered dither, like a riso print.
DITHERED = {"sorbet", "lagoon", "mint", "canyon"}
# Pixel art snapped to a clean grid of square pixels.
PIXELATED = {"pixel-sky"}
N = 2048
THUMB = 160
INFO = {"info": {"author": "xcode", "version": 1}}


def write_json(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2) + "\n")


def write_image(img, name, size, lossless=False):
    folder = ASSETS / f"{name}.imageset"
    folder.mkdir(parents=True, exist_ok=True)
    img = img.resize((size, size), Image.LANCZOS)
    if lossless:
        # Five levels per channel in 4 px cells: a PNG is exact and about 90 KB, where a JPEG is over 1 MB.
        filename = f"{name}.png"
        img.save(folder / filename, "PNG", optimize=True)
    else:
        filename = f"{name}.jpg"
        img.save(folder / filename, "JPEG", quality=85, optimize=True, progressive=True)
    write_json(folder / "Contents.json", {"images": [{"filename": filename, "idiom": "universal"}], **INFO})


def square(img):
    side = min(img.size)
    left, top = (img.width - side) // 2, (img.height - side) // 2
    return img.convert("RGB").crop((left, top, left + side, top + side))


BAYER = np.array([[0, 32, 8, 40, 2, 34, 10, 42], [48, 16, 56, 24, 50, 18, 58, 26],
                  [12, 44, 4, 36, 14, 46, 6, 38], [60, 28, 52, 20, 62, 30, 54, 22],
                  [3, 35, 11, 43, 1, 33, 9, 41], [51, 19, 59, 27, 49, 17, 57, 25],
                  [15, 47, 7, 39, 13, 45, 5, 37], [63, 31, 55, 23, 61, 29, 53, 21]], np.float32) / 64 + 1 / 128


def dither(img, cell=4, levels=5):
    """An ordered dither at cell-pixel blocks with a few levels per channel."""
    side = N // cell
    a = np.asarray(img.resize((side, side), Image.LANCZOS), np.float32) / 255
    threshold = np.tile(BAYER, (side // 8, side // 8))[..., None]
    q = np.floor(a * (levels - 1) + threshold) / (levels - 1)
    out = Image.fromarray((np.clip(q, 0, 1) * 255).astype(np.uint8))
    return out.resize((N, N), Image.NEAREST)


def pixelate(img, grid=128):
    return img.resize((grid, grid), Image.BOX).resize((N, N), Image.NEAREST)


def build_wallpapers(source):
    write_json(ASSETS / "Contents.json", {**INFO, "properties": {"provides-namespace": False}})
    for name in IDS:
        img = square(Image.open(source / f"{name}.png")).resize((N, N), Image.LANCZOS)
        if name in DITHERED:
            img = dither(img)
        elif name in PIXELATED:
            img = pixelate(img)
        write_image(img, name, N, lossless=name in DITHERED)
        # A small copy for the panel's tiles. Eight full 2048 px decodes would not fit the share extension's memory.
        write_image(img, f"{name}-thumb", THUMB)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: wallpapers.py <folder with one <id>.png per wallpaper>")
    build_wallpapers(Path(sys.argv[1]))
