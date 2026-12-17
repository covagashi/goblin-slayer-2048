#!/usr/bin/env python3
"""Draw the six chapter bosses and the blocked-cell portcullis with Pillow.

Same rules as generate_goblins.py: every mark on the integer 32 px grid, no
resize, blur, antialiasing or quantization. A boss is a goblin bust built
bigger: shoulders to both edges, ears up to the canvas edge, a wider jaw with
tusks and an INK V brow.
"""

from pathlib import Path
import sys
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "assets/sprites/bosses"
OUT.mkdir(parents=True, exist_ok=True)

INK = "#100e13"
WHITE = "#f1dfb3"
GOLD = "#f5c65a"
BRONZE = "#96602d"
IRON = "#75838b"
IRON_LIT = "#b0c0ba"
RED = "#d64d3a"
RED_LIT = "#f18a57"
RED_HI = "#eb6650"
BLUE = "#6cc3ce"
VIOLET = "#9e6bc4"
VIOLET_LIT = "#b997de"
VIOLET_DARK = "#4b406e"
WOOD = "#704734"
WOOD_LIT = "#ad7142"
PAPER = "#dbc694"
BONE_DARK = "#b0a898"
COAL = "#3f3b52"
COAL_LIT = "#5a5470"
HOOD = "#342d4b"
HOOD_LIT = "#5a4f7a"
ROYAL_LIT = "#715e9d"
GOLD_DARK = "#976226"
GOLD_DEEP = "#5c3d22"


def tone(color: str, mul: float) -> tuple[int, int, int]:
    rgb = tuple(bytes.fromhex(color.lstrip("#")))
    return tuple(max(0, min(255, round(c * mul))) for c in rgb)


# Eye sockets shared by every boss: (x0, y0, x1, y1) of the iris.
EYE_L = (10, 14, 12, 15)
EYE_R = (20, 14, 22, 15)


def boss_base(d: ImageDraw.ImageDraw, skin: str, cloth: str, eye: str) -> None:
    dark_cloth = tone(cloth, .55)
    light_cloth = tone(cloth, 1.2)
    shadow_skin = tone(skin, .75)
    lit_skin = tone(skin, 1.25)
    dark_skin = tone(skin, .55)
    # Shoulders reach both edges and sit higher than a goblin's.
    d.polygon([(0, 31), (0, 25), (5, 22), (11, 21), (21, 21), (27, 22), (31, 25), (31, 31)], fill=INK)
    d.polygon([(1, 31), (1, 26), (6, 23), (26, 23), (30, 26), (30, 31)], fill=dark_cloth)
    d.polygon([(3, 31), (5, 25), (12, 23), (20, 23), (27, 25), (28, 31)], fill=cloth)
    d.line((2, 29, 6, 25, 11, 24), fill=light_cloth)
    # Long ears, tips up and out to the canvas edge.
    d.polygon([(0, 9), (8, 12), (8, 20), (3, 18), (0, 12)], fill=INK)
    d.polygon([(1, 11), (7, 13), (7, 18), (3, 17), (1, 13)], fill=shadow_skin)
    d.line((2, 12, 6, 14), fill=lit_skin)
    d.polygon([(31, 9), (24, 12), (24, 20), (29, 18), (31, 12)], fill=INK)
    d.polygon([(30, 11), (25, 13), (25, 18), (29, 17), (30, 13)], fill=shadow_skin)
    d.line((26, 14, 29, 12), fill=lit_skin)
    # Wider face and heavier jaw; same 3/4 top-left light as the goblins.
    d.polygon([(8, 4), (13, 2), (20, 2), (25, 5), (27, 11), (27, 19), (24, 25),
               (19, 29), (13, 29), (8, 25), (5, 19), (5, 11)], fill=INK)
    d.polygon([(9, 5), (13, 3), (20, 3), (24, 6), (26, 11), (26, 19), (23, 24),
               (19, 27), (13, 27), (9, 24), (6, 19), (6, 11)], fill=skin)
    d.polygon([(20, 4), (24, 6), (26, 11), (26, 19), (23, 24), (19, 27), (18, 22), (22, 16)], fill=shadow_skin)
    d.line((7, 11, 9, 7, 13, 4, 17, 4), fill=lit_skin)
    d.line((7, 13, 7, 19, 9, 22), fill=lit_skin)
    # Goblin-sized eyes under a heavy INK V brow that cuts their inner corner.
    d.rectangle((9, 13, 13, 16), fill=INK)
    d.rectangle((19, 13, 23, 16), fill=INK)
    d.rectangle(EYE_L, fill=eye)
    d.rectangle(EYE_R, fill=eye)
    d.point((10, 14), fill=WHITE)
    d.point((20, 14), fill=WHITE)
    d.line((7, 11, 14, 14), fill=INK, width=2)
    d.line((18, 14, 25, 11), fill=INK, width=2)
    d.polygon([(15, 16), (17, 16), (19, 20), (14, 20)], fill=dark_skin)
    d.line((15, 17, 16, 17), fill=lit_skin)
    # Wide grin with two lower tusks.
    d.rectangle((10, 22, 22, 25), fill=INK)
    d.line((11, 22, 21, 22), fill=WHITE)
    for x in (13, 16, 19):
        d.point((x, 22), fill=INK)
    d.rectangle((11, 21, 12, 24), fill=WHITE)
    d.rectangle((20, 21, 21, 24), fill=WHITE)
    d.point((12, 21), fill=INK)
    d.point((20, 21), fill=INK)


