"""Shared drawing helpers for the Shott launch art and App Store screenshots.

Midnight Iris identity: near-black #0B0B10, iris #6C5CFF and #8E80FF, an iris to indigo
to cyan mesh. Everything is deterministic: no clocks, and every random source is seeded.

Not run on its own. Import it from launch_art.py or appstore_screens.py.
"""

from __future__ import annotations

import os
import random
from functools import lru_cache
from pathlib import Path

import cairosvg
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

# Palette
BG = (11, 11, 16)
IRIS = (108, 92, 255)
IRIS_LIGHT = (142, 128, 255)
INDIGO = (49, 46, 190)
DEEP = (28, 24, 96)
CYAN = (34, 211, 238)
WHITE = (255, 255, 255)
MUTED = (178, 176, 206)

# Fonts: Inter if installed (or in SHOTT_FONT_DIR), then Noto Sans, Liberation Sans, DejaVu Sans.
# Never claim SF. The committed PNGs were rendered with the font named in each script's log line.
FONT_DIRS = [
    os.environ.get("SHOTT_FONT_DIR", ""),
    "/usr/share/fonts/truetype/inter", "/usr/share/fonts/opentype/inter",
    "/usr/local/share/fonts", str(Path.home() / ".fonts"), str(Path.home() / ".local/share/fonts"),
]
FAMILIES = [
    ("Inter", {"regular": "Inter-Regular.ttf", "medium": "Inter-Medium.ttf",
               "semibold": "Inter-SemiBold.ttf", "bold": "Inter-Bold.ttf"}),
    ("Noto Sans", {"regular": "NotoSans-Regular.ttf", "medium": "NotoSans-Regular.ttf",
                   "semibold": "NotoSans-Bold.ttf", "bold": "NotoSans-Bold.ttf"}),
    ("Liberation Sans", {"regular": "LiberationSans-Regular.ttf", "medium": "LiberationSans-Regular.ttf",
                         "semibold": "LiberationSans-Bold.ttf", "bold": "LiberationSans-Bold.ttf"}),
    ("DejaVu Sans", {"regular": "DejaVuSans.ttf", "medium": "DejaVuSans.ttf",
                     "semibold": "DejaVuSans-Bold.ttf", "bold": "DejaVuSans-Bold.ttf"}),
]
SYSTEM_ROOTS = ["/usr/share/fonts", "/usr/local/share/fonts"]


def _find(name: str) -> str | None:
    for directory in FONT_DIRS:
        if directory and (Path(directory) / name).exists():
            return str(Path(directory) / name)
    for root in SYSTEM_ROOTS:
        for hit in Path(root).rglob(name):
            return str(hit)
    return None


@lru_cache(maxsize=1)
def font_family() -> tuple[str, dict[str, str]]:
    for family, files in FAMILIES:
        paths = {weight: _find(file) for weight, file in files.items()}
        if all(paths.values()):
            return family, paths  # type: ignore[return-value]
    raise SystemExit("No usable font found. Install Inter, Noto Sans, Liberation Sans or DejaVu Sans.")


def font(weight: str, size: float) -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(font_family()[1][weight], max(1, round(size)))


# Pixels and masks


def rrect_mask(size: tuple[int, int], radius: float, ss: int = 4) -> Image.Image:
    w, h = size
    mask = Image.new("L", (w * ss, h * ss), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, w * ss - 1, h * ss - 1), radius=radius * ss, fill=255)
    return mask.resize((w, h), Image.LANCZOS)


def round_corners(img: Image.Image, radius: float) -> Image.Image:
    out = img.convert("RGBA")
    out.putalpha(ImageChops.multiply(out.getchannel("A"), rrect_mask(out.size, radius)))
    return out


