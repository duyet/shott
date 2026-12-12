#!/usr/bin/env python3
"""Render the App Store product page header, the universal asset and the search results asset.

    gh run download <run-id> -R duyet/shott -n ui-screenshots -D /tmp/ui-shots
    SHOTT_FONT_DIR=~/.cache/shott-fonts uv run --with pillow --with cairosvg \
        python scripts/appstore_header.py /tmp/ui-shots [--guides]

Sizes and safe areas are Apple's (Creative assets specifications, and the Art Safe Area layer of
the Photoshop templates linked from developer.apple.com/app-store/asset-best-practices):

    header     3840 x 1646   safe 1646 x 661  at (1097, 493)
    universal  5244 x 2950   safe 1402 x 962  at (1921, 660)   serves both placements
    search     3840 x 2560   safe 2168 x 1030 at (836, 765)

The wordmark and the headline always sit inside the safe area, and the script stops if they do
not. On the search asset the two phones sit inside it too, because that card shows whole.
The phones hold real simulator screenshots: Home, a redaction, the finished shot and the Backdrop panel.
Output is RGB PNG with no alpha. --guides also writes *-guides.png with the safe area drawn.
"""

from __future__ import annotations

import argparse
import sys
from dataclasses import dataclass
from pathlib import Path

from PIL import Image, ImageDraw

import store_kit as k

OUT_DIR = k.ROOT / "docs" / "launch" / "appstore"
WORDMARK = "shott."
HEADLINE = "Screenshots that *keep secrets*"  # the site's hero says the same, site/src/pages/home.tsx
Box = tuple[int, int, int, int]

# Left to right: open an image, hide what is private, the finished shot, the backdrop that made it.
SHOTS = {
    "home": ("*home-empty-light*",),
    "redact": ("*2-line-erased*",),
    "finished": ("*6-ready-to-copy*",),
    "backdrop": ("*3-backdrop-panel*",),
}


@dataclass(frozen=True)
class Asset:
    key: str
    size: tuple[int, int]
    safe: Box

    @property
    def file(self) -> str:
        return f"{self.key}-{self.size[0]}x{self.size[1]}.png"


HEADER = Asset("header", (3840, 1646), (1097, 493, 2743, 1154))
UNIVERSAL = Asset("universal", (5244, 2950), (1921, 660, 3323, 1622))
SEARCH = Asset("search", (3840, 2560), (836, 765, 3004, 1795))


def union(*boxes: Box) -> Box:
    return min(b[0] for b in boxes), min(b[1] for b in boxes), max(b[2] for b in boxes), max(b[3] for b in boxes)


def require_inside(what: str, box: Box, safe: Box) -> None:
    if not (box[0] >= safe[0] and box[1] >= safe[1] and box[2] <= safe[2] and box[3] <= safe[3]):
        raise SystemExit(f"{what} {box} leaves the safe area {safe}")