def mocoso(d):
    """1 · Jefe Mocoso: a big baby goblin with a copper pot for a helmet and a snot bubble."""
    boss_base(d, "#a1c958", "#5c4634", GOLD)
    d.polygon([(5, 9), (7, 3), (10, 1), (22, 1), (25, 3), (27, 9)], fill=INK)
    d.polygon([(7, 8), (8, 4), (11, 2), (21, 2), (24, 4), (25, 8)], fill=BRONZE)
    d.line((9, 4, 11, 3, 18, 3), fill=GOLD)
    d.rectangle((4, 8, 28, 10), fill=INK)
    d.line((5, 9, 27, 9), fill=WOOD_LIT)
    d.point((7, 9), fill=GOLD)
    d.rectangle((19, 4, 21, 5), fill=WOOD)
    d.point((20, 5), fill=INK)
    d.rectangle((14, 0, 17, 1), fill=INK)
    d.line((15, 1, 16, 1), fill=BRONZE)
    d.ellipse((18, 15, 24, 21), fill=INK)
    d.ellipse((19, 16, 23, 20), fill=BLUE)
    d.point((20, 17), fill=WHITE)
    d.point((21, 17), fill=WHITE)
    d.line((17, 20, 17, 21), fill=BLUE)
    d.rectangle((20, 21, 21, 24), fill=INK)   # one tusk missing
    d.point((21, 24), fill=WHITE)


def tesorero(d):
    """2 · Tesorero: top hat, round gold monocle, gold tooth, chain of office."""
    boss_base(d, "#a4b35b", "#463959", RED)
    d.rectangle((9, 0, 23, 8), fill=INK)
    d.rectangle((10, 1, 22, 7), fill=COAL)
    d.line((11, 1, 11, 4), fill=COAL_LIT)
    d.rectangle((10, 5, 22, 6), fill=GOLD)
    d.rectangle((15, 4, 17, 7), fill=INK)
    d.point((16, 5), fill=GOLD)
    d.point((16, 6), fill=GOLD)
    d.rectangle((5, 8, 27, 10), fill=INK)
    d.line((6, 9, 26, 9), fill=COAL)
    d.ellipse((17, 11, 25, 18), outline=INK)
    d.ellipse((18, 12, 24, 17), outline=GOLD)
    d.point((19, 12), fill=WHITE)
    d.line((24, 17, 25, 20, 24, 23), fill=GOLD)
    d.point((15, 22), fill=GOLD)               # gold tooth
    d.line((6, 24, 10, 27, 13, 28), fill=GOLD)
    d.line((19, 28, 22, 27, 26, 24), fill=GOLD)
    d.ellipse((12, 25, 20, 31), fill=INK)
    d.ellipse((13, 26, 19, 31), fill=GOLD)
    d.rectangle((15, 27, 17, 29), fill=BRONZE)
    d.point((14, 27), fill=WHITE)


