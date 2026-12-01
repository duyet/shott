# /// script
# requires-python = ">=3.10"
# dependencies = ["resvg-py>=0.5"]
# ///
"""Generates the Shott UI target mockups (390x844 pt) as SVG.

    uv run design/mockups/build.py                 # writes design/mockups/*.svg
    uv run design/mockups/build.py --png DIR       # also renders 2x PNGs into DIR
    uv run design/mockups/build.py --png DIR --fonts FONTDIR

The mockups name SF Pro first. Off a Mac, pass --fonts with Inter and Nunito as stand-ins.
The doodles come from design/doodles/doodles.py, the same generator that fills the asset catalog.
"""
import math
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "doodles"))
import doodles  # noqa: E402

W, H = 390, 844
ROUND = "'SF Pro Rounded', Nunito, 'Nunito ExtraLight', sans-serif"
SANS = "'SF Pro Text', Inter, sans-serif"

# One look: pastel cards on a warm page. Each pastel has a light value and a muted one for dark mode.
INK_LIGHT, INK_DARK = "#141416", "#F4F1EE"
PASTELS = {
    "lavender": ("#C3C6F7", "#3A3C63"),
    "mustard": ("#E6D27A", "#5A4F25"),
    "mint": ("#BFDCD3", "#2E4841"),
    "blush": ("#EAD8CF", "#46372F"),
    "sky": ("#7FA6E0", "#2E4466"),
    "sage": ("#8FA06A", "#3C4A2B"),
    "coral": ("#E38A72", "#69392D"),
}
ACCENT = "#FF6B4A"


def theme(dark=False):
    return dict(dark=dark, bg="#121114" if dark else "#F7F2EF", ink=INK_DARK if dark else INK_LIGHT,
                surface="#1D1C20" if dark else "#FFFFFF", cards=[p[1 if dark else 0] for p in PASTELS.values()])


LIGHT, DARK = theme(), theme(dark=True)
CANVAS, SHEET = "#0B0B0D", "#1C1C20"


def pop(t):
    """The editor is always dark. Its one accent is the coral, with the dark ink on top."""
    return (ACCENT, INK_LIGHT)


ICONS = {
    "xmark": '<path d="M6.5 6.5 L17.5 17.5 M17.5 6.5 L6.5 17.5"/>',
    "undo": '<path d="M9 6 L4.5 10.5 L9 15 M5 10.5 H14.5 A4.75 4.75 0 0 1 14.5 20 H11"/>',
    "redo": '<path d="M15 6 L19.5 10.5 L15 15 M19 10.5 H9.5 A4.75 4.75 0 0 0 9.5 20 H13"/>',
    "backdrop": '<rect x="3" y="4.5" width="18" height="15" rx="4"/><rect x="7.5" y="9" width="9" height="6" rx="1.5" fill="currentColor" stroke="none"/>',
    "crop": '<path d="M7 2.5 V17 H21.5 M2.5 7 H17 V21.5"/>',
    "redact": '<path d="M2.5 12 C5 7.6 8.5 5.5 12 5.5 C15.5 5.5 19 7.6 21.5 12 C19 16.4 15.5 18.5 12 18.5 C8.5 18.5 5 16.4 2.5 12 Z"/><circle cx="12" cy="12" r="3"/><path d="M4.5 3.5 L19.5 20.5"/>',
    "text": '<path d="M3 8 V5.5 A2.5 2.5 0 0 1 5.5 3 H8 M16 3 H18.5 A2.5 2.5 0 0 1 21 5.5 V8 M21 16 V18.5 A2.5 2.5 0 0 1 18.5 21 H16 M8 21 H5.5 A2.5 2.5 0 0 1 3 18.5 V16 M8 9 H16 M8 12 H16 M8 15 H13"/>',
    "save": '<path d="M12 3 V14 M8 10.5 L12 14.5 L16 10.5 M8 8 H6.5 A2 2 0 0 0 4.5 10 V18.5 A2 2 0 0 0 6.5 20.5 H17.5 A2 2 0 0 0 19.5 18.5 V10 A2 2 0 0 0 17.5 8 H16"/>',
    "share": '<path d="M12 14.5 V3 M8 6.5 L12 2.5 L16 6.5 M8 9 H6.5 A2 2 0 0 0 4.5 11 V18.5 A2 2 0 0 0 6.5 20.5 H17.5 A2 2 0 0 0 19.5 18.5 V11 A2 2 0 0 0 17.5 9 H16"/>',
    "copy": '<rect x="8.5" y="3" width="11" height="14" rx="3"/><rect x="4.5" y="7" width="11" height="14" rx="3" fill="currentColor"/>',
    "gear": '<circle cx="12" cy="12" r="8.4" stroke-width="3.2" stroke-dasharray="3.3 3.3" stroke-linecap="butt"/><circle cx="12" cy="12" r="6.2"/><circle cx="12" cy="12" r="2.6"/>',
    "photo": '<rect x="3" y="5" width="18" height="14" rx="3.5"/><circle cx="8.5" cy="10" r="1.6"/><path d="M3.5 16.5 L9 12 L13 15.5 L16 13 L20.5 17"/>',
    "folder": '<path d="M3 8 A2.5 2.5 0 0 1 5.5 5.5 H9.5 L11.5 7.5 H18.5 A2.5 2.5 0 0 1 21 10 V16.5 A2.5 2.5 0 0 1 18.5 19 H5.5 A2.5 2.5 0 0 1 3 16.5 Z"/>',
    "paste": '<rect x="5" y="4.5" width="14" height="16.5" rx="3"/><rect x="9" y="2.5" width="6" height="4" rx="1.5" fill="currentColor"/>',
    "arrow": '<path d="M5 12 H19 M13 6 L19 12 L13 18"/>',
    "check": '<path d="M5 12.5 L10 17.5 L19 7"/>',
    "more": '<circle cx="6" cy="12" r="1.4" fill="currentColor"/><circle cx="12" cy="12" r="1.4" fill="currentColor"/><circle cx="18" cy="12" r="1.4" fill="currentColor"/>',
    "swap": '<path d="M4 8 H20 M16.5 4.5 L20 8 L16.5 11.5 M20 16 H4 M7.5 12.5 L4 16 L7.5 19.5"/>',
    "rotate": '<path d="M19.5 12 A7.5 7.5 0 1 1 16.6 6.1 M17 2.5 V6.5 H13"/>',
    "lock": '<rect x="5.5" y="10.5" width="13" height="10" rx="3" fill="currentColor"/><path d="M8.5 10.5 V8 A3.5 3.5 0 0 1 15.5 8 V10.5"/>',
    "mesh": '<circle cx="8" cy="8" r="3.5"/><circle cx="16" cy="8" r="3.5"/><circle cx="8" cy="16" r="3.5"/><circle cx="16" cy="16" r="3.5"/>',
    "star": '<path d="M12 3.5 L14.6 9 L20.5 9.7 L16.2 13.8 L17.3 19.7 L12 16.8 L6.7 19.7 L7.8 13.8 L3.5 9.7 L9.4 9 Z"/>',
    "wand": '<path d="M4 20 L14.5 9.5 M17.5 3 V7 M15.5 5 H19.5 M19.5 12 V15 M18 13.5 H21 M9 3.5 V6 M7.75 4.75 H10.25"/>',
    "trash": '<path d="M4.5 6.5 H19.5 M9.5 6.5 V4.5 H14.5 V6.5 M6.5 6.5 L7.5 20 H16.5 L17.5 6.5"/>',
    "link": '<path d="M10 14 A4 4 0 0 0 15.6 14 L19 10.6 A4 4 0 0 0 13.4 5 L12.2 6.2 M14 10 A4 4 0 0 0 8.4 10 L5 13.4 A4 4 0 0 0 10.6 19 L11.8 17.8"/>',
    "chevron": '<path d="M9 5.5 L15.5 12 L9 18.5"/>',
}



