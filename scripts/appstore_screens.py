#!/usr/bin/env python3
"""Compose 6.9-inch App Store screenshots (1320x2868) from simulator UI-test PNGs.

    uv run --with pillow --with cairosvg python scripts/appstore_screens.py [SCREENSHOT_DIR] \
        [--out DIR] [--slides beautify,backdrops,...]

SCREENSHOT_DIR holds the PNGs the UI tests attach (the CI artifact "ui-screenshots"). Each slide
picks the first file whose name matches its patterns in SLIDES below. A slide with no match is
rendered from an SVG in design/mockups/ when one matches, else from a drawn placeholder, and the
output goes to a "-placeholder" folder so it can not be uploaded by mistake.

Slides that show a feature still marked "coming soon" (redact, text, pro) are in COMING_SOON.
Leave them out with --slides until the build has the feature. Apple rejects screenshots of
features the binary lacks.

Output is RGB with no alpha, as App Store Connect requires. The device frame is drawn here.
Headlines, fonts and colors follow the Midnight Iris identity in launch_common.py.
"""

from __future__ import annotations

import argparse
import fnmatch
import io
import sys
from dataclasses import dataclass
from pathlib import Path

import cairosvg
from PIL import Image, ImageDraw

import launch_common as c

ROOT = Path(__file__).resolve().parent.parent
MOCKUPS = ROOT / "design" / "mockups"
OUT_DIR = ROOT / "docs" / "launch" / "art" / "appstore"

SIZE = (1320, 2868)
SCREEN_RATIO = 1179 / 2556  # iPhone screen width over height
COMING_SOON = {"redact", "text", "pro"}


@dataclass(frozen=True)
class Slide:
    key: str
    lines: tuple[str, str]
    patterns: tuple[str, ...]  # matched against file names, case-insensitive
    colors: tuple[tuple, tuple, tuple]  # the backdrop of the placeholder
    glow: tuple[float, float]  # where the background light sits


SLIDES = [
    Slide("beautify", ("Beautify a screenshot", "in a few taps"), ("*beautify*", "*editor*", "01*"),
          (c.IRIS_LIGHT, c.IRIS, c.CYAN), (0.3, 0.9)),
    Slide("backdrops", ("Gradients, wallpapers,", "and your own colors"), ("*backdrop*", "*gradient*", "02*"),
          ((251, 146, 60), (236, 72, 153), (124, 58, 237)), (0.7, 0.9)),
    Slide("redact", ("Hide what is", "private"), ("*redact*", "*pixelate*", "03*"),
          (c.INDIGO, c.IRIS, (232, 121, 249)), (0.3, 0.85)),
    Slide("text", ("Copy text and", "read QR codes"), ("*text*", "*ocr*", "*qr*", "04*"),
          ((45, 212, 191), (14, 165, 233), (30, 58, 138)), (0.7, 0.85)),
    Slide("share", ("Open from the", "share sheet"), ("*share*", "*action*", "05*"),
          ((244, 114, 182), (192, 132, 252), (96, 165, 250)), (0.3, 0.9)),
    Slide("pro", ("Pay once.", "Keep it for good."), ("*pro*", "*paywall*", "*unlock*", "06*"),
          (c.DEEP, c.IRIS, c.IRIS_LIGHT), (0.7, 0.9)),
]


