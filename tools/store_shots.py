#!/usr/bin/env python3
"""Composes the App Store and Google Play images from the raw QA material.

Input : exports/store/raw/<locale>/<NN-id>/{phone,tablet}.png, hero.png, callout.png, skin_*.png, rects.json
        (`godot -- qa=store_raw`), store/headlines.csv and the game's own sprites.
Output: exports/store/{appstore/iphone-6.9,appstore/ipad-13,play/phone}/<locale>/NN-id.png,
        exports/store/play/feature-graphic.png and exports/store/contact/*.png.
The spec is docs/arte/capturas-tienda.md; every number below comes from it. Run: tools/dev.sh tiendas componer
(or `python3 tools/store_shots.py [--locale en] [--shot 03]` to compose a part: it keeps the other outputs).
"""
from __future__ import annotations

import argparse
import csv
import json
import shutil
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

REPO = Path(__file__).resolve().parent.parent
SPR = REPO / "assets" / "sprites"
FONT = REPO / "assets" / "fonts" / "VT323-Regular.ttf"
HEADLINES = REPO / "store" / "headlines.csv"
OUT = REPO / "exports" / "store"
RAW = OUT / "raw"

INK, RIM, STONE, CREAM, SHADOW = "#100E13", "#4A4145", "#28232A", "#EAD6AC", "#060508"
TEXT, RED, GOLD, GLOW = "#F4E8D0", "#EB6650", "#F5C65A", "#B93B37"

# (QA / headline column, store folder, shown name)
LOCALES = [("en", "en-US"), ("es", "es-ES"), ("pt_BR", "pt-BR"), ("fr", "fr-FR"), ("de", "de-DE"), ("it", "it-IT")]
# The 7 shots: key (headline row and folder), accent of line 2.
SHOTS = [
    ("01-merge", RED), ("02-boss", GOLD), ("03-horde", RED), ("04-shop", GOLD),
    ("05-chapters", RED), ("06-endless", GOLD), ("07-golden", GOLD),
]
SKINS = ["frost", "violet", "royal"]
MAX_LINE = 19      # more characters than this on a line: the compositor fails
SOFT_LINE = 16     # more than this: a warning

BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]])
GLOW_LEVELS = np.array([0.0, 0.06, 0.13, 0.21, 0.30])


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


class Size:
    """One output size. Everything the spec gives per size is here; the rest is multiples of P."""

    def __init__(self, folder, key, W, H, P, ks, top, maxw, screen, ext, margin, bottom, raw_pass,
                 hero_scale, bust, glow, callout_lift=0):
        self.folder, self.key, self.W, self.H, self.P = folder, key, W, H, P
        self.ks, self.top, self.maxw = ks, top, maxw
        self.screen, self.ext = screen, ext          # screen (w, h) and the phone's exterior top-left
        self.margin, self.bottom = margin, bottom    # left edge of the left protagonists; their bottom gap
        self.raw_pass = raw_pass                     # which raw pass is the screen (and the rects layout)
        self.hero_scale, self.bust = hero_scale, bust
        self.glow = glow                             # (cx, cy, R)
        self.callout_lift = callout_lift             # px the horde callout sits above the centre of its row
        self.s = P / 12.0                            # scale of the spec's 1320-wide measures
        self.right = W - margin                      # right edge of the right protagonists

    @property
    def screen_xy(self):
        return (self.ext[0] + 5 * self.P, self.ext[1] + 5 * self.P)

    @property
    def ext_size(self):
        return (self.screen[0] + 10 * self.P, self.screen[1] + 10 * self.P)

    def sc(self, v):
        return int(round(v * self.s))


IPHONE = Size("appstore/iphone-6.9", "iphone-6.9", 1320, 2868, 12, (7, 6, 5), 96, 1176, (1032, 2237), (84, 420),
              36, 36, "phone", 1.0, 6, (1320 / 2, 0.314 * 2868, 0.523 * 2868), callout_lift=12)
