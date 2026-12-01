# /// script
# requires-python = ">=3.10"
# dependencies = []
# ///
"""Draws Shott's doodles: line art with a seeded hand wobble, written as template SVGs.

    uv run design/doodles/doodles.py    # writes the Doodles folder of the asset catalog

Each doodle is clean geometry first. wobble() bends it the way a pen would, and smooth() turns the result
into curves. The seed is fixed per doodle, so the output is stable.
"""
import json
import math
import random
from pathlib import Path

HERE = Path(__file__).resolve().parent
CATALOG = HERE.parent.parent / "App/Resources/Assets.xcassets/Doodles"


def lerp(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def line(a, b, step=4.0):
    n = max(2, int(math.dist(a, b) / step))
    return [lerp(a, b, i / n) for i in range(n + 1)]


def poly(points, step=4.0):
    out = []
    for a, b in zip(points, points[1:]):
        seg = line(a, b, step)
        out += seg if not out else seg[1:]
    return out


def arc(cx, cy, r, a0, a1, step=4.0, ry=None):
    ry = r if ry is None else ry
    n = max(4, int(abs(a1 - a0) * max(r, ry) / step))
    return [(cx + r * math.cos(a0 + (a1 - a0) * i / n), cy + ry * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]


def circle(cx, cy, r, rng, ry=None):
    """A circle a hand draws: it starts anywhere and overshoots the join a little."""
    start = rng.uniform(0, math.tau)
    return arc(cx, cy, r, start, start + math.tau * rng.uniform(1.03, 1.08), 3.0, ry)


def rrect(x, y, w, h, r, rng):
    pts = []
    corners = [(x + w - r, y + r, -math.pi / 2), (x + w - r, y + h - r, 0), (x + r, y + h - r, math.pi / 2), (x + r, y + r, math.pi)]
    start = (x + r + w * 0.2, y)
    pts += line(start, (x + w - r, y))
    for i, (cx, cy, a0) in enumerate(corners):
        pts += arc(cx, cy, r, a0, a0 + math.pi / 2)[1:]
        nxt = [(x + w, y + h - r), (x + r, y + h), (x, y + r), (start[0] + w * rng.uniform(0.04, 0.1), y)][i]
        pts += line(pts[-1], nxt)[1:]
    return pts


def curve(points, step=3.0):
    """A Catmull-Rom curve through the points, resampled."""
    p = [points[0]] + list(points) + [points[-1]]
    out = []
    for i in range(1, len(p) - 2):
        p0, p1, p2, p3 = p[i - 1], p[i], p[i + 1], p[i + 2]
        n = max(2, int(math.dist(p1, p2) / step))
        for j in range(n + (1 if i == len(p) - 3 else 0)):
            t = j / n
            out.append(tuple(
                0.5 * (2 * p1[k] + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t * t
                       + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t ** 3) for k in (0, 1)))
    return out


def wobble(points, rng, amp):
    if len(points) < 3:
        return points
    f1, f2 = rng.uniform(0.07, 0.11), rng.uniform(0.2, 0.3)
    ph = [rng.uniform(0, math.tau) for _ in range(4)]
    out, s = [], 0.0
    for i, p in enumerate(points):
        a, b = points[max(i - 1, 0)], points[min(i + 1, len(points) - 1)]
        if i:
            s += math.dist(points[i - 1], p)
        dx, dy = b[0] - a[0], b[1] - a[1]
        d = math.hypot(dx, dy) or 1
        nx, ny = -dy / d, dx / d
        off = amp * (0.65 * math.sin(s * f1 + ph[0]) + 0.35 * math.sin(s * f2 + ph[1]))
        along = amp * 0.4 * math.sin(s * f1 * 1.3 + ph[2])
        out.append((p[0] + nx * off + dx / d * along, p[1] + ny * off + dy / d * along))
    return out


def smooth(points):
    """Catmull-Rom through the wobbled points, as cubic Beziers."""
    pts = points[::2] + ([points[-1]] if len(points) % 2 == 0 else [])
    if len(pts) < 3:
        return "M" + " L".join(f"{x:.1f},{y:.1f}" for x, y in pts)
    p = [pts[0]] + pts + [pts[-1]]
    d = [f"M{pts[0][0]:.1f},{pts[0][1]:.1f}"]
    for i in range(1, len(p) - 2):
        p0, p1, p2, p3 = p[i - 1], p[i], p[i + 1], p[i + 2]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        d.append(f"C{c1[0]:.1f},{c1[1]:.1f} {c2[0]:.1f},{c2[1]:.1f} {p2[0]:.1f},{p2[1]:.1f}")
    return " ".join(d)


class Doodle:
    def __init__(self, name, width, height, stroke=3.4, amp=1.1, seed=7):
        self.name, self.w, self.h, self.stroke, self.amp = name, width, height, stroke, amp
        self.rng = random.Random(f"{name}-{seed}")
        self.paths, self.dots = [], []

    def draw(self, points, amp=None):
        self.paths.append(smooth(wobble(points, self.rng, self.amp if amp is None else amp)))
        return self

    def dot(self, x, y, r):
        self.dots.append((x, y, r))
        return self

    def body(self, color="#000000"):
        out = [f'<path d="{d}"/>' for d in self.paths]
        group = (f'<g fill="none" stroke="{color}" stroke-width="{self.stroke}" stroke-linecap="round" '
                 f'stroke-linejoin="round">{"".join(out)}</g>')
        dots = "".join(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r}" fill="{color}"/>' for x, y, r in self.dots)
        return group + dots

    def svg(self):
        return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{self.w}" height="{self.h}" '
                f'viewBox="0 0 {self.w} {self.h}">{self.body()}</svg>\n')


def face(d, cx, cy, s=1.0):
    d.dot(cx - 6 * s, cy - 3 * s, 1.9 * s).dot(cx + 6 * s, cy - 3 * s, 1.9 * s)
    d.draw(arc(cx, cy + 1 * s, 7 * s, math.radians(25), math.radians(155), 2.0), amp=0.5)


def sparkle_points(cx, cy, r, waist=0.2):
    pts = []
    for i in range(9):
        a = -math.pi / 2 + i * math.pi / 4
        rad = r if i % 2 == 0 else r * waist
        pts.append((cx + rad * math.cos(a), cy + rad * math.sin(a)))
    return pts


def sparkle(d, cx, cy, r):
    pts = sparkle_points(cx, cy, r)
    dense = []
    for a, b in zip(pts, pts[1:]):
        mid = lerp(lerp(a, b, 0.5), (cx, cy), 0.12)
        seg = curve([a, mid, b], 2.5)
        dense += seg if not dense else seg[1:]
    d.draw(dense, amp=0.6)


def shot():
    d = Doodle("shot", 160, 200)
    r = d.rng
    d.draw(rrect(20, 10, 120, 180, 20, r))
    d.draw(rrect(36, 34, 88, 64, 9, r), amp=0.8)
    d.draw(circle(104, 52, 7, r), amp=0.5)
    d.draw(poly([(40, 92), (62, 62), (76, 80), (90, 68), (120, 94)]), amp=0.8)
    d.draw(line((36, 116), (106, 116)))
    d.draw(curve([(36, 134), (44, 127), (50, 141), (58, 127), (64, 141), (72, 127), (78, 141), (86, 127), (92, 141),
                  (100, 128), (106, 140), (114, 128), (122, 138)], 2.0), amp=0.4)
    d.draw(line((36, 152), (88, 152)))
    d.draw(line((66, 22), (94, 22)), amp=0.4)
    return d


def camera(name="camera", stroke=3.4):
    d = Doodle(name, 120, 120, stroke=stroke, seed=7 if name == "camera" else 11)
    r = d.rng
    d.draw(rrect(14, 34, 92, 60, 14, r))
    d.draw(poly([(40, 34), (46, 22), (72, 22), (78, 34)]), amp=0.7)
    d.draw(circle(60, 64, 21, r), amp=0.8)
    face(d, 60, 64)
    d.dot(92, 46, 2.4)
    d.draw(curve([(42, 94), (40, 104), (34, 110)], 2.0), amp=0.4)
    d.draw(curve([(78, 94), (80, 104), (86, 110)], 2.0), amp=0.4)
    return d


def camera_bold():
    """The same character with a heavier pen, for small sizes such as the Home bar."""
    return camera("camera-bold", 5.6)


def leaf(d, base, tip, width=0.32):
    """An almond leaf from base to tip, with a short midrib."""
    bx, by = base
    tx, ty = tip
    dx, dy = tx - bx, ty - by
    nx, ny = -dy * width, dx * width
    mid = ((bx + tx) / 2, (by + ty) / 2)
    d.draw(curve([base, (mid[0] + nx, mid[1] + ny), tip, (mid[0] - nx, mid[1] - ny), base], 2.0), amp=0.4)
    d.draw(line(base, lerp(base, tip, 0.7), 2.0), amp=0.3)


def plant_frame():
    """Photos: a picture frame with a plant growing in it."""
    d = Doodle("plant-frame", 120, 120)
    r = d.rng
    d.draw(rrect(18, 14, 84, 96, 12, r))
    d.draw(rrect(28, 24, 64, 76, 6, r), amp=0.6)
    d.draw(curve([(60, 96), (59, 78), (61, 60), (60, 44)], 2.0), amp=0.5)
    leaf(d, (60, 82), (40, 68))
    leaf(d, (60, 74), (80, 58))
    leaf(d, (60, 62), (44, 46))
    leaf(d, (60, 52), (72, 34))
    d.draw(poly([(48, 100), (52, 90), (68, 90), (72, 100)], 2.0), amp=0.4)
    return d


def folder_leaves():
    """Files: a folder with two sprigs tucked in."""
    d = Doodle("folder-leaves", 120, 120)
    d.draw(poly([(12, 52), (12, 44), (18, 38), (44, 38), (54, 50), (100, 50), (108, 58), (108, 100), (100, 108), (20, 108),
                 (12, 100), (12, 50)]), amp=0.9)
    d.draw(curve([(66, 50), (68, 34), (76, 18)], 2.0), amp=0.4)
    leaf(d, (68, 40), (54, 28))
    leaf(d, (70, 32), (86, 24))
    leaf(d, (74, 22), (70, 6))
    d.draw(curve([(86, 50), (90, 40), (98, 32)], 2.0), amp=0.4)
    leaf(d, (90, 40), (104, 40))
    leaf(d, (94, 34), (96, 20))
    face(d, 60, 80)
    return d


def clipboard():
    """Paste: a clipboard with a few lines on it."""
    d = Doodle("clipboard", 120, 120)
    r = d.rng
    d.draw(rrect(22, 20, 76, 92, 12, r))
    d.draw(rrect(44, 10, 32, 18, 7, r), amp=0.5)
    d.draw(line((36, 48), (84, 48)), amp=0.6)
    d.draw(line((36, 62), (76, 62)), amp=0.6)
    d.draw(curve([(36, 80), (42, 74), (48, 86), (54, 74), (60, 86), (66, 74), (72, 84), (80, 76)], 2.0), amp=0.4)
    return d


def sparkle_doodle():
    d = Doodle("sparkle", 120, 120, stroke=4.2)
    sparkle(d, 60, 60, 50)
    return d


def check_mark():
    """The Copied check. The app draws it as a SwiftUI shape. This copy is for the mockups only."""
    d = Doodle("check", 120, 120, stroke=6.0)
    d.draw(circle(60, 60, 46, d.rng), amp=1.2)
    d.draw(poly([(38, 62), (54, 78), (84, 42)], 3.0), amp=0.8)
    return d


DOODLES = [shot, camera, camera_bold, sparkle_doodle, plant_frame, folder_leaves, clipboard]


def by_name(name):
    return next(d for d in (make() for make in DOODLES + [check_mark]) if d.name == name)


def main():
    for stale in CATALOG.glob("*.imageset"):
        for item in stale.iterdir():
            item.unlink()
        stale.rmdir()
    CATALOG.mkdir(parents=True, exist_ok=True)
    (CATALOG / "Contents.json").write_text(json.dumps(
        {"info": {"author": "xcode", "version": 1}, "properties": {"provides-namespace": True}}, indent=2) + "\n")
    for make in DOODLES:
        d = make()
        imageset = CATALOG / f"{d.name}.imageset"
        imageset.mkdir(exist_ok=True)
        (imageset / f"{d.name}.svg").write_text(d.svg())
        (imageset / "Contents.json").write_text(json.dumps({
            "images": [{"filename": f"{d.name}.svg", "idiom": "universal"}],
            "info": {"author": "xcode", "version": 1},
            "properties": {"preserves-vector-representation": True, "template-rendering-intent": "template"},
        }, indent=2) + "\n")
    print(f"wrote {len(DOODLES)} doodles")


if __name__ == "__main__":
    main()