def chaman(d):
    """3 · Chamán: antlers, a skull worn on the brow, face paint, swamp lantern."""
    boss_base(d, "#6daa96", "#3e5a3a", BLUE)
    for m in (lambda x: x, lambda x: 31 - x):
        d.line((m(10), 5, m(6), 1), fill=INK, width=3)
        d.line((m(7), 4, m(3), 4), fill=INK, width=3)
        d.line((m(10), 5, m(6), 1), fill=WHITE)
        d.line((m(7), 4, m(3), 4), fill=WHITE)
        d.point((m(5), 0), fill=INK)
        d.point((m(6), 0), fill=WHITE)
    d.polygon([(8, 7), (11, 3), (21, 3), (24, 7), (22, 9), (10, 9)], fill=INK)
    d.polygon([(10, 7), (12, 4), (20, 4), (22, 7), (21, 8), (11, 8)], fill=WHITE)
    d.rectangle((13, 5, 14, 6), fill=INK)
    d.rectangle((18, 5, 19, 6), fill=INK)
    d.point((16, 7), fill=INK)
    d.line((9, 18, 12, 18), fill=WHITE)
    d.line((20, 18, 23, 18), fill=WHITE)
    for x in (8, 11, 14, 17, 20, 23):
        d.point((x, 27), fill=WHITE)
    d.point((16, 28), fill=BLUE)
    d.line((28, 31, 28, 9), fill=INK, width=3)
    d.line((28, 31, 28, 10), fill=WOOD)
    d.line((27, 9, 31, 9), fill=INK)
    d.rectangle((25, 12, 31, 19), fill=INK)
    d.rectangle((26, 13, 30, 18), fill=BLUE)
    d.rectangle((27, 14, 29, 17), fill=WHITE)
    d.point((28, 15), fill=BLUE)
    d.line((26, 11, 30, 11), fill=INK)
    d.line((28, 10, 28, 11), fill=INK)


def envenenador(d):
    """4 · Envenenador: deep hood, bone plague mask with violet lenses, vials."""
    boss_base(d, "#90a894", HOOD, VIOLET)
    d.polygon([(3, 20), (4, 8), (10, 2), (22, 2), (28, 8), (29, 20), (25, 19), (25, 10),
               (21, 6), (11, 6), (7, 10), (7, 20)], fill=INK)
    d.polygon([(5, 18), (6, 8), (11, 3), (21, 3), (27, 8), (27, 18), (26, 17), (25, 9),
               (21, 5), (11, 5), (7, 9), (6, 18)], fill=HOOD)
    d.line((7, 8, 11, 4, 18, 4), fill=HOOD_LIT)
    d.polygon([(7, 10), (25, 10), (26, 17), (22, 21), (10, 21), (6, 17)], fill=INK)
    d.polygon([(8, 11), (24, 11), (25, 16), (21, 20), (11, 20), (7, 16)], fill=PAPER)
    d.polygon([(20, 11), (24, 11), (25, 16), (21, 20), (17, 20)], fill=BONE_DARK)
    d.line((8, 11, 15, 11), fill=WHITE)
    for x0 in (8, 18):
        d.ellipse((x0, 11, x0 + 6, 17), fill=INK)
        d.ellipse((x0 + 1, 12, x0 + 5, 16), fill=VIOLET)
        d.rectangle((x0 + 2, 13, x0 + 3, 14), fill=VIOLET_LIT)
        d.point((x0 + 2, 13), fill=WHITE)
    d.polygon([(12, 18), (20, 17), (29, 28), (26, 29), (14, 22)], fill=INK)
    d.polygon([(13, 19), (19, 18), (27, 27), (15, 21)], fill=PAPER)
    d.line((14, 19, 19, 19, 25, 25), fill=WHITE)
    d.line((15, 21, 26, 28), fill=BONE_DARK)
    d.line((13, 20, 15, 21), fill=BONE_DARK)
    d.point((27, 30), fill=VIOLET)
    d.point((27, 31), fill=VIOLET_LIT)
    d.line((3, 24, 16, 31), fill=INK, width=2)
    for x, y in ((6, 25), (10, 27)):
        d.rectangle((x, y - 2, x + 2, y + 1), fill=INK)
        d.rectangle((x + 1, y - 1, x + 1, y), fill=VIOLET_LIT)


