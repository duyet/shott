#!/usr/bin/env python3
"""Render the Shott launch art into docs/launch/art/.

    uv run --with pillow --with cairosvg python scripts/launch_art.py

Four images, all deterministic (no clock, seeded noise):
    hero-1600x900.png          README, Product Hunt gallery, Open Graph
    social-card-1200x630.png   link previews
    instagram-1080x1350.png    Instagram and Threads
    app-store-1080.png         square "Get it on the App Store" card with the App Store link

Headline options considered:
    A  "Beautiful screenshots in three taps"  rejected, it is four taps on main
       (open latest, Backdrop, Done, Copy), so the claim would be false.
    B  "Make screenshots worth sharing"        chosen, true and says the outcome.
    C  "Your screenshots, finished."           too vague without the app name beside it.

Environment: SHOTT_FONT_DIR points at a folder with Inter-Regular/Medium/SemiBold/Bold.ttf.
"""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageDraw

import launch_common as c

OUT = Path(__file__).resolve().parent.parent / "docs" / "launch" / "art"
LINK = "apps.apple.com/app/id6841496062"
SS = 2  # supersampling


def phone_layer(height: int, ui: float) -> Image.Image:
    """The stylized phone showing a beautified screenshot and the Copy bar. height in work pixels."""
    bezel = height * 0.016
    sh = round(height - bezel * 2)
    sw = round(sh * 1179 / 2556)
    screen = c.beautified((sw, sh), c.MESH_IRIS, inset=0.12, radius=0.07)
    bar = c.copy_bar(round(sw * 0.84), ui)
    screen.alpha_composite(bar, (round((sw - bar.width) / 2), round(sh - bar.height - sw * 0.075)))
    body = c.phone(screen, bezel, sw * 0.15 + bezel)
    return c.with_shadow(body, blur=height * 0.04, dy=height * 0.03, color=(40, 30, 160), alpha=0.55)


