"""Generates Shott's wallpapers and app icon. No third-party assets.

Run: uv run --with pillow --with numpy python scripts/wallpapers.py
"""
from pathlib import Path
import json
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "App/Resources/Assets.xcassets"
N = 2048


def noise(rng, size, cells, octaves=5, persistence=0.5):
    out = np.zeros((size, size), np.float32)
    amp, total = 1.0, 0.0
    for o in range(octaves):
        c = cells * 2**o + 1
        g = rng.random((c, c)).astype(np.float32)
        im = Image.fromarray((g * 255).astype(np.uint8)).resize((size, size), Image.BICUBIC)
        out += amp * np.asarray(im, np.float32) / 255
        total += amp
        amp *= persistence
    out /= total
    lo, hi = out.min(), out.max()
    return (out - lo) / (hi - lo)


def hexc(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], np.float32) / 255


def ramp(t, stops):
    pos = np.array([p for p, _ in stops], np.float32)
    cols = np.stack([hexc(c) for _, c in stops])
    t = np.clip(t, 0, 1)
    out = np.zeros(t.shape + (3,), np.float32)
    for ch in range(3):
        out[..., ch] = np.interp(t, pos, cols[:, ch])
    return out


def grid():
    y, x = np.mgrid[0:N, 0:N].astype(np.float32) / (N - 1)
    return x, y