def with_shadow(img: Image.Image, blur: float, dy: float, color=(0, 0, 0), alpha: float = 0.5,
                spread: float = 0) -> Image.Image:
    """Return img on a transparent canvas with a blurred drop shadow, padded so nothing is cut."""
    pad = int(blur * 3 + abs(dy) + spread + 4)
    out = Image.new("RGBA", (img.width + pad * 2, img.height + pad * 2), (0, 0, 0, 0))
    a = img.getchannel("A")
    if spread:
        a = a.filter(ImageFilter.MaxFilter(int(spread) * 2 + 1))
    shadow = Image.new("RGBA", out.size, color + (0,))
    mask = Image.new("L", out.size, 0)
    mask.paste(a, (pad, pad + int(dy)))
    mask = mask.filter(ImageFilter.GaussianBlur(blur)).point(lambda v: int(v * alpha))
    shadow.putalpha(mask)
    out.alpha_composite(shadow)
    out.alpha_composite(img, (pad, pad))
    return out


def paste_center(base: Image.Image, layer: Image.Image, center: tuple[float, float], angle: float = 0) -> None:
    if angle:
        layer = layer.rotate(angle, resample=Image.BICUBIC, expand=True)
    base.alpha_composite(layer, (round(center[0] - layer.width / 2), round(center[1] - layer.height / 2)))


def grain(size: tuple[int, int], seed: int, strength: int = 10) -> Image.Image:
    """Fine monochrome noise, seeded, as an RGBA layer with low alpha."""
    rng = random.Random(seed)
    noise = Image.frombytes("L", size, rng.randbytes(size[0] * size[1]))
    layer = Image.new("RGBA", size, (255, 255, 255, 0))
    layer.putalpha(noise.point(lambda v: strength if v > 127 else 0))
    return layer


def mesh(size: tuple[int, int], colors: list[list[tuple]], blur: float | None = None) -> Image.Image:
    """A smooth mesh gradient: a small color grid, upscaled bicubic, then blurred."""
    rows, cols = len(colors), len(colors[0])
    small = Image.new("RGB", (cols, rows))
    for y, row in enumerate(colors):
        for x, c in enumerate(row):
            small.putpixel((x, y), c)
    big = small.resize(size, Image.BICUBIC)
    return big.filter(ImageFilter.GaussianBlur(blur if blur is not None else min(size) / 12)).convert("RGBA")


def glow(base: Image.Image, center: tuple[float, float], radius: float, color, alpha: float = 0.5) -> None:
    layer = Image.new("RGBA", base.size, (0, 0, 0, 0))
    mask = Image.new("L", base.size, 0)
    x, y = center
    ImageDraw.Draw(mask).ellipse((x - radius, y - radius, x + radius, y + radius), fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(radius * 0.55)).point(lambda v: int(v * alpha))
    layer = Image.new("RGBA", base.size, color + (0,))
    layer.putalpha(mask)
    base.alpha_composite(layer)


def night_background(size: tuple[int, int], seed: int, glows: list[tuple]) -> Image.Image:
    """Near-black base with iris, indigo and cyan light. glows: (fx, fy, radius_fraction, color, alpha)."""
    w, h = size
    img = Image.new("RGBA", size, BG + (255,))
    for fx, fy, rf, color, alpha in glows:
        glow(img, (fx * w, fy * h), rf * max(w, h), color, alpha)
    img.alpha_composite(grain(size, seed, 9))
    return img


def sparkle(size: int, color=(255, 255, 255), opacity: float = 1.0, halo: bool = True) -> Image.Image:
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 100 100">'
           f'<path d="M50 0 C53 35 65 47 100 50 C65 53 53 65 50 100 C47 65 35 53 0 50 C35 47 47 35 50 0Z" '
           f'fill="rgb({color[0]},{color[1]},{color[2]})" fill-opacity="{opacity}"/></svg>')
    star = Image.open(__import__("io").BytesIO(cairosvg.svg2png(bytestring=svg.encode()))).convert("RGBA")
    if not halo:
        return star
    pad = size // 2
    out = Image.new("RGBA", (size + pad * 2, size + pad * 2), (0, 0, 0, 0))
    h = out.copy()
    h.paste(star, (pad, pad))
    h = h.filter(ImageFilter.GaussianBlur(size / 4))
    out.alpha_composite(h)
    out.alpha_composite(star, (pad, pad))
    return out


def sparkles(base: Image.Image, spots: list[tuple[float, float, float]], color=WHITE) -> None:
    for fx, fy, size in spots:
        s = sparkle(round(size), color, 0.95)
        base.alpha_composite(s, (round(fx * base.width - s.width / 2), round(fy * base.height - s.height / 2)))