def before_layer(width: int) -> Image.Image:
    """The raw screenshot: flat, square corners, a hairline border, a small shadow."""
    shot, _ = c.raw_screenshot()
    h = round(width * shot.height / shot.width)
    shot = shot.resize((width, h), Image.LANCZOS)
    ImageDraw.Draw(shot).rectangle((0, 0, width - 1, h - 1), outline=(255, 255, 255, 70), width=max(2, width // 150))
    return c.with_shadow(shot, blur=width * 0.06, dy=width * 0.05, color=(0, 0, 0), alpha=0.6)


def tag(label: str, size: float, iris: bool) -> Image.Image:
    fill = c.IRIS + (255,) if iris else (255, 255, 255, 40)
    return c.chip(label, c.font("semibold", size), fill)


def wordmark(img: Image.Image, x: float, y: float, size: float) -> None:
    star = c.sparkle(round(size * 0.95), c.IRIS_LIGHT, 1.0, halo=False)
    img.alpha_composite(star, (round(x - size * 0.5), round(y - size * 0.98)))
    c.draw_text(img, (x + size * 0.62, y), "Shott", c.font("bold", size), c.WHITE)


def device_group(img: Image.Image, cx: float, cy: float, ph: float, ui: float, angle: float = 5,
                 with_before: bool = True, before_dx: float = -0.62, before_dy: float = 0.2) -> None:
    """Draw the before card behind the phone, then the phone, then the Before and After tags."""
    phone = phone_layer(round(ph), ui)
    pw = ph * 0.475  # the phone body width, without the shadow padding
    if with_before:
        before = before_layer(round(ph * 0.27))
        c.paste_center(img, before, (cx + before_dx * pw, cy + before_dy * ph), angle=angle + 4)
        t = tag("Before", 22 * ui, False)
        img.alpha_composite(t, (round(cx + before_dx * pw - t.width / 2 - ph * 0.01), round(cy + before_dy * ph - ph * 0.27 * 1.08 - t.height * 2.0)))
    c.paste_center(img, phone, (cx, cy), angle=-angle)
    if with_before:
        a = tag("After", 22 * ui, True)
        img.alpha_composite(a, (round(cx + pw * 0.2), round(cy - ph * 0.5 - a.height * 0.2)))


def night(size: tuple[int, int], seed: int, glows: list[tuple]) -> Image.Image:
    return c.night_background((size[0] * SS, size[1] * SS), seed, glows)


def headline(img: Image.Image, x: float, y: float, size: float, anchor: str = "ls") -> None:
    f = c.font("bold", size)
    c.draw_text(img, (x, y), "Make screenshots", f, c.WHITE, anchor)
    c.draw_gradient_text(img, (x, y + size * 1.1), "worth sharing", f, [c.IRIS_LIGHT, (112, 140, 255), c.CYAN], anchor)


def hero(w: int, h: int, seed: int) -> Image.Image:
    """Wide layout, used for 1600x900 and 1200x630. Everything scales with the height."""
    s = h / 900 * SS
    img = night((w, h), seed, [(0.8, 0.5, 0.5, c.IRIS, 0.5), (1.0, 1.0, 0.42, c.CYAN, 0.3),
                               (0.62, 0.0, 0.32, c.INDIGO, 0.35), (0.05, 1.0, 0.3, c.DEEP, 0.45)])
    c.sparkles(img, [(0.48, 0.14, 30 * s), (0.55, 0.9, 20 * s), (0.97, 0.13, 26 * s), (0.36, 0.5, 0)] [:3])
    margin = 84 * s
    wordmark(img, margin + 30 * s, 112 * s, 44 * s)
    headline(img, margin, 360 * s, 84 * s)
    c.draw_text(img, (margin, 560 * s), "Add a backdrop, crop, and copy.", c.font("regular", 34 * s), c.MUTED)
    c.draw_text(img, (margin, 608 * s), "Private by design, on your iPhone.", c.font("regular", 34 * s), c.MUTED)
    c.pill(img, (margin, 724 * s), "Get it on the App Store", c.font("semibold", 30 * s), c.IRIS + (255,), pad=(34 * s, 20 * s))
    device_group(img, w * SS - 300 * s, h * SS * 0.5, 800 * s, ui=s * 0.9, before_dx=-0.95, before_dy=0.2)
    return c.finish(img, (w, h))


def instagram(w: int, h: int, seed: int) -> Image.Image:
    s = SS
    img = night((w, h), seed, [(0.55, 0.8, 0.6, c.IRIS, 0.55), (0.0, 1.0, 0.45, c.CYAN, 0.28),
                               (1.0, 0.45, 0.35, c.INDIGO, 0.35), (0.5, 0.05, 0.35, c.DEEP, 0.45)])
    c.sparkles(img, [(0.9, 0.34, 28 * s), (0.93, 0.62, 20 * s), (0.07, 0.5, 18 * s)])
    wordmark(img, 100 * s, 118 * s, 46 * s)
    t = c.chip("On the App Store", c.font("semibold", 28 * s), (255, 255, 255, 40), pad=(26 * s, 12 * s))
    img.alpha_composite(t, (round(w * s - 90 * s - t.width), round(118 * s - t.height * 0.8)))
    headline(img, 90 * s, 330 * s, 92 * s)
    c.draw_text(img, (92 * s, 540 * s), "Add a backdrop, crop, and copy. Private by design.", c.font("regular", 33 * s), c.MUTED)
    device_group(img, w * s * 0.6, h * s * 0.84, 900 * s, ui=s * 1.0, angle=4, before_dx=-0.93, before_dy=0.16)
    return c.finish(img, (w, h))


def app_store_card(w: int, h: int, seed: int) -> Image.Image:
    s = SS
    img = night((w, h), seed, [(0.85, 0.78, 0.55, c.IRIS, 0.55), (1.0, 1.0, 0.4, c.CYAN, 0.32),
                               (0.2, 0.0, 0.4, c.INDIGO, 0.35), (0.0, 0.7, 0.3, c.DEEP, 0.4)])
    c.sparkles(img, [(0.55, 0.1, 30 * s), (0.62, 0.52, 18 * s), (0.97, 0.08, 24 * s)])
    wordmark(img, 90 * s, 110 * s, 42 * s)
    f = c.font("bold", 116 * s)
    c.draw_text(img, (84 * s, 330 * s), "On the", f, c.WHITE)
    c.draw_gradient_text(img, (84 * s, 330 * s + 116 * s * 1.02), "App Store", f, [c.IRIS_LIGHT, (112, 140, 255), c.CYAN])
    for i, line in enumerate(["Hide what is private, add a", "backdrop, and copy.", "Needs iOS 26."]):
        c.draw_text(img, (90 * s, (620 + i * 48) * s), line, c.font("regular", 34 * s), c.MUTED)
    c.pill(img, (90 * s, 800 * s), LINK, c.font("semibold", 28 * s), (255, 255, 255, 34),
           pad=(30 * s, 19 * s), outline=c.IRIS_LIGHT + (255,))
    device_group(img, w * s * 0.8, h * s * 0.64, 800 * s, ui=s * 0.85, angle=6, with_before=False)
    return c.finish(img, (w, h))


CARDS = [
    ("hero-1600x900.png", lambda: hero(1600, 900, 11), (1600, 900)),
    ("social-card-1200x630.png", lambda: hero(1200, 630, 12), (1200, 630)),
    ("instagram-1080x1350.png", lambda: instagram(1080, 1350, 13), (1080, 1350)),
    ("app-store-1080.png", lambda: app_store_card(1080, 1080, 14), (1080, 1080)),
]


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    print(f"font: {c.font_family()[0]}")
    wanted = set(sys.argv[1:])
    for name, render, size in CARDS:
        if wanted and name not in wanted:
            continue
        image = render()
        assert image.size == size, f"{name} is {image.size}, expected {size}"
        image.save(OUT / name, optimize=True)
        print(f"wrote {OUT / name} {image.size}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