def senor_guerra(d):
    """5 · Señor de la guerra: red mohawk, eye patch, scar, spiked pauldrons, war banner."""
    boss_base(d, "#7b9a3e", "#5b3740", GOLD)
    d.line((27, 31, 27, 0), fill=INK, width=3)
    d.line((27, 31, 27, 1), fill=WOOD)
    d.polygon([(28, 1), (31, 1), (31, 10), (30, 8), (28, 10)], fill=RED)
    d.line((28, 1, 31, 1), fill=RED_LIT)
    d.point((29, 4), fill=INK)
    d.point((30, 4), fill=INK)
    d.polygon([(11, 5), (12, 0), (14, 3), (16, 0), (18, 3), (20, 0), (21, 5)], fill=INK)
    d.polygon([(12, 4), (13, 2), (14, 4), (16, 2), (18, 4), (20, 2), (20, 5), (12, 5)], fill=RED)
    d.point((13, 3), fill=RED_LIT)
    d.line((6, 10, 26, 8), fill=INK)
    d.rectangle((8, 12, 14, 17), fill=INK)     # eye patch over the left eye
    d.line((9, 13, 12, 13), fill=COAL)
    d.line((19, 11, 23, 19), fill=RED)         # scar over the open eye
    for x0 in (0, 22):
        d.polygon([(x0, 31), (x0, 24), (x0 + 4, 21), (x0 + 9, 23), (x0 + 9, 31)], fill=INK)
        d.polygon([(x0 + 1, 30), (x0 + 1, 25), (x0 + 4, 23), (x0 + 8, 24), (x0 + 8, 30)], fill=IRON)
        d.line((x0 + 2, 25, x0 + 4, 24, x0 + 7, 25), fill=IRON_LIT)
        d.point((x0 + 4, 27), fill=INK)
    d.polygon([(1, 23), (2, 18), (4, 22)], fill=INK)
    d.point((2, 20), fill=IRON_LIT)
    d.polygon([(28, 22), (30, 18), (31, 23)], fill=INK)
    d.point((30, 20), fill=IRON_LIT)


def rey(d):
    """6 · Rey Goblin: tall five-tip crown, ruby sceptre, ermine collar, red eyes."""
    boss_base(d, "#8aba48", VIOLET_DARK, RED)
    d.line((28, 31, 28, 6), fill=INK, width=3)
    d.line((28, 31, 28, 7), fill=GOLD)
    d.ellipse((25, 1, 31, 7), fill=INK)
    d.ellipse((26, 2, 30, 6), fill=RED)
    d.point((27, 3), fill=WHITE)
    d.polygon([(6, 10), (6, 4), (9, 7), (11, 2), (14, 6), (16, 0), (18, 6), (21, 2),
               (23, 7), (26, 4), (26, 10)], fill=INK)
    d.polygon([(7, 9), (7, 6), (9, 8), (11, 4), (14, 8), (16, 2), (18, 8), (21, 4),
               (23, 8), (25, 6), (25, 9)], fill=GOLD)
    d.rectangle((7, 8, 25, 9), fill=BRONZE)
    d.line((7, 8, 25, 8), fill=GOLD)
    d.rectangle((15, 6, 17, 9), fill=RED)
    d.point((15, 6), fill=WHITE)
    d.rectangle((10, 8, 11, 9), fill=BLUE)
    d.rectangle((21, 8, 22, 9), fill=BLUE)
    d.point((16, 2), fill=WHITE)
    d.polygon([(0, 31), (1, 26), (8, 23), (24, 23), (31, 26), (31, 31), (26, 28), (6, 28)], fill=INK)
    d.polygon([(1, 30), (2, 27), (8, 24), (24, 24), (30, 27), (30, 29), (25, 27), (7, 27)], fill=WHITE)
    for x, y in ((5, 27), (11, 25), (16, 25), (21, 25), (27, 27)):
        d.point((x, y), fill=INK)
    d.rectangle((7, 28, 25, 31), fill=VIOLET_DARK)
    d.line((8, 29, 13, 29), fill=ROYAL_LIT)
    d.rectangle((15, 28, 17, 30), fill=GOLD)
    d.point((16, 29), fill=RED)


def tic_mocoso(d):        # the snot bubble swells
    d.ellipse((17, 14, 25, 22), fill=INK)
    d.ellipse((18, 15, 24, 21), fill=BLUE)
    d.point((19, 16), fill=WHITE)
    d.point((20, 16), fill=WHITE)


def tic_tesorero(d):      # the monocle glints on the other side
    d.point((19, 12), fill=GOLD)
    d.point((23, 16), fill=WHITE)


def tic_chaman(d):        # the lantern flares
    d.rectangle((26, 13, 30, 18), fill=WHITE)
    d.point((28, 15), fill=BLUE)


def tic_envenenador(d):   # the drop falls off the beak
    d.point((27, 30), fill=(0, 0, 0, 0))
    d.point((27, 31), fill=VIOLET)


def tic_guerra(d):        # the banner flaps
    d.polygon([(28, 1), (31, 2), (31, 10), (30, 9), (28, 10)], fill=RED)
    d.point((31, 1), fill=(0, 0, 0, 0))
    d.line((28, 1, 30, 1), fill=RED_LIT)