def ground(size: tuple[int, int], step: int) -> Image.Image:
    """The warm page with a faint drafting grid."""
    img = Image.new("RGBA", size, k.PAGE + (255,))
    lines = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(lines)
    width = max(2, step // 80)
    for x in range(size[0] // 2 % step, size[0], step):
        d.line((x, 0, x, size[1]), fill=k.INK + (11,), width=width)
    for y in range(size[1] // 2 % step, size[1], step):
        d.line((0, y, size[0], y), fill=k.INK + (11,), width=width)
    img.alpha_composite(lines)
    return img


def lockup(img: Image.Image, box: Box, lines: list[str], type_px: float, mark_px: float, gap: float,
           center: bool = True) -> Box:
    """The shott. wordmark over the headline, centered in box or set flush left. Returns what it drew."""
    size = k.fit_rich(lines, box[2] - box[0], type_px)
    line_h = size * 1.16
    mark = k.sans(mark_px)
    mark_h = mark_px * 0.74  # the x-height band plus ascenders, which is what the eye centers
    total = mark_h + gap + line_h * (len(lines) - 1) + size * 0.95
    top = (box[1] + box[3]) / 2 - total / 2
    x = (box[0] + box[2]) / 2 if center else box[0]
    d = ImageDraw.Draw(img)
    anchor = "ms" if center else "ls"
    d.text((x, top + mark_h), WORDMARK, font=mark, fill=k.INK, anchor=anchor)
    drawn = [d.textbbox((x, top + mark_h), WORDMARK, font=mark, anchor=anchor)]
    for i, line in enumerate(lines):
        baseline = top + mark_h + gap + size * 0.74 + line_h * i
        drawn.append(k.draw_rich(img, (x, baseline), line, size, k.INK, center=center))
    return union(*drawn)


def header(shots: dict[str, Path]) -> tuple[Image.Image, dict[str, Box]]:
    a = HEADER
    w, h = a.size
    img = ground(a.size, 192)
    sx0, sy0, sx1, sy1 = a.safe
    cy = h / 2
    k.card(img, (150, 330, 1020, h + 200), 150, k.PASTELS["lavender"])
    k.card(img, (w - 1020, 330, w - 150, h + 200), 150, k.PASTELS["mustard"])
    k.place_phone(img, shots["home"], (330, cy + 250), 1000)
    k.place_phone(img, shots["redact"], (790, cy + 60), 1150)
    k.place_phone(img, shots["backdrop"], (w - 330, cy + 250), 1000)
    k.place_phone(img, shots["finished"], (w - 790, cy + 60), 1150)
    words = lockup(img, (sx0 + 50, sy0, sx1 - 50, sy1), [HEADLINE], 104, 330, 84)
    return img, {"wordmark and headline": words}


def universal(shots: dict[str, Path]) -> tuple[Image.Image, dict[str, Box]]:
    a = UNIVERSAL
    w, h = a.size
    img = ground(a.size, 262)
    sx0, sy0, sx1, sy1 = a.safe
    cy = (sy0 + sy1) / 2
    k.card(img, (330, 560, 1700, h + 300), 220, k.PASTELS["lavender"])
    k.card(img, (w - 1700, 560, w - 330, h + 300), 220, k.PASTELS["mustard"])
    k.place_phone(img, shots["home"], (640, cy + 640), 1500)
    k.place_phone(img, shots["redact"], (1330, cy + 330), 1740)
    k.place_phone(img, shots["backdrop"], (w - 640, cy + 640), 1500)
    k.place_phone(img, shots["finished"], (w - 1330, cy + 330), 1740)
    words = lockup(img, (sx0 + 30, sy0, sx1 - 30, sy1), ["Screenshots that", "*keep secrets*"], 136, 330, 96)
    return img, {"wordmark and headline": words}


def search(shots: dict[str, Path]) -> tuple[Image.Image, dict[str, Box]]:
    a = SEARCH
    w, h = a.size
    img = ground(a.size, 192)
    sx0, sy0, sx1, sy1 = a.safe
    cy = (sy0 + sy1) / 2
    k.card(img, (sx0 + 1060, 560, sx1 + 112, h - 560), 170, k.PASTELS["lavender"])
    words = lockup(img, (sx0 + 20, sy0, sx0 + 1040, sy1), ["Screenshots", "that *keep*", "*secrets*"], 160, 300, 96, center=False)
    redact = k.place_phone(img, shots["redact"], (sx0 + 1418, cy), 1014)
    finished = k.place_phone(img, shots["finished"], (sx0 + 1918, cy), 1014)
    return img, {"wordmark and headline": words, "the two phones": union(redact, finished)}


RENDER = {HEADER: header, UNIVERSAL: universal, SEARCH: search}


def with_guides(img: Image.Image, asset: Asset) -> Image.Image:
    out = img.copy()
    ImageDraw.Draw(out).rectangle(asset.safe, outline=(0, 200, 80), width=8)
    return out


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("directory", type=Path, help="folder with the ui-screenshots artifact")
    parser.add_argument("--out", type=Path, default=OUT_DIR)
    parser.add_argument("--guides", action="store_true", help="also write *-guides.png with the safe area drawn")
    args = parser.parse_args()
    shots = {key: k.find_shot(args.directory, patterns) for key, patterns in SHOTS.items()}
    for key, path in shots.items():
        print(f"{key}: {path.name}")
    args.out.mkdir(parents=True, exist_ok=True)
    for asset, render in RENDER.items():
        img, key_boxes = render(shots)
        for what, box in key_boxes.items():
            require_inside(f"{asset.key}: {what}", box, asset.safe)
        final = img.convert("RGB")
        assert final.size == asset.size
        final.save(args.out / asset.file, optimize=True)
        print(f"wrote {args.out / asset.file}")
        if args.guides:
            with_guides(final, asset).save(args.out / asset.file.replace(".png", "-guides.png"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
