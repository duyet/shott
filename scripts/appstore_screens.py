#!/usr/bin/env python3
"""Compose the App Store screenshots from the real simulator PNGs of the CI artifact "ui-screenshots".

    gh run download <run-id> -R duyet/shott -n ui-screenshots -D /tmp/ui-shots
    SHOTT_FONT_DIR=~/.cache/shott-fonts uv run --with pillow --with cairosvg \
        python scripts/appstore_screens.py /tmp/ui-shots

Writes, under docs/launch/:

    appstore/iphone-69/NN-key.png   1320 x 2868, the 6.9-inch set (display type APP_IPHONE_67)
    appstore/iphone-61/NN-key.png   1206 x 2622, the 6.3 and 6.1-inch set (display type APP_IPHONE_61)
    readme/NAME.png                 600 px wide captures for README.md

and, for the website, site/public/screens/NAME.jpg (640 px wide crops of one feature each), NAME.gif for the
features that move, and site/src/screens.json with their sizes.

Every app screen is a capture. The script stops when a slide has no matching file, so it can not
ship an invented screen. Each slide picks the first file whose name matches its patterns in SLIDES.

Captions follow Guideline 2.3.7: no prices and no price words. The script checks them.
Output is RGB with no alpha, as App Store Connect requires. The phone is drawn here.
"""

from __future__ import annotations

import argparse
import fnmatch
import json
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
# The website shows demos, not whole phone screens: each capture is cropped to the part that shows its feature.
# A crop is (left, top, right, bottom) as fractions of the capture, so it follows the app's layout on every CI run.
# Each still is (patterns, crop), in the order the page shows them. text is the hold on a word that copies its text.
CANVAS = (0, 0.15, 1, 0.97)  # the editor below its top bar: the picture, its panel or bar
SITE = {
    "home": (("*home-empty-light*",), (0, 0.12, 1, 0.70)),
    "editor": (("*6-ready-to-copy*",), CANVAS),
    "backdrop": (("*3-backdrop-panel*",), (0, 0.14, 1, 0.72)),
    "redact": (("*2-box-drawn*",), (0, 0.15, 1, 0.57)),
    "hidden": (("*2-auto-hidden*",), (0, 0.13, 1, 0.58)),
    "arrow": (("*2-arrow-drawn",), (0, 0.28, 1, 0.74)),
    "crop": (("*2-crop-panel*",), (0, 0.14, 1, 0.97)),
    "text": (("*2-text-copied*",), (0, 0.13, 1, 0.55)),
    "recent": (("*home-recent*",), (0, 0.46, 1, 0.83)),
    "stack": (("*recent-stack-dark*",), (0, 0.72, 1, 0.97)),
    "dark": (("*editor-dark*",), CANVAS),
    "share": (("*3-edit-in-shott-listed*",), (0, 0.10, 1, 0.98)),
}
# Looping GIFs for the features that move, named like their still. A group is a pattern tuple, or a string such as
# "gif-arrow-*" that takes every UI test frame of that name in order. A GIF with no frames in the artifact is skipped
# and the site shows the still, so the new frames appear after the next main CI run.
GIF_WIDTH = 480
GIF_MS, GIF_LAST_MS, GIF_COLORS = 800, 1800, 192
GIF_MAX_BYTES = 1_500_000
ANIMATIONS = {
    "backdrop": ((("*3-backdrop-panel*",), ("*4-third-gradient*",), ("*5-shadow-raised*",), ("*image-backdrops*",)), (0, 0.14, 1, 0.72)),
    "redact": ((("*2-box-drawn*",), ("*3-box-blurred*",), ("*3-box-pixelated*",), ("*3-box-redacted*",)), (0, 0.15, 1, 0.57)),
    "arrow": (("gif-arrow-*",), (0, 0.12, 1, 0.80)),
    # Frames 03 and 04 catch the turn mid-animation, so the GIF keeps the shot and its first quarter turn.
    "crop": ((("gif-crop-01",), ("gif-crop-02",)), (0, 0.14, 1, 0.97)),
    "editor": ((("*6-ready-to-copy*",), ("*7-copied-frame-2*",), ("*7-copied-frame-4*",), ("*8-back-home*",)), CANVAS),
}
SITE_DIR = k.ROOT / "site" / "public" / "screens"
MANIFEST = k.ROOT / "site" / "src" / "screens.json"  # sizes and which stills have a GIF, read by the page


def cropped(path: Path, box: tuple[float, float, float, float]) -> Image.Image:
    capture = Image.open(path).convert("RGB")
    w, h = capture.size
    return capture.crop((round(box[0] * w), round(box[1] * h), round(box[2] * w), round(box[3] * h)))


def scaled(image: Image.Image, width: int) -> Image.Image:
    return image.resize((width, round(width * image.height / image.width)), Image.LANCZOS)


def frames_for(directory: Path, groups: tuple) -> list[Path]:
    paths: list[Path] = []
    for group in groups:
        if isinstance(group, str):
            paths += [p for p in sorted(directory.rglob("*.png")) if fnmatch.fnmatch(p.stem.lower(), group)]
        else:
            paths.append(k.find_shot(directory, group))
    return paths


def write_gif(frames: list[Image.Image], out: Path) -> None:
    base = scaled(frames[0], GIF_WIDTH).size
    pics = [f.resize(base, Image.LANCZOS).quantize(GIF_COLORS) for f in frames]
    times = [GIF_MS] * (len(pics) - 1) + [GIF_LAST_MS]
    pics[0].save(out, save_all=True, append_images=pics[1:], duration=times, loop=0, optimize=True, disposal=1)
    if out.stat().st_size > GIF_MAX_BYTES:
        out.unlink()
        raise SystemExit(f"{out.name} is {GIF_MAX_BYTES} bytes or more: use fewer frames or colors")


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
    for old in [*SITE_DIR.glob("*.jpg"), *SITE_DIR.glob("*.gif")]:
        old.unlink()
    manifest: dict[str, dict] = {}
    for name, (patterns, box) in SITE.items():
        shot = k.find_shot(args.directory, patterns)
        still = scaled(cropped(shot, box), 640)
        still.save(SITE_DIR / f"{name}.jpg", quality=85, optimize=True, progressive=True)
        manifest[name] = {"w": still.width, "h": still.height, "gif": False}
        print(f"site/{name}: {shot.name}")
    for name, (groups, box) in ANIMATIONS.items():
        paths = frames_for(args.directory, groups)
        if len(paths) < 2:
            print(f"site/{name}.gif: skipped, {len(paths)} frame(s) in the artifact yet")
            continue
        write_gif([cropped(p, box) for p in paths], SITE_DIR / f"{name}.gif")
        manifest[name]["gif"] = True
        print(f"site/{name}.gif: {len(paths)} frames, {(SITE_DIR / f'{name}.gif').stat().st_size // 1024} KB")
    MANIFEST.write_text(json.dumps(manifest, indent=2) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