def icon(name, x, y, size=24, color="#fff", width=2.0, opacity=1):
    k = size / 24
    return (f'<g transform="translate({x:.1f} {y:.1f}) scale({k:.3f})" fill="none" stroke="{color}" color="{color}" '
            f'stroke-width="{width / k:.2f}" stroke-linecap="round" stroke-linejoin="round" opacity="{opacity}">{ICONS[name]}</g>')



def text(x, y, s, size=15, weight=400, fill="#fff", family=SANS, anchor="start", opacity=1, spacing=0):
    return (f'<text x="{x}" y="{y}" font-family="{family}" font-size="{size}" font-weight="{weight}" fill="{fill}" '
            f'text-anchor="{anchor}" opacity="{opacity}" letter-spacing="{spacing}">{s}</text>')



def rrect(x, y, w, h, r, fill, extra=""):
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}" {extra}/>'



def doodle(name, x, y, size, color, rotate=0, opacity=1):
    d = doodles.by_name(name)
    k = size / max(d.w, d.h)
    cx, cy = d.w / 2, d.h / 2
    return (f'<g transform="translate({x} {y}) scale({k:.4f}) rotate({rotate} {cx} {cy})" opacity="{opacity}">'
            f'{d.body(color)}</g>')


DEFS = """
<defs>
  <filter id="blur24" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="24"/></filter>
  <filter id="blur12" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="12"/></filter>
  <filter id="blur6" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="6"/></filter>
  <linearGradient id="rim" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#FFFFFF" stop-opacity="0.75"/><stop offset="0.45" stop-color="#FFFFFF" stop-opacity="0.12"/>
    <stop offset="1" stop-color="#FFFFFF" stop-opacity="0.4"/>
  </linearGradient>
  <linearGradient id="rimDark" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#FFFFFF" stop-opacity="0.34"/><stop offset="0.5" stop-color="#FFFFFF" stop-opacity="0.06"/>
    <stop offset="1" stop-color="#FFFFFF" stop-opacity="0.16"/>
  </linearGradient>
  <linearGradient id="spectrum" x1="0" y1="0" x2="1" y2="0">
    <stop offset="0" stop-color="#3B9DF8"/><stop offset="0.25" stop-color="#6A4DF5"/><stop offset="0.45" stop-color="#E0409C"/>
    <stop offset="0.65" stop-color="#F0503C"/><stop offset="0.82" stop-color="#F5D33B"/><stop offset="1" stop-color="#6DD35C"/>
  </linearGradient>
  <linearGradient id="g-ocean" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#0EA5E9"/><stop offset="0.5" stop-color="#2563EB"/><stop offset="1" stop-color="#4F46E5"/></linearGradient>
  <linearGradient id="g-dusk" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FB923C"/><stop offset="0.5" stop-color="#EC4899"/><stop offset="1" stop-color="#7C3AED"/></linearGradient>
  <linearGradient id="g-sorbet" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FDA4AF"/><stop offset="0.5" stop-color="#FDBA74"/><stop offset="1" stop-color="#FDE68A"/></linearGradient>
  <linearGradient id="g-mint" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#34D399"/><stop offset="1" stop-color="#22D3EE"/></linearGradient>
  <linearGradient id="g-ember" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#F97316"/><stop offset="0.5" stop-color="#DC2626"/><stop offset="1" stop-color="#7F1D1D"/></linearGradient>
  <linearGradient id="g-lagoon" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#2DD4BF"/><stop offset="0.5" stop-color="#0EA5E9"/><stop offset="1" stop-color="#1E3A8A"/></linearGradient>
  <linearGradient id="g-orchid" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#E879F9"/><stop offset="0.5" stop-color="#8B5CF6"/><stop offset="1" stop-color="#3B82F6"/></linearGradient>
  <linearGradient id="g-citrus" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FDE047"/><stop offset="0.5" stop-color="#A3E635"/><stop offset="1" stop-color="#22C55E"/></linearGradient>
  <linearGradient id="g-slate" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#64748B"/><stop offset="0.5" stop-color="#334155"/><stop offset="1" stop-color="#0F172A"/></linearGradient>
  <linearGradient id="g-peach" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FFE4D6"/><stop offset="0.5" stop-color="#FFB4A2"/><stop offset="1" stop-color="#E5989B"/></linearGradient>
  <linearGradient id="g-lavender" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#DDD6FE"/><stop offset="0.5" stop-color="#C4B5FD"/><stop offset="1" stop-color="#A5B4FC"/></linearGradient>
  <linearGradient id="g-forest" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#14532D"/><stop offset="0.5" stop-color="#15803D"/><stop offset="1" stop-color="#65A30D"/></linearGradient>
  <linearGradient id="g-candy" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#F472B6"/><stop offset="0.5" stop-color="#C084FC"/><stop offset="1" stop-color="#60A5FA"/></linearGradient>
  <linearGradient id="g-sunrise" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FEF08A"/><stop offset="0.5" stop-color="#FB923C"/><stop offset="1" stop-color="#F43F5E"/></linearGradient>
</defs>"""
GRADS = ["ocean", "dusk", "sorbet", "mint", "ember", "lagoon", "orchid", "citrus", "slate", "peach", "lavender", "forest", "candy", "sunrise"]