def mesh_colors(a, b, c3) -> list[list[tuple]]:
    def mix(p, q):
        return tuple((x + y) // 2 for x, y in zip(p, q))
    return [[a, mix(a, b), b, mix(b, c3)], [mix(a, b), b, mix(b, c3), c3], [b, mix(b, c3), c3, c3]]


def find_file(directory: Path | None, slide: Slide, exts: tuple[str, ...]) -> Path | None:
    if not directory or not directory.is_dir():
        return None
    files = sorted(p for p in directory.rglob("*") if p.suffix.lower() in exts)
    for pattern in slide.patterns:
        for path in files:
            if fnmatch.fnmatch(path.stem.lower(), pattern):
                return path
    return None


def load_screen(path: Path, width: int, height: int) -> Image.Image:
    if path.suffix.lower() == ".svg":
        png = cairosvg.svg2png(url=str(path), output_width=width)
        img = Image.open(io.BytesIO(png)).convert("RGBA")
    else:
        img = Image.open(path).convert("RGBA")
    if abs(img.width / img.height - SCREEN_RATIO) > 0.03:
        print(f"  warning: {path.name} is {img.width}x{img.height}, not an iPhone portrait ratio. Cropping.")
    scale = width / img.width
    img = img.resize((width, round(img.height * scale)), Image.LANCZOS)
    return img.crop((0, 0, width, height)) if img.height >= height else _pad(img, width, height)


def _pad(img: Image.Image, width: int, height: int) -> Image.Image:
    out = Image.new("RGBA", (width, height), (242, 242, 247, 255))
    out.alpha_composite(img, (0, 0))
    return out


def placeholder_screen(slide: Slide, width: int, height: int) -> Image.Image:
    screen = c.beautified((width, height), mesh_colors(*slide.colors), redact=slide.key == "redact")
    if slide.key in {"beautify", "backdrops", "pro", "text"}:
        bar = c.copy_bar(round(width * 0.84), width / 400)
        screen.alpha_composite(bar, (round((width - bar.width) / 2), round(height - bar.height - width * 0.075)))
    if slide.key == "text":
        toast = c.chip("Copied 3 lines", c.font("semibold", width * 0.05), (255, 255, 255, 235), text_fill=c.BG, pad=(width * 0.05, width * 0.025))
        screen.alpha_composite(toast, (round((width - toast.width) / 2), round(height * 0.052)))
    if slide.key == "share":
        sheet = Image.new("RGBA", (width, round(height * 0.26)), (0, 0, 0, 0))
        ImageDraw.Draw(sheet).rounded_rectangle((0, 0, width - 1, sheet.height + width * 0.1), radius=width * 0.06, fill=(250, 250, 253, 255))
        ImageDraw.Draw(sheet).text((width * 0.08, sheet.height * 0.3), "Edit in Shott", font=c.font("semibold", width * 0.055), fill=c.BG, anchor="lm")
        screen.alpha_composite(sheet, (0, height - sheet.height))
    return screen


def fit_font(weight: str, text: str, max_width: float, start: float) -> object:
    size = start
    while size > 40 and c.font(weight, size).getlength(text) > max_width:
        size -= 2
    return c.font(weight, size)


def compose(slide: Slide, index: int, screen_img: Image.Image | None, sw: int, sh: int) -> Image.Image:
    w, h = SIZE
    gx, gy = slide.glow
    img = c.night_background(SIZE, 40 + index, [
        (gx, gy, 0.75, c.IRIS, 0.7), (1 - gx, 1.0, 0.5, c.CYAN, 0.28),
        (0.5, 0.0, 0.5, c.INDIGO, 0.5), (gx, 0.55, 0.35, c.IRIS_LIGHT, 0.18)])
    c.sparkles(img, [(0.1 if index % 2 else 0.9, 0.3, 46), (0.88 if index % 2 else 0.12, 0.2, 30)])
    first, second = slide.lines
    f = fit_font("bold", max(slide.lines, key=len), w - 180, 118)
    c.draw_text(img, (w / 2, 250), first, f, c.WHITE, "ms")
    c.draw_gradient_text(img, (w / 2, 250 + f.size * 1.12), second, f, [c.IRIS_LIGHT, (112, 140, 255), c.CYAN], "ms")
    bezel = round(sw * 0.02)
    screen = screen_img or placeholder_screen(slide, sw, sh)
    body = c.phone(screen, bezel, sw * 0.15 + bezel)
    framed = c.with_shadow(body, blur=60, dy=40, color=(30, 20, 150), alpha=0.6)
    top = 640
    img.alpha_composite(framed, (round(w / 2 - framed.width / 2), top - (framed.height - body.height) // 2))
    return c.finish(img, SIZE)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("directory", nargs="?", type=Path, help="folder with the simulator UI-test PNGs")
    parser.add_argument("--out", type=Path, default=OUT_DIR)
    parser.add_argument("--slides", default=",".join(s.key for s in SLIDES), help="comma list of slide keys")
    args = parser.parse_args()

    wanted = [k.strip() for k in args.slides.split(",") if k.strip()]
    unknown = set(wanted) - {s.key for s in SLIDES}
    if unknown:
        parser.error(f"unknown slides: {sorted(unknown)}")
    sw = 1000
    sh = round(sw / SCREEN_RATIO)
    print(f"font: {c.font_family()[0]}")
    placeholders = 0
    for index, slide in enumerate(SLIDES, 1):
        if slide.key not in wanted:
            continue
        real = find_file(args.directory, slide, (".png", ".jpg", ".jpeg"))
        mock = None if real else find_file(MOCKUPS, slide, (".svg", ".png"))
        source = real or mock
        screen = load_screen(source, sw, sh) if source else None
        label = f"{source}" if source else "placeholder"
        out_dir = args.out if source else args.out.with_name(args.out.name + "-placeholder")
        out_dir.mkdir(parents=True, exist_ok=True)
        image = compose(slide, index, screen, sw, sh)
        assert image.size == SIZE and image.mode == "RGB"
        path = out_dir / f"{index:02d}-{slide.key}.png"
        image.save(path, optimize=True)
        note = " (feature is coming soon, check the build before you upload)" if slide.key in COMING_SOON else ""
        print(f"wrote {path} from {label}{note}")
        placeholders += source is None
    if placeholders:
        print(f"{placeholders} slide(s) used placeholders. Rerun with the CI artifact once it exists:\n"
              f"  gh run download <run-id> -n ui-screenshots -D /tmp/ui-shots\n"
              f"  uv run --with pillow --with cairosvg python scripts/appstore_screens.py /tmp/ui-shots")
    return 0


if __name__ == "__main__":
    sys.exit(main())