def smooth(a, b, t):
    t = np.clip((t - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def blend(base, color, mask):
    return base * (1 - mask[..., None]) + color * mask[..., None]


def finish(img, rng, grain=0.03, vignette=0.12):
    x, y = grid()
    v = 1 - vignette * (((x - 0.5) ** 2 + (y - 0.5) ** 2) * 2)
    img = img * v[..., None]
    img = img + rng.normal(0, grain, (N, N, 1)).astype(np.float32)
    return Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGB")


def blur(a, r):
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
    return np.asarray(im.filter(ImageFilter.GaussianBlur(r)), np.float32) / 255


def dune(rng):
    x, y = grid()
    img = ramp(y, [(0, "#ffd9b0"), (0.45, "#f7a98a"), (1, "#9b4a6b")])
    sun = np.exp(-(((x - 0.7) ** 2 + (y - 0.28) ** 2) / 0.02))
    img = blend(img, hexc("#fff1d6"), sun * 0.7)
    cols = ["#e9946f", "#d3735f", "#a9506a", "#6d3562", "#3f2455"]
    for i, c in enumerate(cols):
        base = 0.42 + i * 0.13
        wave = (noise(rng, N, 2, 3)[0:1, :] - 0.5) * 0.18
        curve = base + 0.06 * np.sin(x * (3 + i) + i * 1.7) + wave * (0.6 + 0.2 * i)
        edge = smooth(0, 1, (y - curve) * 90)
        shade = noise(rng, N, 3, 4) * 0.25
        col = hexc(c) * (1 - shade[..., None] * 0.5)
        img = blend(img, col, edge)
    return finish(img, rng, 0.025)


def bloom(rng):
    x, y = grid()
    img = np.tile(hexc("#2a1740"), (N, N, 1))
    blobs = [("#ff5fa2", .3, .3, .22), ("#ffb36b", .7, .25, .2), ("#8f6bff", .65, .7, .26),
             ("#ff8a5c", .25, .75, .22), ("#5fd0ff", .5, .5, .14)]
    warp = (noise(rng, N, 3, 3) - 0.5) * 0.12
    for c, cx, cy, r in blobs:
        d = ((x + warp - cx) ** 2 + (y - warp - cy) ** 2) / (r * r)
        img = blend(img, hexc(c), np.exp(-d * 1.2) * 0.9)
    return finish(img, rng, 0.035, 0.1)


def launch(rng):
    x, y = grid()
    t = np.clip(y * 0.9 + (noise(rng, N, 2, 3) - 0.5) * 0.15, 0, 1)
    img = ramp(t, [(0, "#0b1030"), (0.5, "#3a2a7a"), (0.8, "#d4527a"), (1, "#ffb072")])
    stars = (rng.random((N, N)) > 0.9993).astype(np.float32)
    stars = blur(stars, 1.6) * 40 * (1 - smooth(0.2, 0.7, y))
    img = img + np.clip(stars, 0, 1)[..., None]
    glow = np.exp(-(((x - 0.5) ** 2) / 0.05 + ((y - 1.0) ** 2) / 0.08))
    img = blend(img, hexc("#ffd29a"), glow * 0.6)
    trail = np.exp(-((x - 0.5 - (y - 0.55) * 0.12) ** 2) / 0.0012) * smooth(0.55, 0.95, y) * (1 - smooth(0.95, 1.0, y))
    img = blend(img, hexc("#fff4e0"), trail * 0.55)
    cloud = noise(rng, N, 3, 5)
    c = smooth(0.5, 0.8, cloud) * smooth(0.8, 1.0, y)
    img = blend(img, hexc("#ffc8b0"), blur(c, 18) * 0.7)
    return finish(img, rng, 0.03)


def meadow(rng):
    x, y = grid()
    img = ramp(y, [(0, "#bfe6ff"), (0.45, "#e9f7e3"), (0.46, "#8fd18a")])
    cloud = smooth(0.55, 0.8, noise(rng, N, 3, 5)) * (1 - smooth(0.2, 0.5, y))
    img = blend(img, hexc("#ffffff"), blur(cloud, 10) * 0.85)
    greens = ["#a6dc8a", "#7cc46f", "#55a85f", "#3a8a52", "#2a6e48"]
    for i, c in enumerate(greens):
        base = 0.46 + i * 0.12
        n = noise(rng, N, 2, 3)[0:1, :]
        curve = base + 0.04 * np.sin(x * (2 + i) + i) + (n - 0.5) * 0.08
        edge = smooth(0, 1, (y - curve) * 80)
        tex = noise(rng, N, 24, 2) * 0.2
        img = blend(img, hexc(c) * (1 - tex[..., None]), edge)
    flowers = np.zeros((N, N), np.float32)
    pts = rng.random((260, 2))
    d = ImageDraw.Draw(im := Image.new("L", (N, N), 0))
    for px, py in pts:
        yy = 0.55 + py * 0.45
        r = 3 + yy * 8
        d.ellipse([px * N - r, yy * N - r, px * N + r, yy * N + r], fill=255)
    flowers = blur(np.asarray(im, np.float32) / 255, 1.5)
    tint = rng.random((N, N, 1)).astype(np.float32) * 0
    img = blend(img, hexc("#fff3b0"), flowers * 0.9)
    return finish(img, rng, 0.03)


def pixel_sky(rng):
    S = 128
    ys, xs = np.mgrid[0:S, 0:S]
    t = ys / (S - 1)
    bands = ["#2b2d6e", "#3b4aa0", "#4f78d1", "#6ea8e8", "#a2d2f2", "#ffd9b8", "#ffb48f"]
    idx = np.minimum((t * len(bands)).astype(int), len(bands) - 1)
    img = np.stack([hexc(bands[i]) for i in idx.ravel()]).reshape(S, S, 3)
    stars = rng.random((S, S)) > 0.992
    stars &= t < 0.35
    img[stars] = hexc("#ffffff")
    cloudmap = noise(rng, S, 6, 4)
    cl = (cloudmap > 0.6) & (t > 0.25) & (t < 0.85)
    shade = np.zeros((S, S), bool)
    shade[1:] = cl[1:] & ~cl[:-1]
    under = np.zeros((S, S), bool)
    under[:-1] = cl[:-1] & ~cl[1:]
    img[cl] = hexc("#ffffff")
    img[cl & (cloudmap < 0.66)] = hexc("#e8f0ff")
    img[under] = hexc("#b8c8ee")
    img[shade] = hexc("#ffffff")
    im = Image.fromarray((img * 255).astype(np.uint8)).resize((N, N), Image.NEAREST)
    return im


def canyon(rng):
    x, y = grid()
    img = ramp(y, [(0, "#ffcf9f"), (0.4, "#ff9a6b"), (1, "#c2563f")])
    layers = ["#e07a50", "#c25a42", "#9a3f3a", "#6b2c3a", "#3d1d33"]
    for i, c in enumerate(layers):
        base = 0.3 + i * 0.14
        n = noise(rng, N, 3 + i, 5)[0:1, :]
        curve = base + (n - 0.5) * (0.28 - 0.02 * i)
        edge = smooth(0, 1, (y - curve) * 120)
        strata = np.sin(y * (90 + 20 * i) + noise(rng, N, 6, 3) * 6) * 0.04
        col = hexc(c)[None, None, :] * (1 + strata[..., None])
        img = blend(img, np.broadcast_to(col, img.shape), edge)
    return finish(img, rng, 0.03, 0.14)


def mist(rng):
    x, y = grid()
    img = ramp(y, [(0, "#dfe9f3"), (0.5, "#b9c9dc"), (1, "#8ea3bf")])
    for i, c in enumerate(["#f4f7fb", "#cfdae8", "#a9bad0", "#8296b4"]):
        n = noise(rng, N, 2 + i, 5)
        m = smooth(0.35, 0.8, n) * smooth(0.1 + i * 0.2, 0.4 + i * 0.2, y)
        img = blend(img, hexc(c), blur(m, 24) * 0.7)
    return finish(img, rng, 0.022, 0.08)


def aurora(rng):
    x, y = grid()
    img = ramp(y, [(0, "#050a1e"), (0.6, "#0b1f3a"), (1, "#112b45")])
    stars = (rng.random((N, N)) > 0.9985).astype(np.float32)
    img = img + blur(stars, 1.2)[..., None] * 25 * (1 - smooth(0.3, 0.7, y))[..., None]
    n1 = noise(rng, N, 2, 3)
    for k, (c, off) in enumerate([("#2dffb0", 0.38), ("#3fa8ff", 0.48), ("#b46bff", 0.56)]):
        wave = off + 0.12 * np.sin(x * (4 + k) + n1 * 5 + k) + (n1 - 0.5) * 0.1
        band = np.exp(-((y - wave) ** 2) / (0.006 + 0.002 * k))
        rays = 0.6 + 0.4 * noise(rng, N, 40, 2)[:, :]
        up = smooth(wave - 0.25, wave, y)
        m = band * rays + np.exp(-((y - wave) ** 2) / 0.05) * up * 0.12
        img = blend(img, hexc(c), np.clip(blur(m, 8), 0, 1) * 0.85)
    ridge = 0.86 + 0.05 * np.sin(x * 7) + (noise(rng, N, 4, 5)[0:1, :] - 0.5) * 0.12
    img = blend(img, hexc("#04070f"), smooth(0, 1, (y - ridge) * 120))
    return finish(img, rng, 0.02, 0.1)


WALLPAPERS = {
    "dune": (dune, 11), "bloom": (bloom, 22), "launch": (launch, 33), "meadow": (meadow, 44),
    "pixel-sky": (pixel_sky, 55), "canyon": (canyon, 66), "mist": (mist, 77), "aurora": (aurora, 88),
}

INFO = {"info": {"author": "xcode", "version": 1}}


def write_json(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2) + "\n")


def build_wallpapers():
    write_json(ASSETS / "Wallpapers/Contents.json",
               {**INFO, "properties": {"provides-namespace": False}})
    for name, (fn, seed) in WALLPAPERS.items():
        img = fn(np.random.default_rng(seed))
        folder = ASSETS / f"Wallpapers/{name}.imageset"
        folder.mkdir(parents=True, exist_ok=True)
        img.save(folder / f"{name}.jpg", "JPEG", quality=85, optimize=True)
        write_json(folder / "Contents.json",
                   {"images": [{"filename": f"{name}.jpg", "idiom": "universal"}], **INFO})


def squircle_mask(size, n=5.0, ss=2):
    s = size * ss
    y, x = np.mgrid[0:s, 0:s].astype(np.float32)
    u = np.abs((x + 0.5) / s * 2 - 1)
    v = np.abs((y + 0.5) / s * 2 - 1)
    m = ((u ** n + v ** n) <= 1).astype(np.uint8) * 255
    return Image.fromarray(m).resize((size, size), Image.LANCZOS)


def sparkle(draw, cx, cy, r, fill):
    pts = []
    for i in range(8):
        ang = np.pi / 4 * i - np.pi / 2
        rad = r if i % 2 == 0 else r * 0.22
        pts.append((cx + rad * np.cos(ang), cy + rad * np.sin(ang)))
    draw.polygon(pts, fill=fill)


def build_icon():
    S = 1024
    y, x = np.mgrid[0:S, 0:S].astype(np.float32) / (S - 1)
    t = np.clip((x * 0.35 + y * 0.65), 0, 1)
    bg = ramp(t, [(0, "#ff7a6b"), (0.55, "#ff6a4d"), (1, "#ffa24a")])
    bg = bg + 0.12 * np.exp(-(((x - 0.3) ** 2 + (y - 0.2) ** 2) / 0.12))[..., None]
    bg = np.clip(bg, 0, 1)
    base = Image.fromarray((bg * 255).astype(np.uint8), "RGB").convert("RGBA")

    card_w, card_h, r = 470, 620, 96
    ss = 2
    card = Image.new("RGBA", (card_w * ss, card_h * ss), (0, 0, 0, 0))
    cd = ImageDraw.Draw(card)
    cd.rounded_rectangle([0, 0, card_w * ss - 1, card_h * ss - 1], r * ss, fill=(255, 255, 255, 255))
    inner = 44 * ss
    cd.rounded_rectangle([inner, inner, card_w * ss - inner, card_h * ss * 0.62],
                         56 * ss, fill=(255, 140, 96, 255))
    cd.rounded_rectangle([inner, card_h * ss * 0.72, card_w * ss * 0.7, card_h * ss * 0.72 + 30 * ss],
                         15 * ss, fill=(236, 226, 222, 255))
    cd.rounded_rectangle([inner, card_h * ss * 0.72 + 56 * ss, card_w * ss * 0.48,
                          card_h * ss * 0.72 + 86 * ss], 15 * ss, fill=(240, 233, 230, 255))
    card = card.resize((card_w, card_h), Image.LANCZOS).rotate(-9, resample=Image.BICUBIC, expand=True)

    pos = ((S - card.width) // 2 - 10, (S - card.height) // 2 + 4)
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    alpha = card.split()[3].point(lambda a: int(a * 0.38))
    shadow.paste(Image.new("RGBA", card.size, (120, 30, 20, 255)), (pos[0] + 8, pos[1] + 34), alpha)
    shadow = shadow.filter(ImageFilter.GaussianBlur(34))
    base = Image.alpha_composite(base, shadow)
    base.alpha_composite(card, pos)

    sp = Image.new("RGBA", (S * 2, S * 2), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sp)
    sparkle(sd, 760 * 2, 300 * 2, 120 * 2, (255, 255, 255, 255))
    sparkle(sd, 860 * 2, 430 * 2, 46 * 2, (255, 255, 255, 235))
    sp = sp.resize((S, S), Image.LANCZOS)
    glow = sp.filter(ImageFilter.GaussianBlur(14))
    base = Image.alpha_composite(base, glow)
    base = Image.alpha_composite(base, sp)

    out = base.convert("RGB")
    out.save(ASSETS / "AppIcon.appiconset/AppIcon.png", "PNG", optimize=True)
    out.resize((256, 256), Image.LANCZOS).save("/tmp/icon_preview.png") if False else None
    return out


if __name__ == "__main__":
    build_wallpapers()
    build_icon()