def glass(x, y, w, h, r, dark=False, tint=None, tint_alpha=0.0):
    """Liquid Glass, approximated: a soft shadow, a clear body and a bright rim. The app uses the real material."""
    body = "#FFFFFF" if not dark else "#2A2A30"
    alpha = 0.26 if not dark else 0.72
    o = [rrect(x + 2, y + 7, w - 4, h, r, "#000", f'opacity="{0.2 if not dark else 0.5}" filter="url(#blur12)"'),
         rrect(x, y, w, h, r, body, f'fill-opacity="{alpha}"')]
    if tint:
        o.append(rrect(x, y, w, h, r, tint, f'fill-opacity="{tint_alpha}"'))
    o.append(rrect(x + 0.6, y + 0.6, w - 1.2, h - 1.2, r - 0.6, "none",
                   f'stroke="url(#{"rimDark" if dark else "rim"})" stroke-width="1.2"'))
    return "".join(o)


def status_bar(color):
    return f"""<g fill="{color}">
  {text(52, 34, "9:41", 17, 600, color, anchor="middle")}
  <rect x="296" y="27" width="3" height="5" rx="1"/><rect x="301" y="25" width="3" height="7" rx="1"/><rect x="306" y="22.5" width="3" height="9.5" rx="1"/><rect x="311" y="20" width="3" height="12" rx="1"/>
  <path d="M320.5 24.6 A9.2 9.2 0 0 1 335.5 24.6 L333.6 26.6 A6.4 6.4 0 0 0 322.4 26.6 Z M324.3 28.5 A4.6 4.6 0 0 1 331.7 28.5 L328 32 Z"/>
  <rect x="342.5" y="20.5" width="24" height="12" rx="3.8" fill="none" stroke="{color}" stroke-opacity="0.4"/>
  <rect x="344.5" y="22.5" width="20" height="8" rx="2.2"/><rect x="368" y="24.5" width="1.6" height="4" rx="0.8" opacity="0.45"/>
</g>"""


def home_indicator(color):
    return rrect(128, 831, 134, 5, 2.5, color, 'opacity="0.9"')


def page(body, bg):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}">{DEFS}'
            f'<rect width="{W}" height="{H}" fill="{bg}"/>{body}</svg>\n')


# ---------------------------------------------------------------- Home

def soft_button(x, y, t, name):
    """A round, soft icon button, as the top-right controls."""
    return (f'<circle cx="{x + 22}" cy="{y + 22}" r="22" fill="{t["surface"]}"/>' + icon(name, x + 11, y + 11, 22, t["ink"], 1.8))


def home_top(t):
    ink = t["ink"]
    o = [status_bar(ink), doodle("wordmark", 22, 62, 104, ink)]
    o.append(f'<circle cx="296" cy="88" r="22" fill="{ink}"/>' + icon("paste", 285, 77, 22, t["bg"], 1.9))
    o.append(soft_button(326, 66, t, "gear"))
    return "".join(o)


def headline(x, y, parts, t, size=34):
    """A heading that mixes light and bold weights. Each line is a list of (text, bold) runs."""
    o = []
    for row, line in enumerate(parts):
        spans = "".join(f'<tspan font-weight="{800 if bold else 300}">{run}</tspan>' for run, bold in line)
        o.append(f'<text x="{x}" y="{y + row * size * 1.14}" font-family="{ROUND}" font-size="{size}" fill="{t["ink"]}" '
                 f'letter-spacing="-0.6" xml:space="preserve">{spans}</text>')
    return "".join(o)


def arrow_button(x, y, t):
    return (f'<circle cx="{x}" cy="{y}" r="17" fill="{t["ink"]}" fill-opacity="0.1"/>'
            f'<g transform="translate({x} {y}) rotate(-45)">' + icon("arrow", -8, -8, 16, t["ink"], 2) + "</g>")


def home_bar(t):
    ink = t["ink"]
    o = [glass(74, 742, 242, 62, 31, t["dark"])]
    o.append(icon("photo", 102, 760, 26, ink, 1.8))
    o.append(icon("folder", 262, 760, 26, ink, 1.8))
    o.append(rrect(159, 746, 72, 12, 6, "#000", 'opacity="0.35" filter="url(#blur12)" transform="translate(0 54)"'))
    o.append(rrect(159, 732, 72, 72, 24, ink))
    o.append(doodle("camera-bold", 173, 746, 44, t["bg"]))
    return "".join(o)