# Text


def text_size(txt: str, f: ImageFont.FreeTypeFont) -> tuple[int, int]:
    box = f.getbbox(txt)
    return box[2] - box[0], box[3] - box[1]


def draw_text(base: Image.Image, xy: tuple[float, float], txt: str, f: ImageFont.FreeTypeFont,
              fill=WHITE, anchor: str = "ls") -> None:
    ImageDraw.Draw(base).text(xy, txt, font=f, fill=fill, anchor=anchor)


def draw_gradient_text(base: Image.Image, xy: tuple[float, float], txt: str, f: ImageFont.FreeTypeFont,
                       colors: list[tuple], anchor: str = "ls") -> None:
    mask = Image.new("L", base.size, 0)
    ImageDraw.Draw(mask).text(xy, txt, font=f, fill=255, anchor=anchor)
    box = mask.getbbox()
    if not box:
        return
    grad = Image.new("RGBA", base.size, (0, 0, 0, 0))
    strip = Image.new("RGB", (len(colors), 1))
    for i, c in enumerate(colors):
        strip.putpixel((i, 0), c)
    strip = strip.resize((box[2] - box[0], 1), Image.BICUBIC).resize((box[2] - box[0], box[3] - box[1]))
    grad.paste(strip, (box[0], box[1]))
    grad.putalpha(mask)
    base.alpha_composite(grad)


def pill(base: Image.Image, xy: tuple[float, float], txt: str, f: ImageFont.FreeTypeFont,
         fill, text_fill=WHITE, pad: tuple[float, float] = (28, 16), outline=None, anchor: str = "lt") -> tuple[int, int, int, int]:
    """Draw a pill with text. Returns its box (x0, y0, x1, y1)."""
    tw = f.getlength(txt)
    asc, desc = f.getmetrics()
    w, h = round(tw + pad[0] * 2), round(asc + desc + pad[1] * 2 - 6)
    x, y = xy
    if anchor[0] == "m":
        x -= w / 2
    elif anchor[0] == "r":
        x -= w
    x0, y0 = round(x), round(y)
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(layer).rounded_rectangle((0, 0, w - 1, h - 1), radius=h / 2, fill=fill,
                                            outline=outline, width=max(2, round(h / 28)) if outline else 0)
    base.alpha_composite(layer, (x0, y0))
    ImageDraw.Draw(base).text((x0 + w / 2, y0 + h / 2 + 1), txt, font=f, fill=text_fill, anchor="mm")
    return x0, y0, x0 + w, y0 + h


# The synthetic screenshot. Invented content only: fake key, example.com address.

RAW_SIZE = (590, 1278)


