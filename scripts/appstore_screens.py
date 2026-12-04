#!/usr/bin/env python3
"""Compose the App Store screenshots from the real simulator PNGs of the CI artifact "ui-screenshots".

    gh run download <run-id> -R duyet/shott -n ui-screenshots -D /tmp/ui-shots
    SHOTT_FONT_DIR=~/.cache/shott-fonts uv run --with pillow --with cairosvg \
        python scripts/appstore_screens.py /tmp/ui-shots

Writes, under docs/launch/:

    appstore/iphone-69/NN-key.png   1320 x 2868, the 6.9-inch set (display type APP_IPHONE_67)
    appstore/iphone-61/NN-key.png   1206 x 2622, the 6.3 and 6.1-inch set (display type APP_IPHONE_61)
    readme/NAME.png                 600 px wide captures for README.md

and site/public/screens/NAME.jpg, 640 px wide captures for the website.

Every app screen is a capture. The script stops when a slide has no matching file, so it can not
ship an invented screen. Each slide picks the first file whose name matches its patterns in SLIDES.

Captions follow Guideline 2.3.7: no prices and no price words. The script checks them.
Output is RGB with no alpha, as App Store Connect requires. The phone is drawn here.
"""

from __future__ import annotations

import argparse
import sys
from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageDraw

import store_kit as k

OUT_DIR = k.ROOT / "docs" / "launch"
SIZE = (1320, 2868)
SETS = {"iphone-69": (1320, 2868), "iphone-61": (1206, 2622)}
PRICE_WORDS = ("free", "$", "price", "discount", "sale", "cheap")
README = {"home": ("*home-empty-light*",), "editor": ("*6-ready-to-copy*",),
          "backdrop": ("*3-backdrop-panel*",), "redact": ("*2-box-drawn*",)}
# The website's phone screens (site/public/screens), so shott.duyet.net always shows the current app.
SITE = {"home": ("*home-empty-light*",), "editor": ("*6-ready-to-copy*",), "backdrop": ("*3-backdrop-panel*",),
        "redact": ("*2-box-drawn*",), "text": ("*2-text-copied*",)}
SITE_DIR = k.ROOT / "site" / "public" / "screens"


@dataclass(frozen=True)
class Slide:
    key: str
    lines: tuple[str, ...]  # *stars* mark the bold words
    sub: str
    patterns: tuple[str, ...]
    pastel: str


# The crop panel is not a slide: its "Free" chip reads as a price word in a store screenshot.
SLIDES = [
    Slide("beautiful", ("Make your screenshot", "*beautiful*"), "Blur private info, add a backdrop, then copy.",
          ("*6-ready-to-copy*",), "lavender"),
    Slide("backdrop", ("Pick a", "*backdrop*"), "Gradients, wallpapers or your own photo.",
          ("*image-backdrops*",), "mustard"),
    Slide("redact", ("Blur and redact", "*private info*"), "Emails and keys hide on open. Pixelate or erase too.",
          ("*2-box-drawn*",), "mint"),
    # The UI test grabs six frames around the Copied confirmation. Which frame holds it depends on
    # the run's timing, so look at the frames before you render from a new artifact.
    Slide("copy", ("*Copy* it", "anywhere"), "A full-resolution PNG, ready to paste.",
          ("*7-copied-frame-3*",), "blush"),
    Slide("arrow", ("Point at", "*what matters*"), "Draw an arrow, then bend it, color it or make it bold.",
          ("*2-arrow-drawn", "*2-arrow-drawn*"), "lavender"),
    Slide("open", ("Start from any", "*screenshot*"), "Or paste, pick a photo, or open a file.",
          ("*home-empty-light*",), "sky"),
    Slide("hidden", ("Private details,", "*hidden* for you"), "Emails, keys and cards hide when you open.",
          ("*2-auto-hidden*",), "blush"),
    Slide("dark", ("Easy on the eyes", "*after dark*"), "The editor follows your system appearance.",
          ("*editor-dark*",), "mint"),
]


def check_captions() -> None:
    for slide in SLIDES:
        text = " ".join(slide.lines + (slide.sub,)).lower()
        hit = [word for word in PRICE_WORDS if word in text]
        if hit:
            raise SystemExit(f"slide {slide.key}: caption has price words {hit} (Guideline 2.3.7)")


MARGIN = 100
CARD_TOP = 690


def type_size() -> float:
    """One headline size for the whole set, so the slides line up in the store row."""
    return k.fit_rich([line for slide in SLIDES for line in slide.lines], SIZE[0] - MARGIN * 2, 132)


def compose(slide: Slide, shot: Path, size: float) -> Image.Image:
    w, h = SIZE
    img = Image.new("RGBA", SIZE, k.PAGE + (255,))
    for i, line in enumerate(slide.lines):
        k.draw_rich(img, (MARGIN, 300 + i * size * 1.14), line, size, k.INK)
    sub_y = 300 + (len(slide.lines) - 1) * size * 1.14 + 104
    ImageDraw.Draw(img).text((MARGIN + 4, sub_y), slide.sub, font=k.sans(46, 400), fill=k.MUTED, anchor="ls")
    k.card(img, (56, CARD_TOP, w - 56, h + 200), 130, k.PASTELS[slide.pastel])
    phone_top = CARD_TOP + 100
    height = h + 30 - phone_top  # the phone runs just past the bottom edge
    k.place_phone(img, shot, (w / 2, phone_top + height / 2), height)
    return img.convert("RGB")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("directory", type=Path, help="folder with the ui-screenshots artifact")
    parser.add_argument("--out", type=Path, default=OUT_DIR)
    args = parser.parse_args()
    check_captions()
    store = args.out / "appstore"
    for name in SETS:
        (store / name).mkdir(parents=True, exist_ok=True)
        for old in (store / name).glob("*.png"):
            old.unlink()
    type_px = type_size()
    for index, slide in enumerate(SLIDES, 1):
        shot = k.find_shot(args.directory, slide.patterns)
        image = compose(slide, shot, type_px)
        for name, size in SETS.items():
            out = image if size == SIZE else image.resize(size, Image.LANCZOS)
            assert out.size == size and out.mode == "RGB"
            out.save(store / name / f"{index:02d}-{slide.key}.png", optimize=True)
        print(f"{index:02d}-{slide.key}: {shot.name}")

    readme = args.out / "readme"
    readme.mkdir(parents=True, exist_ok=True)
    for name, patterns in README.items():
        shot = k.find_shot(args.directory, patterns)
        capture = Image.open(shot).convert("RGB")
        capture.resize((600, round(600 * capture.height / capture.width)), Image.LANCZOS).save(readme / f"{name}.png", optimize=True)
        print(f"readme/{name}: {shot.name}")

    SITE_DIR.mkdir(parents=True, exist_ok=True)
    for old in SITE_DIR.glob("*.jpg"):
        old.unlink()
    for name, patterns in SITE.items():
        shot = k.find_shot(args.directory, patterns)
        capture = Image.open(shot).convert("RGB")
        size = (640, round(640 * capture.height / capture.width))
        capture.resize(size, Image.LANCZOS).save(SITE_DIR / f"{name}.jpg", quality=85, optimize=True, progressive=True)
        print(f"site/{name}: {shot.name}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