def text_card(x, y, w, h, color, ic, title, lines, t):
    o = [rrect(x, y, w, h, 32, color), icon(ic, x + 20, y + 20, 24, t["ink"], 1.9), text(x + 20, y + 74, title, 17, 700, t["ink"], ROUND)]
    for i, line in enumerate(lines):
        o.append(text(x + 20, y + 95 + i * 17, line, 12.5, 400, t["ink"], opacity=0.66))
    return "".join(o)


def home_empty(t):
    ink, c = t["ink"], t["cards"]
    o = [home_top(t)]
    o.append(headline(24, 166, [[("Make your", False)], [("screenshots", True), (" shine", False)]], t))
    # The one illustration on Home: the screenshot card and the camera.
    o.append(rrect(20, 232, 350, 286, 32, c[0]))
    o.append(text(42, 272, "Start with a screenshot", 19, 700, ink, ROUND))
    o.append(text(42, 294, "Tap the camera for your latest one.", 13.5, 400, ink, opacity=0.66))
    o.append(doodle("shot", 176, 300, 212, ink, rotate=7))
    o.append(doodle("camera", 44, 388, 112, ink, rotate=-8))
    o.append(doodle("sparkle", 150, 330, 30, ink))
    o.append(text_card(20, 526, 171, 136, c[1], "backdrop", "Backdrops", ["Gradients, wallpapers,", "shadow and corners."], t))
    o.append(text_card(199, 526, 171, 136, c[2], "redact", "Redact", ["Erase, pixelate or hide", "only the text."], t))
    o.append(f'<rect x="0" y="690" width="{W}" height="154" fill="url(#fadeHome)"/>')
    o.append(home_bar(t) + home_indicator(ink))
    return page(fade_defs(t) + "".join(o), t["bg"])


def fade_defs(t):
    return (f'<defs><linearGradient id="fadeHome" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{t["bg"]}" stop-opacity="0"/>'
            f'<stop offset="0.5" stop-color="{t["bg"]}" stop-opacity="0.9"/><stop offset="1" stop-color="{t["bg"]}"/></linearGradient></defs>')


def recent_card(x, y, w, h, color, grad, sid, t):
    o = [rrect(x, y, w, h, 32, color)]
    bw, bh = w - 60, h - 44
    k = min(bw / 1479, bh / 2856) if grad else min(bw / 1179, bh / 2556)
    cw, ch = (1479 * k, 2856 * k) if grad else (1179 * k, 2556 * k)
    cx, cy = x + 22, y + (h - ch) / 2
    o.append(rrect(cx + 2, cy + 6, cw - 4, ch, 8, "#000", 'opacity="0.22" filter="url(#blur6)"'))
    if grad:
        o.append(rrect(cx, cy, cw, ch, 7, f"url(#g-{grad})"))
        o.append(fixture(cx + 150 * k, cy + 150 * k, 1179 * k, 2556 * k, 5, sid))
    else:
        o.append(fixture(cx, cy, cw, ch, 6, sid))
    o.append(arrow_button(x + w - 31, y + h - 31, t))
    return "".join(o)