def raw_screenshot(size: tuple[int, int] = RAW_SIZE) -> tuple[Image.Image, dict[str, tuple[int, int, int, int]]]:
    """A plain light-mode iPhone screenshot. Returns the image and the rects of the sensitive rows."""
    w, h = size
    k = w / 590
    img = Image.new("RGBA", size, (242, 242, 247, 255))
    d = ImageDraw.Draw(img)
    ink, sub = (22, 22, 28), (120, 120, 132)
    d.text((56 * k, 52 * k), "9:41", font=font("semibold", 25 * k), fill=ink, anchor="lm")
    d.rounded_rectangle((w - 118 * k, 42 * k, w - 56 * k, 62 * k), radius=6 * k, outline=ink, width=max(1, round(2 * k)))
    d.rounded_rectangle((w - 114 * k, 46 * k, w - 84 * k, 58 * k), radius=3 * k, fill=ink)
    d.text((40 * k, 150 * k), "Deploy notes", font=font("bold", 50 * k), fill=ink, anchor="ls")
    d.text((40 * k, 196 * k), "Updated today", font=font("regular", 24 * k), fill=sub, anchor="ls")

    def card(y0: float, rows: list[tuple[str, str]], sensitive: bool = False) -> dict[str, tuple[int, int, int, int]]:
        rh = 92 * k
        rects: dict[str, tuple[int, int, int, int]] = {}
        d.rounded_rectangle((28 * k, y0, w - 28 * k, y0 + rh * len(rows)), radius=26 * k, fill=(255, 255, 255, 255))
        for i, (label, value) in enumerate(rows):
            y = y0 + i * rh
            d.text((56 * k, y + rh / 2), label, font=font("medium", 26 * k), fill=ink, anchor="lm")
            d.text((w - 56 * k, y + rh / 2), value, font=font("semibold" if sensitive else "regular", 26 * k if sensitive else 24 * k),
                   fill=ink if sensitive else sub, anchor="rm")
            if i:
                d.line((56 * k, y, w - 28 * k, y), fill=(226, 226, 232), width=max(1, round(k)))
            rects[label] = (round(28 * k), round(y + 6 * k), round(w - 28 * k), round(y + rh - 6 * k))
        return rects

    rects = card(262 * k, [("Server", "prod-eu-1"), ("Region", "eu-west"), ("Branch", "main")])
    rects.update(card(580 * k, [("API key", "sk_demo_4eC39HqLyjWDarj"), ("Email", "alex@example.com")], sensitive=True))
    d.text((40 * k, 826 * k), "Next steps", font=font("semibold", 28 * k), fill=ink, anchor="ls")
    for i, line in enumerate(["Rotate the key before Friday.", "Share the new address with the team.",
                              "Check the dashboard after the deploy."]):
        y = 872 * k + i * 54 * k
        d.ellipse((42 * k, y - 8 * k, 58 * k, y + 8 * k), fill=IRIS)
        d.text((76 * k, y), line, font=font("regular", 25 * k), fill=ink, anchor="lm")
    d.rounded_rectangle((w / 2 - 74 * k, h - 24 * k, w / 2 + 74 * k, h - 17 * k), radius=4 * k, fill=ink)
    return img, rects


