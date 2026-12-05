"""Drawing kit for the App Store art: the app's pastel look, with real screenshots in a drawn phone or iPad.

Not run on its own. Import it from appstore_header.py or appstore_screens.py.

Every app screen in the art is a real simulator PNG from the CI artifact "ui-screenshots". Nothing
here draws app UI. The colors are read from App/Design/Theme.swift, so the store page can not drift
from the app. Everything is deterministic.

Type is Inter as the stand-in for SF Pro. Put InterVariable.ttf (github.com/rsms/inter) in
SHOTT_FONT_DIR. Without it the scripts stop, because a headline needs the light and the heavy weight.
"""

from __future__ import annotations

import fnmatch
import re
from functools import lru_cache
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

import launch_common as lc

ROOT = Path(__file__).resolve().parent.parent
THEME = ROOT / "App" / "Design" / "Theme.swift"
LIGHT, HEAVY = 300, 800  # Theme.headline mixes .light with .heavy
Color = tuple[int, int, int]


def rgb(value: str) -> Color:
    return tuple(int(value[i:i + 2], 16) for i in (0, 2, 4))  # type: ignore[return-value]


def _theme() -> tuple[Color, Color, dict[str, Color]]:
    """The light-mode page, ink and pastel card colors of App/Design/Theme.swift."""
    source = THEME.read_text()
    named = dict(re.findall(r"static let (\w+) = Color\(light: 0x([0-9A-Fa-f]{6})", source))
    pastels = dict(re.findall(r"case \.(\w+): Color\(light: 0x([0-9A-Fa-f]{6})", source))
    if "page" not in named or "ink" not in named or not pastels:
        raise SystemExit(f"{THEME} no longer declares page, ink and the Pastel colors the way store_kit.py reads them")
    return rgb(named["page"]), rgb(named["ink"]), {name: rgb(value) for name, value in pastels.items()}


PAGE, INK, PASTELS = _theme()
MUTED = tuple(round(i * 0.55 + p * 0.45) for i, p in zip(INK, PAGE))


# Type


@lru_cache(maxsize=1)
def font_path() -> str:
    path = lc._find("InterVariable.ttf")
    if not path:
        raise SystemExit("InterVariable.ttf not found. Download it from github.com/rsms/inter and set SHOTT_FONT_DIR.")
    return path


@lru_cache(maxsize=64)
def sans(size: float, weight: int = HEAVY) -> ImageFont.FreeTypeFont:
    f = ImageFont.truetype(font_path(), max(1, round(size)))
    f.set_variation_by_axes([32, weight])  # optical size 32 is the display cut
    return f


def runs(line: str) -> list[tuple[str, int]]:
    """Split "Make your *screenshots* shine" into light and heavy runs."""
    return [(part, HEAVY if i % 2 else LIGHT) for i, part in enumerate(line.split("*")) if part]


def rich_width(line: str, size: float) -> float:
    return sum(sans(size, weight).getlength(part) for part, weight in runs(line))


def fit_rich(lines: list[str], max_width: float, start: float) -> float:
    size = start
    while size > 24 and max(rich_width(line, size) for line in lines) > max_width:
        size -= 2
    return size


def draw_rich(img: Image.Image, xy: tuple[float, float], line: str, size: float, fill: Color,
              center: bool = False) -> tuple[int, int, int, int]:
    """Draw one line of mixed light and heavy text from its baseline. Returns the box of the ink."""
    x, y = xy
    if center:
        x -= rich_width(line, size) / 2
    d = ImageDraw.Draw(img)
    boxes = []
    for part, weight in runs(line):
        f = sans(size, weight)
        d.text((x, y), part, font=f, fill=fill, anchor="ls")
        if part.strip():
            boxes.append(d.textbbox((x, y), part, font=f, anchor="ls"))
        x += f.getlength(part)
    return min(b[0] for b in boxes), min(b[1] for b in boxes), max(b[2] for b in boxes), max(b[3] for b in boxes)


# Pixels