def tic_rey(d):           # the crown gems catch the light
    d.point((10, 8), fill=WHITE)
    d.point((21, 8), fill=WHITE)
    d.point((27, 3), fill=RED)
    d.point((29, 5), fill=WHITE)


# (draw, eye colour, irises that squint, tic): the tic is a one-frame personality beat.
BOSSES = [
    (mocoso, GOLD, (EYE_L, EYE_R), tic_mocoso),
    (tesorero, RED, (EYE_L, EYE_R), tic_tesorero),
    (chaman, BLUE, (EYE_L, EYE_R), tic_chaman),
    (envenenador, VIOLET, (), tic_envenenador),        # lenses dim instead
    (senor_guerra, GOLD, (EYE_R,), tic_guerra),        # one eye under the patch
    (rey, RED, (EYE_L, EYE_R), tic_rey),
]


def idle_frames(still: Image.Image, eye: str, eyes, tic) -> list[Image.Image]:
    # Six frames like the goblins: rest, rest, one-pixel breath, rest, squint, tic.
    breath = Image.new("RGBA", (32, 32))
    breath.alpha_composite(still, (0, -1))
    squint = still.copy()
    d = ImageDraw.Draw(squint)
    for x0, y0, x1, y1 in eyes:
        d.rectangle((x0, y0, x1, y1), fill=INK)
        d.line((x0, y1, x1, y1), fill=eye)
    if not eyes:                                        # Envenenador: lenses dim
        for x0 in (9, 19):
            d.ellipse((x0, 12, x0 + 4, 16), fill=VIOLET_DARK)
    beat = still.copy()
    tic(ImageDraw.Draw(beat))
    return [still, still.copy(), breath, still.copy(), squint, beat]


def blocked(d):
    """The King's portcullis: a cell shut for a few moves."""
    d.rectangle((0, 0, 31, 6), fill=INK)
    d.rectangle((1, 1, 30, 5), fill=GOLD_DARK)
    d.line((1, 1, 30, 1), fill=GOLD)
    d.line((1, 5, 30, 5), fill=GOLD_DEEP)
    for x in (3, 9, 22, 28):
        d.rectangle((x - 1, 6, x + 1, 28), fill=INK)
    d.rectangle((14, 6, 17, 28), fill=INK)
    for y in (13, 21):
        d.rectangle((0, y - 1, 31, y + 1), fill=INK)
        d.line((1, y, 30, y), fill=IRON)
    for x in (3, 9, 22, 28):
        d.line((x, 6, x, 27), fill=IRON_LIT)
        d.polygon([(x - 1, 28), (x + 1, 28), (x, 31)], fill=INK)
        d.point((x, 28), fill=IRON_LIT)
        d.point((x, 29), fill=IRON)
        d.point((x, 13), fill=WHITE)
        d.point((x, 21), fill=WHITE)
    d.line((15, 6, 15, 27), fill=IRON_LIT)
    d.line((16, 6, 16, 27), fill=IRON)
    d.polygon([(14, 28), (17, 28), (16, 31), (15, 31)], fill=INK)
    d.point((15, 28), fill=IRON_LIT)
    d.point((16, 28), fill=IRON)
    d.polygon([(11, 6), (11, 1), (13, 3), (15, 0), (16, 0), (18, 3), (20, 1), (20, 6)], fill=INK)
    d.polygon([(12, 5), (12, 3), (13, 4), (15, 1), (16, 1), (18, 4), (19, 3), (19, 5)], fill=GOLD)
    d.point((15, 4), fill=RED_HI)
    d.point((16, 4), fill=RED_HI)


def save_sheet(frames: list[Image.Image], path: Path) -> None:
    sheet = Image.new("RGBA", (32 * len(frames), 32))
    for i, frame in enumerate(frames):
        sheet.alpha_composite(frame, (i * 32, 0))
    sheet.save(path, optimize=True)


for n, (draw, eye, eyes, tic) in enumerate(BOSSES, 1):
    still = Image.new("RGBA", (32, 32))
    draw(ImageDraw.Draw(still))
    still.save(OUT / f"boss_{n}.png", optimize=True)
    save_sheet(idle_frames(still, eye, eyes, tic), OUT / f"boss_{n}_idle.png")

cell = Image.new("RGBA", (32, 32))
blocked(ImageDraw.Draw(cell))
cell.save(OUT / "blocked.png", optimize=True)
print("Drew 6 bosses with six-frame idle sheets and the blocked-cell portcullis.")