IPAD = Size("appstore/ipad-13", "ipad-13", 2064, 2752, 12, (8, 7, 6), 96, 1872, (1560, 2080), (192, 480),
            144, 36, "tablet", 1.0, 6, (2064 / 2, 0.314 * 2752, 0.523 * 2752))
PLAY = Size("play/phone", "play-phone", 1080, 1920, 10, (6, 5, 4), 48, 984, (660, 1431), (160, 336),
            120, 30, "phone", 0.7, 4, (1080 / 2, 0.314 * 1920, 0.523 * 1920))
SIZES = [IPHONE, IPAD, PLAY]
FEATURE_SIZE = (1024, 500)


# ---------------------------------------------------------------------------
# Pixel helpers
# ---------------------------------------------------------------------------

def wall(W, H, P, x0, cx, cy, R):
    """The game's stone floor, darker, scaled by P/2, with the red glow in P-sized dithered steps."""
    tile = np.array(Image.open(SPR / "ui" / "stone_floor.png").convert("RGB"))
    for a, b in (("#211D24", "#16131A"), ("#16141B", "#0D0B10"), ("#302A32", "#221E26")):
        tile[(tile == rgb(a)).all(-1)] = rgb(b)
    s = P // 2
    tile = np.kron(tile, np.ones((s, s, 1), dtype=np.uint8))
    th, tw = tile.shape[:2]
    big = np.tile(tile, (H // th + 2, (W + tw) // tw + 2, 1))
    ox = x0 % tw
    base = big[:H, ox:ox + W].astype(float)
    gy, gx = np.mgrid[0:-(-H // P), 0:-(-W // P)]
    d = np.hypot(gx * P + P / 2 - cx, (gy * P + P / 2 - cy) * 1.15) / R
    a = 0.30 * np.clip(1 - d, 0, None)
    idx = np.clip(np.searchsorted(GLOW_LEVELS, a, side="right") - 1, 0, 3)
    frac = (a - GLOW_LEVELS[idx]) / (GLOW_LEVELS[idx + 1] - GLOW_LEVELS[idx])
    level = np.where(frac > (BAYER[gy % 4, gx % 4] + 0.5) / 16.0, idx + 1, idx)
    alpha = np.kron(GLOW_LEVELS[level], np.ones((P, P)))[:H, :W][..., None]
    out = base * (1 - alpha) + np.array(rgb(GLOW), float) * alpha
    return Image.fromarray(np.rint(out).clip(0, 255).astype(np.uint8)).convert("RGBA")


def stepped_mask(w, h, r, P):
    """Rounded rectangle whose corners step in whole P: radius r (in P)."""
    m = Image.new("L", (w, h), 255)
    d = ImageDraw.Draw(m)
    for k in range(r):
        yk = (k + 0.5) / r
        inset = int(round((1 - np.sqrt(max(0.0, 1 - (1 - yk) ** 2))) * r)) * P
        if inset <= 0:
            continue
        y0, y1 = k * P, (k + 1) * P
        for (x0, x1) in ((0, inset), (w - inset, w)):
            d.rectangle((x0, y0, x1 - 1, y1 - 1), fill=0)
            d.rectangle((x0, h - y1, x1 - 1, h - y0 - 1), fill=0)
    return m


def phone_frame(screen, P):
    """Bezel from the outside in: 1P ink, 1P rim, 2P stone, 1P ink. Screen radius 6P, each layer adds its width."""
    sw, sh = screen.size
    b = 5 * P
    W, H = sw + 2 * b, sh + 2 * b
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    for inset, color, rad in ((0, INK, 11), (P, RIM, 10), (2 * P, STONE, 9), (4 * P, INK, 7)):
        w, h = W - 2 * inset, H - 2 * inset
        img.paste(Image.new("RGBA", (w, h), color), (inset, inset), stepped_mask(w, h, rad, P))
    img.paste(screen.convert("RGBA"), (b, b), stepped_mask(sw, sh, 6, P))
    ImageDraw.Draw(img).rectangle((5 * P, P, 6 * P - 1, 2 * P - 1), fill=CREAM)   # corner glint
    return img


def put(canvas, img, x, y, off, P, alpha=200):
    """Pastes img with its hard shadow (the silhouette in #060508, shifted off*P)."""
    a = img.split()[3].point(lambda v: alpha if v > 0 else 0)
    sh = Image.new("RGBA", img.size, rgb(SHADOW) + (0,))
    sh.putalpha(a)
    canvas.alpha_composite(sh, (int(x + off[0] * P), int(y + off[1] * P)))
    canvas.alpha_composite(img, (int(x), int(y)))


def frame_prop(img, P):
    """Prop frame: 1P ink outside, 1P rim inside, a cream P-square on the top-left."""
    w, h = img.size
    out = Image.new("RGBA", (w + 4 * P, h + 4 * P), INK)
    d = ImageDraw.Draw(out)
    d.rectangle((P, P, w + 3 * P - 1, h + 3 * P - 1), fill=RIM)
    out.paste(img.convert("RGBA"), (2 * P, 2 * P))
    d.rectangle((P, P, 2 * P - 1, 2 * P - 1), fill=CREAM)
    return out


def sprite(path, scale, frame=None):
    im = Image.open(path).convert("RGBA")
    if frame is not None:
        im = im.crop((frame * 16, 0, frame * 16 + 16, im.height))
    return im.resize((im.width * scale, im.height * scale), Image.NEAREST)


def tint(img, color):
    a = np.array(img).astype(float)
    m = a[..., 3] > 0
    a[m, :3] = a[m, :3] / 255.0 * np.array(rgb(color), float)
    return Image.fromarray(a.clip(0, 255).astype(np.uint8))


def nine_slice(path, w, h, s, border=5):
    """A 16x16 GUI sprite stretched to w x h with borders of `border` source pixels at integer scale s."""
    im = Image.open(path).convert("RGBA")
    out = Image.new("RGBA", (w, h))
    bb = border * s
    sz = im.width

    def piece(box, size):
        return im.crop(box).resize(size, Image.NEAREST)

    b = border
    out.paste(piece((0, 0, b, b), (bb, bb)), (0, 0))
    out.paste(piece((sz - b, 0, sz, b), (bb, bb)), (w - bb, 0))
    out.paste(piece((0, sz - b, b, sz), (bb, bb)), (0, h - bb))
    out.paste(piece((sz - b, sz - b, sz, sz), (bb, bb)), (w - bb, h - bb))
    out.paste(piece((b, 0, sz - b, b), (w - 2 * bb, bb)), (bb, 0))
    out.paste(piece((b, sz - b, sz - b, sz), (w - 2 * bb, bb)), (bb, h - bb))
    out.paste(piece((0, b, b, sz - b), (bb, h - 2 * bb)), (0, bb))
    out.paste(piece((sz - b, b, sz, sz - b), (bb, h - 2 * bb)), (w - bb, bb))
    out.paste(piece((b, b, sz - b, sz - b), (w - 2 * bb, h - 2 * bb)), (bb, bb))
    return out


_FONT = None


def hline(text, k, color):
    """One line of VT323 24 px, no antialiasing, safe fake bold (1 px to the right where no gap closes), scaled xk with nearest, shadow in
    ink: the silhouette 2k down, joined by the same one k to the right. Returns (image, baseline y in the image);
    the image is cropped to the ink horizontally and keeps the full 32k-high box."""
    global _FONT
    if _FONT is None:
        _FONT = ImageFont.truetype(str(FONT), 24)
    f = _FONT
    w = int(f.getlength(text)) + 4
    m = Image.new("L", (w, 32), 0)
    d = ImageDraw.Draw(m)
    d.fontmode = "1"
    d.text((1, 24), text, font=f, fill=255, anchor="ls")
    src = np.array(m) > 0
    # Safe fake bold: grow 1 px right, except where it would close a 1-px gap (keeps M, W, N strokes open).
    src = src | (np.roll(src, 1, axis=1) & ~np.roll(src, -1, axis=1))
    a = np.repeat(np.repeat(src, k, axis=0), k, axis=1)
    a = np.pad(a, ((0, 2 * k), (0, k)))
    out = np.zeros(a.shape + (4,), np.uint8)
    sh = np.roll(a, 2 * k, 0) | np.roll(np.roll(a, 2 * k, 0), k, 1)
    out[sh] = rgb(INK) + (255,)
    out[a] = rgb(color) + (255,)
    im = Image.fromarray(out)
    bb = im.getbbox()
    return im.crop((bb[0], 0, bb[2], im.height)), 24 * k


def text_ink(text, k, color):
    """Like hline, cropped to the ink on both axes."""
    im, _ = hline(text, k, color)
    return im.crop(im.getbbox())


# ---------------------------------------------------------------------------
# Inputs and validation
# ---------------------------------------------------------------------------

class SpecError(Exception):
    pass


def load_headlines():
    """{shot key: {locale: [line1, line2]}}; fails on empty cells, bad lengths and French colons."""
    if not HEADLINES.exists():
        raise SpecError("falta %s" % HEADLINES)
    with open(HEADLINES, newline="", encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    table = {r["keys"]: r for r in rows}
    out = {}
    for key, _ in SHOTS:
        if key not in table:
            raise SpecError("headlines.csv: falta la fila %s" % key)
        out[key] = {}
        for loc, _ in LOCALES:
            cell = (table[key].get(loc) or "").strip()
            if not cell:
                raise SpecError("headlines.csv: celda vacia en %s / %s" % (key, loc))
            lines = cell.split("|")
            if len(lines) != 2 or not all(l.strip() for l in lines):
                raise SpecError("headlines.csv: %s / %s necesita 2 lineas separadas por |: %r" % (key, loc, cell))
            for line in lines:
                if len(line) > MAX_LINE:
                    raise SpecError("headlines.csv: %s / %s tiene %d caracteres (maximo %d): %r" % (key, loc, len(line), MAX_LINE, line))
                if len(line) > SOFT_LINE:
                    print("  aviso: %s / %s tiene %d caracteres (recomendado %d): %r" % (key, loc, len(line), SOFT_LINE, line))
                if loc == "fr":
                    for i, ch in enumerate(line):
                        if ch == ":" and (i == 0 or line[i - 1] != " "):
                            raise SpecError("headlines.csv: %s / fr necesita U+00A0 antes de ':': %r" % (key, line))
            out[key][loc] = lines
    return out


def check_fit(headlines):
    """Every headline has to fit at the smallest k of every size; returns the k each one gets {(size, key, loc): k}."""
    used = {}
    for size in SIZES:
        for key, _ in SHOTS:
            for loc, _ in LOCALES:
                lines = headlines[key][loc]
                chosen = None
                for k in size.ks:
                    if all(hline(l.upper(), k, TEXT)[0].width <= size.maxw for l in lines):
                        chosen = k
                        break
                if chosen is None:
                    widths = [hline(l.upper(), size.ks[-1], TEXT)[0].width for l in lines]
                    raise SpecError("el titular %s / %s no cabe en %s ni con k=%d (anchos %s, maximo %d)"
                                    % (key, loc, size.key, size.ks[-1], widths, size.maxw))
                used[(size.key, key, loc)] = chosen
    return used


def _png_size(path):
    with Image.open(path) as im:
        return im.size


def check_raw(locales, keys):
    """The raw material exists and has the expected sizes."""
    problems = []
    for loc, _ in locales:
        for key in keys:
            d = RAW / loc / key
            for name, size in (("phone.png", (1032, 2237)), ("tablet.png", (1560, 2080))):
                p = d / name
                if not p.exists():
                    problems.append("falta %s" % p.relative_to(REPO))
                elif _png_size(p) != size:
                    problems.append("%s mide %s y debia medir %s" % (p.relative_to(REPO), _png_size(p), size))
            if not (d / "rects.json").exists():
                problems.append("falta %s" % (d / "rects.json").relative_to(REPO))
            need = {"01-merge": ["hero"], "02-boss": ["hero"], "03-horde": ["callout"], "06-endless": ["hero"],
                    "07-golden": ["hero"] + ["skin_%s" % s for s in SKINS]}.get(key, [])
            for name in need:
                p = d / (name + ".png")
                if not p.exists():
                    problems.append("falta %s" % p.relative_to(REPO))
                    continue
                w, h = _png_size(p)
                if name.startswith("skin_"):
                    ok = (w, h) == (32, 32)
                elif name == "hero":
                    ok = 400 <= w <= 500 and abs(w - h) <= 2
                else:
                    ok = w > 1200 and 100 < h < 400
                if not ok:
                    problems.append("%s mide %dx%d: no es lo esperado" % (p.relative_to(REPO), w, h))
    if problems:
        raise SpecError("material en bruto incompleto (corre `tools/dev.sh tiendas`):\n  " + "\n  ".join(problems[:20]))


# ---------------------------------------------------------------------------
# Composition
# ---------------------------------------------------------------------------

_wall_cache = {}


def get_wall(size, index):
    key = (size.key, index)
    if key not in _wall_cache:
        cx, cy, R = size.glow
        _wall_cache[key] = wall(size.W, size.H, size.P, index * size.W, cx, cy, R)
    return _wall_cache[key].copy()


def load_screen(size, loc, key):
    src = Image.open(RAW / loc / key / ("tablet.png" if size.raw_pass == "tablet" else "phone.png")).convert("RGB")
    if src.size != size.screen:
        src = src.resize(size.screen, Image.LANCZOS)
    return src


def board_bottom(size, loc, key):
    """Canvas y of the last row of the board on the phone screen."""
    r = rects_of(loc, key)[size.raw_pass]["board"]
    return size.screen_xy[1] + (r[1] + r[3]) * size.screen[1] / 852.0


def log_bottom(size, loc, key):
    """Canvas y of the bottom edge of the event log panel."""
    r = rects_of(loc, key)[size.raw_pass]["log"]
    return size.screen_xy[1] + (r[1] + r[3]) * size.screen[1] / 852.0


def screen_bottom(size):
    return size.screen_xy[1] + size.screen[1]


def load_hero(size, loc, key):
    """The 5x crop (scaled for the size) inside its prop frame. It sits with its bottom edge `bottom` above the canvas
    edge and its top at least 12*s below the board: when it does not fit, the crop is shrunk with LANCZOS."""
    hero = Image.open(RAW / loc / key / "hero.png").convert("RGBA")
    side = round(hero.width * size.hero_scale)
    room = size.H - size.bottom - (board_bottom(size, loc, key) + size.sc(12)) - 4 * size.P
    side = min(side, int(room))
    if side < 200:
        raise SpecError("%s / %s: la ficha no cabe bajo el tablero (%d px)" % (loc, key, side))
    if side != hero.width:
        hero = hero.resize((side, round(hero.height * side / hero.width)), Image.LANCZOS)
    return frame_prop(hero, size.P)


def rects_of(loc, key):
    return json.loads((RAW / loc / key / "rects.json").read_text())


def headline_k(size, lines):
    for k in size.ks:
        if all(hline(l.upper(), k, TEXT)[0].width <= size.maxw for l in lines):
            return k
    raise SpecError("el titular %r no cabe en %s" % (lines, size.key))


def compose(size, index, key, accent, loc, lines):
    P, W, H, s = size.P, size.W, size.H, size.s
    canvas = get_wall(size, index)
    # Headline: the baselines sit at top + 16k and +22k below.
    k = headline_k(size, lines)
    b1 = size.top + 16 * k
    for j, (text, color) in enumerate(zip(lines, (TEXT, accent))):
        im, base = hline(text.upper(), k, color)
        canvas.alpha_composite(im, ((W - im.width) // 2, b1 + j * 22 * k - base))
    # Phone (or tablet): shadow and frame around the raw screen, pasted without scaling.
    frame = phone_frame(load_screen(size, loc, key), P)
    put(canvas, frame, size.ext[0], size.ext[1], (2, 3), P, alpha=170)
    PROTAGONISTS[key](canvas, size, loc, key, accent)
    return canvas.convert("RGB")


def hero_bottom_left(size, hero):
    return size.margin, size.H - size.bottom - hero.height


def hero_bottom_right(size, hero):
    return size.right - hero.width, size.H - size.bottom - hero.height


def p01(canvas, size, loc, key, accent):
    P, s = size.P, size.s
    hero = load_hero(size, loc, key)
    x, y = hero_bottom_left(size, hero)
    put(canvas, hero, x, y, (1, 2), P)
    # The slash is as big as the tile's picture (0.9 of it), so the heart and the "1" stay readable.
    slash = sprite(SPR / "vfx" / "slash.png", max(1, int(0.9 * (hero.width - 4 * P) / 16)), frame=2)
    canvas.alpha_composite(slash, (x + (hero.width - slash.width) // 2, y + (hero.height - slash.height) // 2))
    # (fx, dx, fy, dy): from the tile's top-left, plus its width (fx=1) or height (fy=1) when set; dx, dy in 1320-wide units.
    for fx, dx, fy, dy in ((1, -36, 0, 24), (0, -12, 0, 120), (1, 0, 1, -48), (1, 120, 1, -36)):
        chunk = tint(sprite(SPR / "ui" / "particle_chunk.png", P), "#CC1A1A")
        put(canvas, chunk, x + fx * hero.width + size.sc(dx), y + fy * hero.height + size.sc(dy), (1, 1), P)
    # The coin and the "+4" sit in the strip between the log and the bottom of the screen.
    coin = sprite(SPR / "ui" / "coin.png", P)
    bb = coin.getbbox()
    vis = bb[3] - bb[1]
    lb = log_bottom(size, loc, key)
    mid = max((lb + screen_bottom(size)) / 2, lb + vis / 2 + P)
    cx, cy = x + hero.width + size.sc(24), round(mid - bb[1] - vis / 2)
    put(canvas, coin, cx, cy, (1, 1), P)
    k = max(1, round(8 * s))
    txt, base = hline("+4", k, GOLD)
    canvas.alpha_composite(txt, (cx + coin.width + size.sc(12), cy + coin.height // 2 + 8 * k - base))


def p02(canvas, size, loc, key, accent):
    P = size.P
    hero = load_hero(size, loc, key)
    x, y = hero_bottom_right(size, hero)
    put(canvas, hero, x, y, (1, 2), P)
    # The hit sits outside the tile, on its left (right edge 12*s before it), centred in the strip between the log and
    # the bottom of the screen.
    dmg = text_ink("-2", max(1, round(8 * size.s)), RED)
    mid = (log_bottom(size, loc, key) + screen_bottom(size)) / 2
    canvas.alpha_composite(dmg, (x - size.sc(12) - dmg.width, round(mid - dmg.height / 2)))


def p03(canvas, size, loc, key, accent):
    P = size.P
    rect = rects_of(loc, key)[size.raw_pass]["callout"]
    row = Image.open(RAW / loc / key / "callout.png").convert("RGBA")
    width = min(size.W - size.sc(72), size.ext_size[0] + size.sc(144))   # the framed prop
    cw = width - 4 * P
    row = row.resize((cw, round(row.height * cw / row.width)), Image.LANCZOS)
    prop = frame_prop(row, P)
    scale = size.screen[1] / 852.0
    centre = size.screen_xy[1] + (rect[1] + rect[3] / 2.0) * scale
    put(canvas, prop, (size.W - prop.width) // 2, round(centre - prop.height / 2.0) - size.callout_lift, (1, 2), P)


def p04(canvas, size, loc, key, accent):
    P = size.P
    bomb = sprite(SPR / "items" / "item-bomb.png", P)
    x, y = size.margin - P, size.H - (size.bottom + P) - bomb.height
    put(canvas, bomb, x, y, (1, 1), P)
    for dx, dy in ((bomb.width - 30, 150), (bomb.width + 100, 230)):
        put(canvas, sprite(SPR / "ui" / "coin.png", P), x + size.sc(dx), y + size.sc(dy), (1, 1), P)


def p05(canvas, size, loc, key, accent):
    P = size.P
    bust = size.bust
    pw = 32 * bust + 20
    x0 = (size.W - 6 * pw) // 2
    for n in range(1, 7):
        fr = nine_slice(SPR / "ui" / "tile_boss.png", pw, pw, 2)
        fr.alpha_composite(sprite(SPR / "bosses" / ("boss_%d.png" % n), bust), (10, 10))
        bottom = size.H - (size.bottom + (4 * P if n % 2 == 0 else 2 * P))
        put(canvas, fr, x0 + (n - 1) * pw, bottom - pw, (1, 1), P)


def p06(canvas, size, loc, key, accent):
    P = size.P
    hero = load_hero(size, loc, key)
    x, y = hero_bottom_right(size, hero)
    put(canvas, hero, x, y, (1, 2), P)
    trophy = sprite(SPR / "ui" / "trophy.png", P)
    put(canvas, trophy, x - trophy.width + 2 * P, size.H - (size.bottom + 2 * P) - trophy.height, (1, 1), P)


def p07(canvas, size, loc, key, accent):
    P = size.P
    hero = load_hero(size, loc, key)
    x, y = hero_bottom_left(size, hero)
    put(canvas, hero, x, y, (1, 2), P)
    bust = size.bust
    pw = 32 * bust + 20
    for i, skin in enumerate(SKINS):
        fr = nine_slice(SPR / "ui" / "tile.png", pw, pw, 2)
        face = Image.open(RAW / loc / key / ("skin_%s.png" % skin)).convert("RGBA")
        fr.alpha_composite(face.resize((32 * bust, 32 * bust), Image.NEAREST), (10, 10))
        bottom = size.H - (size.bottom + (4 * P if i == 1 else 2 * P))
        put(canvas, fr, size.right - (3 - i) * pw, bottom - pw, (1, 1), P)
    # The sparkles go last, over the portraits.
    for fx, dx, fy, dy in ((0, -12, 0, 96), (1, 24, 1, -252)):
        put(canvas, sprite(SPR / "ui" / "sparkle.png", P // 2), x + fx * hero.width + size.sc(dx),
            y + fy * hero.height + size.sc(dy), (1, 1), P)


PROTAGONISTS = {
    "01-merge": p01, "02-boss": p02, "03-horde": p03, "04-shop": p04, "05-chapters": p05, "06-endless": p06,
    "07-golden": p07,
}


def feature_graphic():
    W, H = FEATURE_SIZE
    P = 8
    canvas = wall(W, H, P, 0, 760, 300, 600)
    b1 = 192
    for j, (text, color) in enumerate((("GOBLIN", TEXT), ("SHIFT", RED))):
        im, base = hline(text, 6, color)
        canvas.alpha_composite(im, (80, b1 + j * 22 * 6 - base))
    boss = sprite(SPR / "bosses" / "boss_6.png", 12)
    put(canvas, boss, 600, 512 - boss.height, (1, 0), P)
    put(canvas, sprite(SPR / "ui" / "sparkle.png", 6), 548, 132, (1, 1), P)
    return canvas.convert("RGB")


def contact_sheet(size, rows, tag):
    """One row per language, one column per shot, at 1/5."""
    cw, ch = size.W // 5, size.H // 5
    gap = 8
    sheet = Image.new("RGB", (len(SHOTS) * cw + (len(SHOTS) - 1) * gap, len(rows) * ch + (len(rows) - 1) * gap), (240, 240, 240))
    for r, imgs in enumerate(rows):
        for c, im in enumerate(imgs):
            sheet.paste(im.resize((cw, ch), Image.LANCZOS), (c * (cw + gap), r * (ch + gap)))
    path = OUT / "contact" / ("%s.png" % tag)
    path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path)
    return path


def check_output(path, size=None):
    """The file is a PNG with the exact size (any size when None) and no alpha channel."""
    with Image.open(path) as im:
        if size is not None and im.size != size:
            raise SpecError("%s mide %s y debia medir %s" % (path.relative_to(REPO), im.size, size))
        if im.mode != "RGB":
            raise SpecError("%s es %s: tiene que ser RGB sin alfa" % (path.relative_to(REPO), im.mode))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--locale", help="solo este idioma (en, es, pt_BR, fr, de, it)")
    ap.add_argument("--shot", help="solo esta toma (01..07)")
    args = ap.parse_args()
    started = time.time()
    partial = bool(args.locale or args.shot)
    locales = [l for l in LOCALES if not args.locale or l[0] == args.locale]
    shots = [s for s in SHOTS if not args.shot or s[0].startswith(args.shot)]
    if not locales or not shots:
        raise SpecError("--locale o --shot no coinciden con ningun idioma o toma")

    print("Validando titulares y material en bruto...")
    headlines = load_headlines()
    used = check_fit(headlines)
    check_raw(locales, [s[0] for s in shots])
    for size in SIZES:
        ks = sorted(set(used[(size.key, key, loc)] for key, _ in SHOTS for loc, _ in LOCALES))
        print("  %s: titulares a k=%s" % (size.key, ", ".join(map(str, ks))))

    if not partial:
        for sub in ("appstore", "play", "contact"):
            shutil.rmtree(OUT / sub, ignore_errors=True)
    written = []
    sheets = {size.key: [] for size in SIZES}
    for loc, store_loc in locales:
        rows = {size.key: [] for size in SIZES}
        for index, (key, accent) in enumerate(SHOTS):
            if key not in [s[0] for s in shots]:
                continue
            for size in SIZES:
                img = compose(size, index, key, accent, loc, headlines[key][loc])
                path = OUT / size.folder / store_loc / ("%s.png" % key)
                path.parent.mkdir(parents=True, exist_ok=True)
                img.save(path)
                written.append((path, size))
                rows[size.key].append(img)
        for size in SIZES:
            sheets[size.key].append(rows[size.key])
        print("  %s listo" % store_loc)

    if not partial:
        feat = OUT / "play" / "feature-graphic.png"
        feat.parent.mkdir(parents=True, exist_ok=True)
        feature_graphic().save(feat)
        written.append((feat, None))
        for size in SIZES:
            contact_sheet(size, sheets[size.key], size.key)
    for path, size in written:
        check_output(path, (size.W, size.H) if size else FEATURE_SIZE)
    if not partial:
        for size in SIZES:
            check_output(OUT / "contact" / ("%s.png" % size.key))
        expected = len(LOCALES) * len(SHOTS) * len(SIZES) + 1
        if len(written) != expected:
            raise SpecError("se esperaban %d imagenes y hay %d" % (expected, len(written)))
    print("Hecho: %d imagenes en %.0f s -> %s" % (len(written), time.time() - started, OUT.relative_to(REPO)))


if __name__ == "__main__":
    try:
        main()
    except SpecError as err:
        print("ERROR: %s" % err, file=sys.stderr)
        sys.exit(1)