def over(base: Image.Image, layer: Image.Image, xy: tuple[float, float]) -> None:
    """alpha_composite that accepts a layer hanging off any edge."""
    x, y = round(xy[0]), round(xy[1])
    box = (max(0, -x), max(0, -y), min(layer.width, base.width - x), min(layer.height, base.height - y))
    if box[0] < box[2] and box[1] < box[3]:
        base.alpha_composite(layer.crop(box), (x + box[0], y + box[1]))


def shadow(base: Image.Image, mask: Image.Image, xy: tuple[float, float], blur: float, dy: float, alpha: float) -> None:
    """A soft warm shadow of mask, as cast on the page."""
    pad = round(blur * 3)
    m = Image.new("L", (mask.width + pad * 2, mask.height + pad * 2), 0)
    m.paste(mask, (pad, pad))
    m = m.filter(ImageFilter.GaussianBlur(blur)).point(lambda v: int(v * alpha))
    layer = Image.new("RGBA", m.size, (60, 40, 30, 0))
    layer.putalpha(m)
    over(base, layer, (xy[0] - pad, xy[1] - pad + dy))


def card(base: Image.Image, box: tuple[float, float, float, float], radius: float, color: Color) -> None:
    """A flat pastel card, like the ones on Home."""
    x0, y0, x1, y1 = (round(v) for v in box)
    layer = Image.new("RGBA", (x1 - x0, y1 - y0), color + (255,))
    layer.putalpha(lc.rrect_mask(layer.size, radius, ss=2))
    over(base, layer, (x0, y0))


# Real screenshots


def find_shot(directory: Path, patterns: tuple[str, ...]) -> Path:
    """The first PNG whose name matches a pattern, tried in order. Names are compared in lower case."""
    files = sorted(directory.rglob("*.png"))
    for pattern in patterns:
        for path in files:
            if fnmatch.fnmatch(path.stem.lower(), pattern):
                return path
    raise SystemExit(f"No screenshot in {directory} matches {patterns}. Download the ui-screenshots artifact first.")


def place_phone(base: Image.Image, shot: Path, center: tuple[float, float], height: float) -> tuple[int, int, int, int]:
    """A real screenshot inside a drawn phone of the given height. No Apple frame art is used. Returns its box."""
    screen = Image.open(shot).convert("RGBA")
    bezel = height * 0.011
    sh = round(height - bezel * 2)
    sw = round(sh * screen.width / screen.height)
    body = lc.phone(screen.resize((sw, sh), Image.LANCZOS), bezel, sw * 0.145 + bezel)
    x, y = round(center[0] - body.width / 2), round(center[1] - body.height / 2)
    shadow(base, body.getchannel("A"), (x, y), blur=height * 0.03, dy=height * 0.028, alpha=0.22)
    over(base, body, (x, y))
    return x, y, x + body.width, y + body.height


def place_tablet(base: Image.Image, shot: Path, center: tuple[float, float], height: float) -> tuple[int, int, int, int]:
    """A real screenshot inside a drawn iPad of the given height: even bezels, no notch. Returns its box."""
    screen = Image.open(shot).convert("RGBA")
    bezel = height * 0.02
    sh = round(height - bezel * 2)
    sw = round(sh * screen.width / screen.height)
    radius = sw * 0.03
    w, h = round(sw + bezel * 2), round(sh + bezel * 2)
    body = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    # the rim, lighter at the top like the phone's
    rim = Image.new("RGBA", (2, 2))
    rim.putdata([(86, 84, 104, 255)] * 2 + [(30, 29, 40, 255)] * 2)
    rim = rim.resize((w, h), Image.BICUBIC)
    rim.putalpha(lc.rrect_mask((w, h), radius + bezel))
    body.alpha_composite(rim)
    inner = Image.new("RGBA", (w - 4, h - 4), (9, 9, 13, 255))
    inner.putalpha(lc.rrect_mask(inner.size, radius + bezel - 2))
    body.alpha_composite(inner, (2, 2))
    body.alpha_composite(lc.round_corners(screen.resize((sw, sh), Image.LANCZOS), radius), (round(bezel), round(bezel)))
    x, y = round(center[0] - w / 2), round(center[1] - h / 2)
    shadow(base, body.getchannel("A"), (x, y), blur=height * 0.03, dy=height * 0.028, alpha=0.22)
    over(base, body, (x, y))
    return x, y, x + w, y + h