def home_recent(t):
    ink, c = t["ink"], t["cards"]
    o = [home_top(t)]
    o.append(headline(24, 166, [[("Pick up where", False)], [("you ", False), ("left off", True)]], t))
    grads = ["orchid", "sunrise", None, "mint", "ocean", "peach"]
    cw, ch, gap = 171, 214, 8
    for i, g in enumerate(grads):
        x, y = 20 + (i % 2) * (cw + gap), 232 + (i // 2) * (ch + gap)
        o.append(recent_card(x, y, cw, ch, c[i % len(c)], g, f"rc{i}", t))
    o.append(f'<rect x="0" y="690" width="{W}" height="154" fill="url(#fadeHome)"/>')
    o.append(home_bar(t) + home_indicator(ink))
    return page(fade_defs(t) + "".join(o), t["bg"])


# ---------------------------------------------------------------- Editor

def fixture(x, y, w, h, r, sid, redactions=()):
    """The Messages fixture screenshot, drawn small."""
    k = w / 1179
    o = [f'<clipPath id="{sid}"><rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}"/></clipPath><g clip-path="url(#{sid})">',
         f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="#F7F7F7"/>',
         text(x + 110 * k, y + 110 * k, "9:41", 50 * k, 600, "#000"),
         text(x + 60 * k, y + 320 * k, "Messages", 100 * k, 700, "#000")]
    msgs = [("Did the build go out?", False, 600), ("Yes, it's in TestFlight now.", True, 720),
            ("Send me a screenshot of the new editor", False, 824, 2), ("Here it is, with a backdrop and rounded corners.", True, 824, 2),
            ("Looks great. Ship it!", False, 560)]
    yy = 420
    for i, m in enumerate(msgs):
        label, mine, bw = m[0], m[1], m[2]
        lines = m[3] if len(m) > 3 else 1
        bh = 106 + (lines - 1) * 62
        bx = 1179 - bw - 60 if mine else 60
        o.append(rrect(x + bx * k, y + yy * k, bw * k, bh * k, 44 * k, "#007AFF" if mine else "#E3E3E3"))
        words = label.split(" ")
        if lines == 2:
            half = (len(words) + 1) // 2 + (1 if mine else 0)
            rows = [" ".join(words[:half]), " ".join(words[half:])]
        else:
            rows = [label]
        for j, row in enumerate(rows):
            if i in redactions:
                cell = 23 * k
                for c in range(int((bw - 64) / 23)):
                    for r in range(2):
                        shade = (c * 7 + r * 13 + c * c) % 5
                        o.append(f'<rect x="{x + (bx + 32) * k + c * cell}" y="{y + (yy + 30 + j * 62) * k + r * cell}" width="{cell}" height="{cell}" fill="#FFFFFF" opacity="{0.12 + shade * 0.13}"/>')
            else:
                o.append(text(x + (bx + 32) * k, y + (yy + 72 + j * 62) * k, row, 52 * k, 400, "#fff" if mine else "#000"))
        yy += bh + 36
    o.append("</g>")
    return "".join(o)



def stage(cy, height, grad="g-orchid", pad=0.12, sid="fx", backdrop=True, margin=36, radius=14):
    """The preview: the fixture on a backdrop, fitted with generous margins like the system screenshot editor."""
    shot_w, shot_h = 1179, 2556
    p = pad * shot_w if backdrop else 0
    cw, ch = shot_w + 2 * p, shot_h + 2 * p
    k = min(height / ch, (W - 2 * margin) / cw)
    x, y = (W - cw * k) / 2, cy - ch * k / 2
    o = []
    if backdrop:
        if radius:
            o.append(checker(x, y, cw * k, ch * k, sid + "ck"))
        o.append(rrect(x, y, cw * k, ch * k, radius, f"url(#{grad})"))
        o.append(rrect(x + p * k + 2, y + p * k + 8, shot_w * k - 4, shot_h * k, 16, "#000", 'opacity="0.42" filter="url(#blur12)"'))
    o.append(fixture(x + p * k, y + p * k, shot_w * k, shot_h * k, 15 if backdrop else 0, sid))
    return "".join(o), (x + p * k, y + p * k, shot_w * k, shot_h * k)


def checker(x, y, w, h, cid):
    """Transparency shows as a checkerboard only inside the image, never across the whole screen."""
    o = [f'<clipPath id="{cid}"><rect x="{x}" y="{y}" width="{w}" height="{h}"/></clipPath><g clip-path="url(#{cid})">',
         f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="#1A1A1E"/>']
    tile = 9
    for r in range(int(h / tile) + 1):
        for c in range(int(w / tile) + 1):
            if (r + c) % 2 == 0:
                o.append(f'<rect x="{x + c * tile}" y="{y + r * tile}" width="{tile}" height="{tile}" fill="#2A2A30"/>')
    o.append("</g>")
    return "".join(o)


def top_bar(t, size="1479 × 2856"):
    """One row: Done and history on the left, the output size in the middle, export on the right."""
    o = [glass(16, 58, 74, 44, 22, True), text(53, 86, "Done", 16, 600, "#fff", anchor="middle")]
    o.append(glass(98, 58, 84, 44, 22, True))
    o.append(icon("undo", 107, 69, 22, "#fff", 2.1))
    o.append(icon("redo", 151, 69, 22, "#fff", 2.1, opacity=0.35))
    o.append(text(256, 85, size, 12, 500, "#fff", anchor="middle", opacity=0.5))
    o.append(glass(330, 58, 44, 44, 22, True))
    o.append(icon("share", 341, 68, 22, "#fff", 2))
    return "".join(o)


def palette(t, copied=False, selected=None, y=750):
    """One compact glass bar: the four tools, and Copy at the trailing end."""
    accent, on_accent = pop(t)
    o = [glass(16, y, 358, 52, 26, True)]
    for i, ic in enumerate(["backdrop", "crop", "redact", "text"]):
        cx = 47 + i * 50
        o.append(icon(ic, cx - 11, y + 15, 22, accent if ic == selected else "#fff", 1.9))
    w = 108 if copied else 92
    o.append(rrect(368 - w, y + 6, w, 40, 20, accent))
    if copied:
        o.append(icon("check", 368 - w + 14, y + 17, 18, on_accent, 2.6))
        o.append(text(368 - w + 38, y + 31, "Copied", 14, 700, on_accent))
    else:
        o.append(icon("copy", 368 - w + 14, y + 17, 18, on_accent, 2))
        o.append(text(368 - w + 38, y + 31, "Copy", 14, 700, on_accent))
    return "".join(o)


def sheet(height, title, buttons, body, t):
    accent, on_accent = pop(t)
    y = H - height - 8
    o = [rrect(8, y + 10, W - 16, height, 38, "#000", 'opacity="0.55" filter="url(#blur24)"'),
         rrect(8, y, W - 16, height, 38, SHEET, 'fill-opacity="0.96"'),
         rrect(8.6, y + 0.6, W - 17.2, height - 1.2, 37.4, "none", 'stroke="url(#rimDark)" stroke-width="1.2"'),
         rrect(177, y + 6, 36, 5, 2.5, "#FFFFFF", 'opacity="0.3"'),
         text(24, y + 40, title, 19, 800, "#fff", ROUND)]
    bx = W - 24
    for label, kind in reversed(buttons):
        bw = {"Done": 62, "Remove": 76, "Delete": 68, "Reset": 64}.get(label, 34)
        bx -= bw
        if kind == "primary":
            o.append(rrect(bx, y + 18, bw, 34, 17, accent))
            o.append(text(bx + bw / 2, y + 40, label, 14.5, 700, on_accent, anchor="middle"))
        elif kind == "icon":
            o.append(rrect(bx, y + 18, 34, 34, 17, "#FFFFFF", 'fill-opacity="0.1"'))
            o.append(icon(label, bx + 8, y + 26, 18, "#fff", 2))
        else:
            o.append(rrect(bx, y + 18, bw, 34, 17, "#FF6B6B" if kind == "destructive" else "#FFFFFF", 'fill-opacity="0.14"' if kind == "destructive" else 'fill-opacity="0.1"'))
            o.append(text(bx + bw / 2, y + 40, label, 14.5, 600, "#FF7B7B" if kind == "destructive" else "#fff", anchor="middle"))
        bx -= 8
    return "".join(o) + body(y)


def segmented(x, y, w, labels, selected, h=34):
    o = [rrect(x, y, w, h, h / 2, "#FFFFFF", 'fill-opacity="0.08"')]
    sw = w / len(labels)
    for i, label in enumerate(labels):
        if i == selected:
            o.append(rrect(x + sw * i + 3, y + 3, sw - 6, h - 6, (h - 6) / 2, "#FFFFFF", 'fill-opacity="0.2"'))
        o.append(text(x + sw * i + sw / 2, y + h / 2 + 5, label, 13.5, 600, "#fff", anchor="middle", opacity=1 if i == selected else 0.62))
    return "".join(o)



def slider(x, y, w, title, value, accent):
    """The fill under the glass knob carries the color, as in the system's Liquid Glass sliders."""
    o = [text(x, y, title, 13.5, 500, "#fff", opacity=0.92), text(x + w, y, f"{round(value * 100)}%", 13.5, 500, "#9C9AAE", anchor="end")]
    o.append(rrect(x, y + 17, w, 6, 3, "#FFFFFF", 'fill-opacity="0.12"'))
    o.append(rrect(x, y + 17, w * value, 6, 3, accent))
    kx = x + w * value - 18
    o.append(rrect(kx + 1, y + 12, 34, 22, 11, "#000", 'opacity="0.4" filter="url(#blur6)"'))
    o.append(rrect(kx, y + 8, 36, 24, 12, "#FFFFFF", 'fill-opacity="0.92"'))
    return "".join(o)


def editor_frame(body):
    return page(status_bar("#fff") + body + home_indicator("#fff"), CANVAS)


def editor_idle(t):
    st, _ = stage(426, 600, "g-orchid", sid="fxi", margin=24)
    return editor_frame(st + top_bar(t) + palette(t))


def editor_backdrop(t):
    """The panel is one detent, about 40% of the screen. The canvas shrinks above it, so the image stays whole."""
    accent, _ = pop(t)
    st, _ = stage(299, 346, "g-orchid", sid="fxb", margin=24)

    def body(y):
        o = [segmented(24, y + 60, 342, ["Solid", "Colormix", "Image"], 1, 32)]
        gx, gy, s, gap = 24, y + 103, 40, 6
        o.append(f'<clipPath id="sw"><rect x="8" y="{gy - 5}" width="{W - 16}" height="{s + 10}"/></clipPath><g clip-path="url(#sw)">')
        for i, g in enumerate(GRADS[:9]):
            x = gx + i * (s + gap)
            o.append(rrect(x, gy, s, s, 12, f"url(#g-{g})"))
            if g == "orchid":
                o.append(rrect(x - 3, gy - 3, s + 6, s + 6, 15, "none", f'stroke="{accent}" stroke-width="2.5"'))
                o.append(f'<circle cx="{x + s / 2}" cy="{gy + s / 2}" r="9" fill="#000" opacity="0.35"/>')
                o.append(icon("check", x + s / 2 - 6, gy + s / 2 - 6, 12, "#fff", 2.6))
        o.append("</g>")
        ry = gy + s + 11
        o.append(segmented(24, ry, 176, ["Linear", "Mesh"], 0, 32))
        o.append(f'<circle cx="200" cy="{ry + 2}" r="8" fill="{accent}"/>' + icon("lock", 195.5, ry - 2.5, 9, pop(t)[1], 2))
        o.append(rrect(290, ry - 1, 34, 34, 17, "#FFFFFF", 'fill-opacity="0.1"') + icon("swap", 298, ry + 7, 18, "#fff", 2))
        o.append(rrect(332, ry - 1, 34, 34, 17, "#FFFFFF", 'fill-opacity="0.1"') + icon("rotate", 340, ry + 7, 18, "#fff", 2))
        sy = ry + 56
        o.append(slider(24, sy, 163, "Size", 0.5, accent))
        o.append(slider(203, sy, 163, "Shadow", 0.3, accent))
        o.append(slider(24, sy + 54, 163, "Corners", 0.5, accent))
        o.append(rrect(203, sy + 60, 163, 34, 17, "#FFFFFF", 'fill-opacity="0.1"'))
        o.append(text(276, sy + 82, "More", 14, 600, "#fff", anchor="middle"))
        o.append(f'<g transform="translate(300 {sy + 69}) rotate(90 8 8)">' + icon("chevron", 0, 0, 16, "#fff", 2, opacity=0.7) + "</g>")
        return "".join(o)

    return editor_frame(st + top_bar(t) + sheet(348, "Backdrop", [("more", "icon"), ("Remove", "destructive"), ("Done", "primary")], body, t))


def crop_overlay(box, accent):
    x, y, w, h = box
    cx, cy, cw, ch = x + w * 0.03, y + h * 0.06, w * 0.94, h * 0.56
    o = [f'<path fill-rule="evenodd" d="M{x} {y} h{w} v{h} h{-w} Z M{cx} {cy} h{cw} v{ch} h{-cw} Z" fill="#000" opacity="0.6"/>']
    for f in (1 / 3, 2 / 3):
        o.append(f'<path d="M{cx + cw * f} {cy} v{ch} M{cx} {cy + ch * f} h{cw}" stroke="#fff" stroke-opacity="0.5" stroke-width="0.6"/>')
    o.append(f'<rect x="{cx}" y="{cy}" width="{cw}" height="{ch}" fill="none" stroke="#fff" stroke-width="1.5"/>')
    L = 18
    for (px, py, dx, dy) in [(cx, cy, 1, 1), (cx + cw, cy, -1, 1), (cx, cy + ch, 1, -1), (cx + cw, cy + ch, -1, -1)]:
        o.append(f'<path d="M{px} {py + dy * L} V{py} H{px + dx * L}" fill="none" stroke="{accent}" stroke-width="4.5" stroke-linecap="round" stroke-linejoin="round"/>')
    return "".join(o)


def chips(x, y, labels, selected, t):
    """Chips are rounded rectangles, not capsules, so they read as options and not as actions."""
    accent, on_accent = pop(t)
    o = []
    for i, label in enumerate(labels):
        w = 30 + 8.2 * len(label) + (20 if i else 22)
        on = i == selected
        fg = on_accent if on else "#fff"
        o.append(rrect(x, y, w, 38, 10, accent if on else "#FFFFFF", "" if on else 'fill-opacity="0.1"'))
        if i == 0:
            o.append(icon("crop", x + 13, y + 11, 16, fg, 2))
        else:
            a, b = (int(v) for v in label.split(":"))
            gw, gh = (14, 14 * b / a) if a >= b else (14 * a / b, 14)
            o.append(f'<rect x="{x + 20 - gw / 2}" y="{y + 19 - gh / 2}" width="{gw}" height="{gh}" rx="2" fill="none" stroke="{fg}" stroke-width="1.5"/>')
        o.append(text(x + 34, y + 24, label, 14, 600, fg))
        x += w + 8
    return "".join(o)


def editor_crop(t):
    st, box = stage(400, 548, sid="fxc", backdrop=False, margin=24)

    def body(y):
        return chips(24, y + 62, ["Free", "1:1", "4:3", "3:4", "16:9"], 0, t)

    return editor_frame(st + crop_overlay(box, pop(t)[0]) + top_bar(t, "1179 × 2556")
                        + sheet(140, "Crop", [("Reset", "plain"), ("Done", "primary")], body, t))


def editor_redact(t):
    st, box = stage(378, 504, sid="fxr", backdrop=False, margin=24)
    x, y, w, h = box
    k = w / 1179
    sx, sy, sw, sh = x + 24 * k, y + 396 * k, 707 * k, 154 * k
    erased = rrect(sx, sy, sw, sh, 0, "#F7F7F7")
    sel = f'<rect x="{sx}" y="{sy}" width="{sw}" height="{sh}" fill="none" stroke="{pop(t)[0]}" stroke-width="2"/>'

    def body(y):
        return (segmented(24, y + 60, 342, ["Pixelate", "Erase", "Text only"], 1, 32)
                + text(24, y + 114, "Drag over what you want to hide. Erase fills the area", 12.5, 400, "#9C9AAE")
                + text(24, y + 131, "from its edges, and nothing of it is exported.", 12.5, 400, "#9C9AAE"))

    return editor_frame(st + erased + sel + top_bar(t, "1179 × 2556")
                        + sheet(184, "Redact", [("Delete", "destructive"), ("Done", "primary")], body, t))


def editor_text(t):
    accent, _ = pop(t)
    st, box = stage(384, 516, sid="fxt", backdrop=False, margin=24)
    bar = (glass(84, 114, 222, 44, 22, True) + '<circle cx="106" cy="136" r="10" fill="#34D399"/>'
           + icon("check", 99, 129, 14, "#0B0B0D", 2.6) + text(124, 141, "Copied 2 lines", 14, 600)
           + rrect(224, 120, 76, 32, 16, "#FFFFFF", 'fill-opacity="0.12"') + text(262, 141, "Join lines", 12.5, 600, anchor="middle"))

    def body(y):
        o = [text(24, y + 70, "Drag over text or a QR code to copy it.", 12.5, 400, "#9C9AAE")]
        o.append(rrect(24, y + 84, 342, 44, 22, "#FFFFFF", 'fill-opacity="0.1"'))
        o.append(icon("text", 130, y + 95, 22, "#fff", 1.9))
        o.append(text(160, y + 112, "Copy all text", 15, 600))
        return "".join(o)

    return editor_frame(st + top_bar(t, "1179 × 2556") + bar + sheet(172, "Text", [("Done", "primary")], body, t))


def editor_done_menu(t):
    st, _ = stage(426, 600, "g-orchid", sid="fxm", margin=24)
    rows = [("copy", "Copy and Close", "#fff"), ("save", "Save to Photos", "#fff"), ("check", "Keep in Recent", "#fff"),
            ("trash", "Delete", "#FF6B6B")]
    o = [rrect(18, 118, 236, 4 + 46 * len(rows), 24, "#000", 'opacity="0.5" filter="url(#blur24)"'),
         rrect(16, 108, 236, 8 + 46 * len(rows), 24, "#26262B", 'fill-opacity="0.97"'),
         rrect(16.6, 108.6, 234.8, 6.8 + 46 * len(rows), 23.4, "none", 'stroke="url(#rimDark)" stroke-width="1.2"')]
    for i, (ic, label, color) in enumerate(rows):
        y = 112 + i * 46
        o.append(text(36, y + 29, label, 16, 500, color))
        o.append(icon(ic, 212, y + 12, 20, color, 2))
        if i < len(rows) - 1:
            o.append(f'<rect x="32" y="{y + 45.5}" width="220" height="1" fill="#FFFFFF" opacity="0.08"/>')
    return editor_frame(st + top_bar(t) + palette(t) + f'<rect width="{W}" height="{H}" fill="#000" opacity="0.18"/>' + "".join(o))


def editor_copied(t):
    accent, _ = pop(t)
    st, _ = stage(426, 600, "g-orchid", sid="fxk", margin=24)
    hud = [f'<rect width="{W}" height="{H}" fill="#000" opacity="0.25"/>', glass(123, 330, 144, 150, 36, True),
           doodle("check", 157, 348, 76, accent), doodle("sparkle", 236, 338, 22, accent), doodle("sparkle", 136, 392, 14, accent),
           text(195, 458, "Copied", 17, 700, "#fff", ROUND, "middle")]
    return editor_frame(st + top_bar(t) + palette(t, copied=True) + "".join(hud))


# ---------------------------------------------------------------- Pro and Settings

def paywall(t):
    ink, bg, c = t["ink"], t["bg"], t["cards"]
    o = [status_bar(ink)]
    o.append(rrect(20, 62, 350, 232, 32, c[0]))
    o.append(soft_button(314, 74, t, "xmark"))
    o.append(doodle("shot", 150, 78, 196, ink, rotate=6))
    o.append(doodle("camera", 52, 166, 100, ink, rotate=-9))
    o.append(doodle("sparkle", 104, 100, 30, ink))
    o.append(headline(24, 342, [[("Unlock ", False), ("Shott Pro", True)]], t, 32))
    o.append(text(24, 370, "Every backdrop and tool, once.", 15, 400, ink, opacity=0.6))
    cy = 390
    o.append(rrect(20, cy, 350, 226, 32, t["surface"]))
    rows = [("mesh", "Mesh gradients", "Soft, multi-color backdrops."),
            ("photo", "Image backdrops", "Bundled wallpapers or your own photo."),
            ("star", "Your default look", "New screenshots open with your backdrop."),
            ("wand", "Every future tool", "Combine, resize, overlays and annotations.")]
    for i, (ic, title, detail) in enumerate(rows):
        y = cy + 18 + i * 50
        o.append(icon(ic, 40, y + 7, 22, ink, 1.9))
        o.append(text(78, y + 14, title, 15, 600, ink))
        o.append(text(78, y + 33, detail, 13, 400, ink, opacity=0.6))
    by = 634
    o.append(rrect(20, by, 350, 58, 29, ink))
    o.append(text(195, by + 36, "Unlock for $9.99", 17, 700, bg, anchor="middle"))
    o.append(text(195, by + 82, "One-time purchase. No subscription.", 13, 500, ink, anchor="middle", opacity=0.6))
    o.append(text(195, by + 112, "Restore Purchases", 15, 600, ink, anchor="middle"))
    o.append(text(183, by + 142, "Terms of Use", 13, 400, ink, anchor="end", opacity=0.6))
    o.append(text(207, by + 142, "Privacy Policy", 13, 400, ink, opacity=0.6))
    o.append(home_indicator(ink))
    return page("".join(o), bg)


def settings(t):
    ink, bg, c = t["ink"], t["bg"], t["cards"]
    o = [status_bar(ink), text(195, 86, "Settings", 17, 600, ink, anchor="middle")]
    o.append(rrect(304, 62, 66, 38, 19, ink) + text(337, 86, "Done", 16, 600, bg, anchor="middle"))
    y = 124
    o.append(rrect(20, y, 350, 124, 32, c[0]))
    o.append(headline(40, y + 50, [[("Unlock ", False), ("Shott Pro", True)]], t, 24))
    o.append(text(40, y + 76, "Every backdrop and tool.", 14, 400, ink, opacity=0.7))
    o.append(arrow_button(322, y + 62, t))
    y = 264
    o.append(rrect(20, y, 350, 52, 26, t["surface"]))
    o.append(text(40, y + 31, "Restore Purchases", 16, 500, ink))
    o.append(text(36, y + 86, "About", 13, 600, ink, opacity=0.6))
    y += 98
    o.append(rrect(20, y, 350, 156, 28, t["surface"]))
    for i, (label, value) in enumerate([("Privacy Policy", None), ("Terms of Use", None), ("Version", "0.1.3 (42)")]):
        yy = y + i * 52
        o.append(text(40, yy + 31, label, 16, 400, ink))
        if value:
            o.append(text(350, yy + 31, value, 16, 400, ink, anchor="end", opacity=0.6))
        else:
            o.append(icon("chevron", 334, yy + 17, 16, ink, 2, opacity=0.4))
        if i < 2:
            o.append(f'<rect x="40" y="{yy + 51.5}" width="330" height="1" fill="{ink}" opacity="0.08"/>')
    o.append(home_indicator(ink))
    return page("".join(o), bg)


SCREENS = {
    "home-empty": lambda: home_empty(LIGHT),
    "home-empty-dark": lambda: home_empty(DARK),
    "home-recent": lambda: home_recent(LIGHT),
    "home-recent-dark": lambda: home_recent(DARK),
    "editor": lambda: editor_idle(LIGHT),
    "editor-done-menu": lambda: editor_done_menu(LIGHT),
    "editor-backdrop": lambda: editor_backdrop(LIGHT),
    "editor-crop": lambda: editor_crop(LIGHT),
    "editor-redact": lambda: editor_redact(LIGHT),
    "editor-text": lambda: editor_text(LIGHT),
    "editor-copied": lambda: editor_copied(LIGHT),
    "paywall": lambda: paywall(LIGHT),
    "settings": lambda: settings(LIGHT),
    "settings-dark": lambda: settings(DARK),
}


def main():
    args = sys.argv[1:]
    png = Path(args[args.index("--png") + 1]) if "--png" in args else None
    fonts = [args[args.index("--fonts") + 1]] if "--fonts" in args else None
    for stale in HERE.glob("*.svg"):
        stale.unlink()
    for name, make in SCREENS.items():
        path = HERE / f"{name}.svg"
        path.write_text(make())
        if png:
            import resvg_py
            png.mkdir(parents=True, exist_ok=True)
            data = bytes(resvg_py.svg_to_bytes(svg_path=str(path), zoom=2, font_dirs=fonts))
            (png / f"{name}.png").write_bytes(data)
    print(f"wrote {len(SCREENS)} mockups to {HERE}" + (f" and PNGs to {png}" if png else ""))


if __name__ == "__main__":
    main()