def pixelate(img: Image.Image, box: tuple[int, int, int, int], block: int) -> Image.Image:
    out = img.copy()
    region = out.crop(box)
    small = region.resize((max(1, region.width // block), max(1, region.height // block)), Image.NEAREST)
    out.paste(small.resize(region.size, Image.NEAREST), box[:2])
    return out


def beautified(size: tuple[int, int], colors: list[list[tuple]], inset: float = 0.14, radius: float = 0.07,
               redact: bool = True, shadow: float = 0.5) -> Image.Image:
    """The 'after': the raw screenshot on a mesh backdrop, rounded, shadowed, with a pixelated strip."""
    w, h = size
    canvas = mesh(size, colors)
    shot, rects = raw_screenshot()
    if redact:
        first, last = rects["API key"], rects["Email"]
        box = (first[0] + 14, first[1], first[2] - 14, last[3])
        shot = pixelate(shot, box, 14)
        # the drag-selected box: an iris outline with a handle on each corner
        d = ImageDraw.Draw(shot)
        line = max(3, shot.width // 140)
        d.rounded_rectangle(box, radius=line * 3, outline=IRIS + (255,), width=line)
        r = line * 2
        for hx, hy in ((box[0], box[1]), (box[2], box[1]), (box[0], box[3]), (box[2], box[3])):
            d.ellipse((hx - r, hy - r, hx + r, hy + r), fill=WHITE + (255,), outline=IRIS + (255,), width=line)
    iw = round(w * (1 - 2 * inset))
    ih = round(iw * shot.height / shot.width)
    shot = shot.resize((iw, ih), Image.LANCZOS)
    shot = round_corners(shot, iw * radius)
    framed = with_shadow(shot, blur=w * 0.035, dy=w * 0.03, color=(8, 6, 40), alpha=shadow)
    cx = w / 2
    top = h * 0.455 - ih / 2
    canvas.alpha_composite(framed, (round(cx - framed.width / 2), round(top - (framed.height - ih) / 2)))
    return canvas


MESH_IRIS = [
    [IRIS_LIGHT, IRIS, (90, 80, 240), INDIGO],
    [IRIS, (74, 70, 230), (52, 120, 235), CYAN],
    [INDIGO, (60, 90, 225), CYAN, (110, 235, 245)],
]


# Device frame (drawn here, no Apple assets)


def phone(screen: Image.Image, bezel: float, body_radius: float) -> Image.Image:
    """A stylized phone around a screen image. Returns RGBA with a transparent surround."""
    sw, sh = screen.size
    w, h = round(sw + bezel * 2), round(sh + bezel * 2)
    body = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    # rim: a vertical gradient from lighter titanium to dark
    rim = Image.new("RGBA", (w, h), (0, 0, 0, 255))
    top = Image.new("RGBA", (1, 2), (86, 84, 104, 255))
    top.putpixel((0, 1), (30, 29, 40, 255))
    rim.paste(top.resize((w, h), Image.BICUBIC), (0, 0))
    rim.putalpha(rrect_mask((w, h), body_radius))
    body.alpha_composite(rim)
    inner = Image.new("RGBA", (w - 4, h - 4), (9, 9, 13, 255))
    inner.putalpha(rrect_mask(inner.size, body_radius - 2))
    body.alpha_composite(inner, (2, 2))
    scr = round_corners(screen, body_radius - bezel)
    body.alpha_composite(scr, (round(bezel), round(bezel)))
    # dynamic island
    iw, ih = sw * 0.27, sw * 0.075
    island = Image.new("RGBA", (round(iw), round(ih)), (0, 0, 0, 0))
    ImageDraw.Draw(island).rounded_rectangle((0, 0, island.width - 1, island.height - 1), radius=ih / 2, fill=(4, 4, 6, 255))
    body.alpha_composite(island, (round(w / 2 - iw / 2), round(bezel + sw * 0.03)))
    # side buttons
    d = ImageDraw.Draw(body)
    bw = max(2, round(bezel * 0.22))
    d.rounded_rectangle((w - bw, h * 0.26, w - 1, h * 0.26 + h * 0.1), radius=bw / 2, fill=(54, 52, 68, 255))
    d.rounded_rectangle((0, h * 0.2, bw, h * 0.2 + h * 0.045), radius=bw / 2, fill=(54, 52, 68, 255))
    d.rounded_rectangle((0, h * 0.27, bw, h * 0.27 + h * 0.075), radius=bw / 2, fill=(54, 52, 68, 255))
    return body


def copy_bar(width: int, scale: float) -> Image.Image:
    """The editor's bottom bar as a glass capsule with a Copy button. Drawn, not captured."""
    h = round(76 * scale)
    bar = Image.new("RGBA", (width, h), (0, 0, 0, 0))
    ImageDraw.Draw(bar).rounded_rectangle((0, 0, width - 1, h - 1), radius=h / 2, fill=(255, 255, 255, 52),
                                          outline=(255, 255, 255, 90), width=max(1, round(scale * 1.5)))
    btn_w = round(width * 0.62)
    btn = Image.new("RGBA", (btn_w, round(h * 0.76)), (0, 0, 0, 0))
    ImageDraw.Draw(btn).rounded_rectangle((0, 0, btn.width - 1, btn.height - 1), radius=btn.height / 2, fill=IRIS + (255,))
    f = font("semibold", 28 * scale)
    ImageDraw.Draw(btn).text((btn.width / 2, btn.height / 2 + 1), "Copy", font=f, fill=WHITE, anchor="mm")
    bar.alpha_composite(btn, (round((width - btn_w) / 2), round(h * 0.12)))
    return bar


def chip(txt: str, f: ImageFont.FreeTypeFont, fill, text_fill=WHITE, pad: tuple[float, float] = (22, 10)) -> Image.Image:
    w = round(f.getlength(txt) + pad[0] * 2)
    asc, desc = f.getmetrics()
    h = round(asc + desc + pad[1] * 2 - 4)
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(out).rounded_rectangle((0, 0, w - 1, h - 1), radius=h / 2, fill=fill)
    ImageDraw.Draw(out).text((w / 2, h / 2 + 1), txt, font=f, fill=text_fill, anchor="mm")
    return out


def finish(img: Image.Image, size: tuple[int, int]) -> Image.Image:
    out = img.resize(size, Image.LANCZOS).convert("RGB")
    assert out.size == size, (out.size, size)
    return out
