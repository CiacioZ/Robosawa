#!/usr/bin/env python3
"""Bozza in pixel art dei minigiochi di combattimento di Robosawa.

Scrive le immagini in assets/art/combat/ e la sezione "combat" di assets/art/art.json
(le altre sezioni restano com'erano). Come per stanze e personale, le immagini si possono
ridisegnare a mano rispettando misure e ordine (vedi assets/art/README.md).

Uso:  python3 tools/art/combat_draft.py [cartella_del_progetto]
"""
import json, math, os, sys
from PIL import Image, ImageDraw

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..")
OUT = os.path.join(ROOT, "assets", "art")
CLEAR = (0, 0, 0, 0)

def rgb(h, a=255):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)

def mix(c, f):
    if f < 0:
        return tuple(round(v * (1 + f)) for v in c[:3]) + (c[3],)
    return tuple(round(v + (255 - v) * f) for v in c[:3]) + (c[3],)

INK = rgb("#0b1620")

def ascii_sprite(rows, palette, size=None):
    w = max(len(r) for r in rows)
    h = len(rows)
    W, H = size or (w, h)
    im = Image.new("RGBA", (W, H), CLEAR)
    ox, oy = (W - w) // 2, (H - h) // 2
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch in palette:
                im.putpixel((ox + x, oy + y), palette[ch])
    return im

def strip(images):
    w, h = images[0].size
    out = Image.new("RGBA", (w * len(images), h), CLEAR)
    for i, im in enumerate(images):
        out.alpha_composite(im, (i * w, 0))
    return out

def grid(rows_of_images):
    w, h = rows_of_images[0][0].size
    cols = max(len(r) for r in rows_of_images)
    out = Image.new("RGBA", (w * cols, h * len(rows_of_images)), CLEAR)
    for j, row in enumerate(rows_of_images):
        for i, im in enumerate(row):
            out.alpha_composite(im, (i * w, j * h))
    return out

def outlined(im, color=INK):
    w, h = im.size
    a = im.split()[3].load()
    out = Image.new("RGBA", (w, h), CLEAR)
    for y in range(h):
        for x in range(w):
            if a[x, y] == 0 and any(0 <= x + dx < w and 0 <= y + dy < h and a[x + dx, y + dy] > 0
                                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                out.putpixel((x, y), color)
    out.alpha_composite(im)
    return out

# --- Sortita: navicelle ------------------------------------------------------
NAV_ROWS = [
    ".......o.......",
    "......oWo......",
    "......oWo......",
    ".....oWCWo.....",
    ".....oWCWo.....",
    "....oWWWWWo....",
    "...oAWWWWWAo...",
    "..oAAWWWWWAAo..",
    ".oAAAWWWWWAAAo.",
    "oAAAoWWWWWoAAAo",
    "oooo.oGWGo.oooo",
    ".....oGoGo.....",
]
FLAMES = [["......F.F......", "......f.f......"], ["......F.F......", "...............", ]]
NAV_ACCENTS = ["#d82e18", "#2a6fb0", "#ecaa11"]

def navicella(accent, frame, wreck=False):
    pal = {"o": INK, "W": rgb("#e8e4dc"), "C": rgb("#5ad1ff"), "A": rgb(accent), "G": rgb("#7d8a97"),
           "F": rgb("#ffd25a"), "f": rgb("#ff7a1f")}
    rows = NAV_ROWS + ([] if wreck else FLAMES[frame])
    if wreck:
        pal = {k: (mix(v, -0.55) if k != "o" else v) for k, v in pal.items()}
        pal["C"] = rgb("#3a4a5c")
        rows = [r.replace("C", "o") for r in rows]
    return ascii_sprite(rows, pal, (16, 16))

# --- Sortita: nemici (rivolti verso il basso, 2 fotogrammi) ---------------------
ENEMIES = {
    "invasori": (["....ooooooo....",
                  "..ooGGGGGGGoo..",
                  ".oGGRRRRRRRGGo.",
                  "oGGGGGGGGGGGGGo",
                  "oMMMMMMMMMMMMMo",
                  ".oL.L.L.L.L.Lo.",
                  "..ooooooooooo.."],
                 ["....ooooooo....",
                  "..ooGGGGGGGoo..",
                  ".oGGRRRRRRRGGo.",
                  "oGGGGGGGGGGGGGo",
                  "oMMMMMMMMMMMMMo",
                  ".o.L.L.L.L.L.o.",
                  "..ooooooooooo.."],
                 {"o": INK, "G": rgb("#9aa6b2"), "R": rgb("#e2574c"), "M": rgb("#4f5d6b"), "L": rgb("#ffe26b")}),
    "corazzati": (["..oo.......oo..",
                   ".oCCo.....oCCo.",
                   ".oCCCooooOCCCo.".replace("O", "o"),
                   "..oCCCCCCCCCo..",
                   ".oCCHHHHHHHCCo.",
                   "oCCHHEHHHEHHCCo",
                   "oCCHHHHHHHHHCCo",
                   ".oCCHHHHHHHCCo.",
                   "..oCoCCCCCoCo..",
                   "..oo.ooooo.oo.."],
                  [".oo.........oo.",
                   "oCCo.......oCCo",
                   ".oCCCooooOCCCo.".replace("O", "o"),
                   "..oCCCCCCCCCo..",
                   ".oCCHHHHHHHCCo.",
                   "oCCHHEHHHEHHCCo",
                   "oCCHHHHHHHHHCCo",
                   ".oCCHHHHHHHCCo.",
                   ".oCo.CCCCC.oCo.",
                   ".oo..ooooo..oo."],
                  {"o": INK, "C": rgb("#8a5a33"), "H": rgb("#c08a4a"), "E": rgb("#ff5a3c")}),
    "veloci": (["o.............o",
                "oo...........oo",
                ".oVo.......oVo.",
                ".oVVo.....oVVo.",
                "..oVVoooooVVo..",
                "..oVVVVVVVVVo..",
                "...oVVEEEVVo...",
                "....oVVVVVo....",
                ".....oVVVo.....",
                "......oTo......",
                ".......T......."],
               ["o.............o",
                "oo...........oo",
                ".oVo.......oVo.",
                ".oVVo.....oVVo.",
                "..oVVoooooVVo..",
                "..oVVVVVVVVVo..",
                "...oVVeeeVVo...",
                "....oVVVVVo....",
                ".....oVVVo.....",
                "......oTo......",
                "..............."],
               {"o": INK, "V": rgb("#2aa198"), "E": rgb("#eaff7a"), "e": rgb("#9ad14a"), "T": rgb("#8fe3ff")}),
    "rigeneranti": (["....ooooooo....",
                     "..ooBBBBBBBoo..",
                     ".oBBbBBBBBbBBo.",
                     "oBBBBEBBBEBBBBo",
                     "oBBBBBBBBBBBBBo",
                     ".oBBBBBBBBBBBo.",
                     "..oBoBoBoBoBo..",
                     "..oBo.oBo.oBo..",
                     "...o...o...o..."],
                    ["....ooooooo....",
                     "..ooBBBBBBBoo..",
                     ".oBBbBBBBBbBBo.",
                     "oBBBBEBBBEBBBBo",
                     "oBBBBBBBBBBBBBo",
                     ".oBBBBBBBBBBBo.",
                     ".oBo.oBoBo.oBo.",
                     ".oBo..oBo..oBo.",
                     "..o....o....o.."],
                    {"o": INK, "B": rgb("#6fbf4a"), "b": rgb("#b8ef8a"), "E": rgb("#ff5a3c")}),
    "divoratori": (["...ooooooooo...",
                    ".ooPPPPPPPPPoo.",
                    "oPPPEPPPPPEPPPo",
                    "oPPPPPPPPPPPPPo",
                    "oPoWoWoWoWoWoPo",
                    "oPo.........oPo",
                    "oPoWoWoWoWoWoPo",
                    ".oPPPPPPPPPPPo.",
                    "...ooooooooo..."],
                   ["...ooooooooo...",
                    ".ooPPPPPPPPPoo.",
                    "oPPPEPPPPPEPPPo",
                    "oPPPPPPPPPPPPPo",
                    "oPoWoWoWoWoWoPo",
                    "oPoWoWoWoWoWoPo",
                    ".oPPPPPPPPPPPo.",
                    "...ooooooooo...",
                    "..............."],
                   {"o": INK, "P": rgb("#5a2a7a"), "E": rgb("#ffe26b"), "W": rgb("#f7ecd9")}),
    "spettri": (["....ooooooo....",
                 "..ooSSSSSSSoo..",
                 ".oSSSSSSSSSSSo.",
                 "oSSSoSSSSSoSSSo",
                 "oSSSoSSSSSoSSSo",
                 "oSSSSSSSSSSSSSo",
                 "oSSSSSSSSSSSSSo",
                 "oSoSSSoSSSoSSSo",
                 "o.o.oo.o.oo.o.o"],
                ["....ooooooo....",
                 "..ooSSSSSSSoo..",
                 ".oSSSSSSSSSSSo.",
                 "oSSSoSSSSSoSSSo",
                 "oSSSoSSSSSoSSSo",
                 "oSSSSSSSSSSSSSo",
                 "oSSSSSSSSSSSSSo",
                 "oSSoSSSoSSSoSSo",
                 ".oo.o.oo.o.oo.."],
                {"o": rgb("#2a3b55"), "S": rgb("#c8e4ff", 200)}),
    "sciame": (["...............",
                "..o.........o..",
                "...o.ooooo.o...",
                "..oWoIIIIIoWo..",
                ".oWWoIEIEIoWWo.",
                "..oWoIIIIIoWo..",
                "....oIIIIIo....",
                ".....oIoIo.....",
                "......o.o......"],
               ["...............",
                "..o.........o..",
                "...o.ooooo.o...",
                "....oIIIIIo....",
                ".oWWIIEIEIIWWo.",
                "....oIIIIIo....",
                "....oIIIIIo....",
                ".....oIoIo.....",
                "......o.o......"],
               {"o": INK, "I": rgb("#a0782a"), "E": rgb("#ff5a3c"), "W": rgb("#d8f0ff", 180)}),
    "vampiri": (["o.............o",
                 "oo...ooooo...oo",
                 "oKo.oKKKKKo.oKo",
                 "oKKoKEKKKEKoKKo",
                 "oKKKKKKKKKKKKKo",
                 ".oKKoKKWKKoKKo.",
                 "..oo.oKKKo.oo..",
                 "......oKo......",
                 ".......o......."],
                [".......o.......",
                 "..o..ooooo..o..",
                 ".oKooKKKKKooKo.",
                 "oKKKKEKKKEKKKKo",
                 "oKKKKKKKKKKKKKo",
                 "oKKooKKWKKooKKo",
                 "oKo..oKKKo..oKo",
                 ".o....oKo....o.",
                 ".......o......."],
                {"o": INK, "K": rgb("#3a1f3f"), "E": rgb("#ff3c3c"), "W": rgb("#f7ecd9")}),
    "viaggiatori": ([".......o.......",
                     "......oXo......",
                     ".....oXYXo.....",
                     "....oXYYYXo....",
                     "...oXYYEYYXo...",
                     "..oXXYYYYYXXo..",
                     "...oXXYYYXXo...",
                     "....oXXYXXo....",
                     ".....oXXXo.....",
                     "......oXo......",
                     ".......o......."],
                    [".......o.......",
                     "......oYo......",
                     ".....oYXYo.....",
                     "....oYXXXYo....",
                     "...oYXXEXXYo...",
                     "..oYYXXXXXYYo..",
                     "...oYYXXXYYo...",
                     "....oYYXYYo....",
                     ".....oYYYo.....",
                     "......oYo......",
                     ".......o......."],
                    {"o": INK, "X": rgb("#8a3fd1"), "Y": rgb("#8fe3ff"), "E": rgb("#ffffff")}),
    "ferrofagi": (["o.....o.o.....o",
                   ".o...oFo....o..",
                   "..oFFFFFFFFFo..",
                   ".oFFFRFFFRFFFo.",
                   "oFFFFFFFFFFFFFo",
                   ".oFFFFFFFFFFFo.",
                   "..oFFFFFFFFFo..",
                   ".o...oFo....o..",
                   "o.....o.o.....o"],
                  [".o...o...o...o.",
                   "o....oFo.....o.",
                   "..oFFFFFFFFFo..",
                   ".oFFFRFFFRFFFo.",
                   "oFFFFFFFFFFFFFo",
                   ".oFFFFFFFFFFFo.",
                   "..oFFFFFFFFFo..",
                   "o....oFo.....o.",
                   ".o...o...o...o."],
                  {"o": INK, "F": rgb("#9aa6b2"), "R": rgb("#ff5a3c")}),
}
ENEMY_ORDER = list(ENEMIES.keys())

def enemy_sheet():
    rows = []
    for key in ENEMY_ORDER:
        f0, f1, pal = ENEMIES[key]
        rows.append([ascii_sprite(f0, pal, (16, 14)), ascii_sprite(f1, pal, (16, 14))])
    return grid(rows)

# --- Effetti -----------------------------------------------------------------

def disc(im, cx, cy, r, color):
    for y in range(im.size[1]):
        for x in range(im.size[0]):
            if (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 <= r * r:
                im.putpixel((x, y), color)

def explosion_frames(size, frames=6):
    out = []
    c = size / 2
    for f in range(frames):
        im = Image.new("RGBA", (size, size), CLEAR)
        k = f / (frames - 1)
        if f <= 3:
            r = c * (0.3 + 0.7 * (f / 3))
            disc(im, c, c, r, rgb("#c0392b"))
            disc(im, c, c, r * 0.78, rgb("#ff7a1f"))
            disc(im, c, c, r * 0.5, rgb("#ffd25a"))
            if f < 2:
                disc(im, c, c, r * 0.25, rgb("#fff3c4"))
        else:
            # fumo che si disperde
            for i in range(6):
                a = i * math.tau / 6 + f
                d = c * (0.45 + 0.25 * (f - 3))
                disc(im, c + math.cos(a) * d, c + math.sin(a) * d, c * (0.32 - 0.08 * (f - 4)),
                     rgb("#5a5f66", 220 if f == 4 else 140))
        out.append(im)
    return out

def shield_frames():
    out = []
    for f in range(2):
        im = Image.new("RGBA", (24, 24), CLEAR)
        for y in range(24):
            for x in range(24):
                d = math.hypot(x + 0.5 - 12, y + 0.5 - 12)
                if 9.5 <= d <= 11:
                    a = math.atan2(y - 12, x - 12)
                    bright = (math.sin(a * 3 + f * math.pi) + 1) / 2
                    im.putpixel((x, y), rgb("#8fe3ff", int(130 + 110 * bright)))
                elif d < 9.5:
                    im.putpixel((x, y), rgb("#5ad1ff", 40))
        im.putpixel((7 + f, 6), rgb("#ffffff")); im.putpixel((8 + f, 6), rgb("#ffffff"))
        out.append(im)
    return out

def shots():
    """Colpi 8x8: 0 laser delle navicelle, 1 plasma nemico, 2 missile, 3 colpo fantasma (sfasato)."""
    laser = ascii_sprite(["W", "Y", "Y", "Y", "y"], {"W": rgb("#ffffff"), "Y": rgb("#ffe26b"), "y": rgb("#ff9a2a")}, (8, 8))
    plasma = ascii_sprite([".rr.", "rRRr", "rRRr", ".rr."], {"r": rgb("#ff3c3c", 200), "R": rgb("#ffd0c4")}, (8, 8))
    missile = ascii_sprite([".W.", "oGo", "oGo", "oGo", "oAo", ".F.", ".f."],
                           {"W": rgb("#ffffff"), "o": INK, "G": rgb("#aab6c2"), "A": rgb("#d82e18"),
                            "F": rgb("#ffd25a"), "f": rgb("#ff7a1f")}, (8, 8))
    ghost = ascii_sprite([".pp.", "pPPp", "pPPp", ".pp."], {"p": rgb("#c8a0ff", 120), "P": rgb("#f0e0ff", 160)}, (8, 8))
    return strip([laser, plasma, missile, ghost])

def crosshair():
    out = []
    for ready in (True, False):
        c = rgb("#ffe26b") if ready else rgb("#7d8a97")
        im = Image.new("RGBA", (15, 15), CLEAR)
        for y in range(15):
            for x in range(15):
                d = math.hypot(x - 7, y - 7)
                if 5.5 <= d <= 6.6 and not (abs(x - 7) <= 1 or abs(y - 7) <= 1):
                    im.putpixel((x, y), c)
        for i in range(0, 4):
            im.putpixel((7, i), c); im.putpixel((7, 14 - i), c); im.putpixel((i, 7), c); im.putpixel((14 - i, 7), c)
        im.putpixel((7, 7), c)
        out.append(outlined(im))
    return strip(out)

def moon():
    im = Image.new("RGBA", (24, 24), CLEAR)
    disc(im, 12, 12, 10, rgb("#c9c2b0"))
    for (x, y, r) in ((8, 9, 2.2), (15, 14, 3), (11, 16, 1.6), (16, 7, 1.4)):
        disc(im, x, y, r, rgb("#a8a090"))
    for y in range(24):
        for x in range(24):
            if im.getpixel((x, y))[3] and (x - 16) ** 2 + (y - 8) ** 2 > 150:
                im.putpixel((x, y), mix(im.getpixel((x, y)), -0.35))
    return outlined(im)

def main():
    os.makedirs(os.path.join(OUT, "combat"), exist_ok=True)
    nav_rows = []
    for accent in NAV_ACCENTS:
        nav_rows.append([navicella(accent, 0), navicella(accent, 1), navicella(accent, 0, wreck=True)])
    grid(nav_rows).save(os.path.join(OUT, "combat", "navicelle.png"))
    enemy_sheet().save(os.path.join(OUT, "combat", "nemici.png"))
    strip(explosion_frames(16)).save(os.path.join(OUT, "combat", "esplosione.png"))
    strip(explosion_frames(32)).save(os.path.join(OUT, "combat", "sbarramento.png"))
    strip(shield_frames()).save(os.path.join(OUT, "combat", "scudo.png"))
    shots().save(os.path.join(OUT, "combat", "colpi.png"))
    crosshair().save(os.path.join(OUT, "combat", "mirino.png"))
    moon().save(os.path.join(OUT, "combat", "luna.png"))
    combat = {
        "sortie": {
            "pixel_height": 150,
            "navicelle": {"image": "combat/navicelle.png", "size": [16, 16], "frames": 2,
                          "note": "righe: un colore per navicella; colonne: 2 fotogrammi di volo, poi il relitto"},
            "nemici": {"image": "combat/nemici.png", "size": [16, 14], "frames": 2, "rows": ENEMY_ORDER},
            "esplosione": {"image": "combat/esplosione.png", "size": [16, 16], "frames": 6},
            "sbarramento": {"image": "combat/sbarramento.png", "size": [32, 32], "frames": 6},
            "scudo": {"image": "combat/scudo.png", "size": [24, 24], "frames": 2},
            "colpi": {"image": "combat/colpi.png", "size": [8, 8], "names": ["laser", "plasma", "missile", "fantasma"]},
            "mirino": {"image": "combat/mirino.png", "size": [15, 15], "names": ["pronto", "ricarica"]},
            "luna": {"image": "combat/luna.png", "size": [24, 24]},
        }
    }
    combat.update(boss_main())
    combat.update(docking_main())
    path = os.path.join(OUT, "art.json")
    spec = json.load(open(path)) if os.path.exists(path) else {"version": 1}
    spec.setdefault("combat", {}).update(combat)
    with open(path, "w") as fh:
        json.dump(spec, fh, indent=1, ensure_ascii=False)
    print("Immagini dei combattimenti salvate in", os.path.abspath(os.path.join(OUT, "combat")))



# === Scontro col Boss ==========================================================

def poly(d, pts, fill):
    d.polygon([(round(x), round(y)) for x, y in pts], fill=fill, outline=INK)

def boxo(d, x, y, w, h, fill):
    d.rectangle([x, y, x + w - 1, y + h - 1], fill=fill, outline=INK)

def seg(d, pivot, angle, length, width, fill, tip=None, tip_len=0, tip_w=0):
    """Segmento ruotato attorno a pivot (angle in gradi: 0 = verso il basso, −90 = in avanti)."""
    a = math.radians(angle)
    dx, dy = -math.sin(a), math.cos(a)        # direzione lungo il braccio
    nx, ny = dy, -dx
    px_, py_ = pivot
    def quad(l0, l1, w):
        return [(px_ + dx * l0 + nx * w / 2, py_ + dy * l0 + ny * w / 2), (px_ + dx * l1 + nx * w / 2, py_ + dy * l1 + ny * w / 2),
                (px_ + dx * l1 - nx * w / 2, py_ + dy * l1 - ny * w / 2), (px_ + dx * l0 - nx * w / 2, py_ + dy * l0 - ny * w / 2)]
    poly(d, quad(0, length, width), fill)
    if tip:
        poly(d, quad(length - tip_len, length + 1, tip_w), tip)
    return (px_ + dx * (length + 1), py_ + dy * (length + 1))

ROBOT_POSES = ["idle", "idle_b", "maglio_carica", "maglio", "raggio_carica", "raggio", "scudo", "evasione",
               "colpito", "finale"]
ROBOT_SIZE = (48, 60)

def robot_frame(pose, pal):
    W, H = ROBOT_SIZE
    im = Image.new("RGBA", (W, H), CLEAR)
    d = ImageDraw.Draw(im)
    body, plate, dark, horn, core, eye = pal["body"], pal["plate"], pal["dark"], pal["horn"], pal["core"], pal["eye"]
    lean, drop, back_a, front_a, glow, front_leg = 0, 0, 10, -8, 0, 0
    if pose == "idle_b":
        drop = 1
    elif pose == "maglio_carica":
        lean, back_a, front_a = -1, -30, 45
    elif pose == "maglio":
        lean, back_a, front_a = 3, 35, -92
    elif pose == "raggio_carica":
        back_a, front_a, glow = 30, -30, 1
    elif pose == "raggio":
        lean, back_a, front_a, glow = -1, 40, -40, 2
    elif pose == "scudo":
        back_a, front_a = -60, -125
    elif pose == "evasione":
        lean, drop, back_a, front_a, front_leg = -4, 3, 40, 30, -3
    elif pose == "colpito":
        lean, back_a, front_a = -3, 140, 120
    elif pose == "finale":
        back_a, front_a, glow = 150, -150, 2
    L, D = lean, drop
    # gamba dietro, braccio dietro
    boxo(d, 18, 38 + D // 2, 7, 18 - D // 2, dark)
    boxo(d, 16, 55, 10, 4, plate)
    seg(d, (14 + L, 18 + D), back_a, 16, 6, dark, plate, 6, 7)
    boxo(d, 10 + L, 14 + D, 8, 7, plate)
    # gamba davanti
    boxo(d, 25 + front_leg, 38 + D // 2, 7, 18 - D // 2, body)
    boxo(d, 24 + front_leg, 45 + D // 2, 9, 3, plate)
    boxo(d, 24 + front_leg, 55, 11, 4, plate)
    boxo(d, 17 + L, 34 + D, 16, 6, plate)
    # busto
    poly(d, [(13 + L, 16 + D), (35 + L, 16 + D), (32 + L, 35 + D), (18 + L, 35 + D)], body)
    boxo(d, 19 + L, 19 + D, 11, 8, plate)
    boxo(d, 20 + L, 28 + D, 9, 3, horn)
    if glow == 0:
        boxo(d, 23 + L, 21 + D, 4, 4, core)
    else:
        r = 3 if glow == 1 else 5
        d.ellipse([25 + L - r, 23 + D - r, 25 + L + r, 23 + D + r], fill=rgb("#fff3c4"), outline=core)
    # testa: elmo, corna gialle, oblò rosso
    poly(d, [(14 + L, 1 + D), (21 + L, 8 + D), (23 + L, 10 + D)], horn)
    poly(d, [(36 + L, 1 + D), (29 + L, 8 + D), (28 + L, 10 + D)], horn)
    poly(d, [(19 + L, 14 + D), (19 + L, 6 + D), (25 + L, 3 + D), (31 + L, 6 + D), (31 + L, 14 + D), (25 + L, 16 + D)], body)
    boxo(d, 22 + L, 9 + D, 9, 5, plate)
    d.rectangle([23 + L, 9 + D, 29 + L, 9 + D], fill=eye)
    d.rectangle([24 + L, 4 + D, 25 + L, 5 + D], fill=core)
    # braccio davanti
    seg(d, (35 + L, 18 + D), front_a, 16, 6, body, plate, 6, 7)
    boxo(d, 31 + L, 14 + D, 9, 7, plate)
    if pose == "maglio":
        for (x, y) in ((L + 52, 17 + D), (L + 53, 19 + D), (L + 52, 21 + D)):
            if x < W:
                im.putpixel((min(x, W - 1), y), rgb("#ffe26b"))
    return im

ROBOT_PAL = {"body": rgb("#24476f"), "plate": rgb("#d8d2c4"), "dark": rgb("#1b3554"), "horn": rgb("#ecaa11"),
             "core": rgb("#d82e18"), "eye": rgb("#ffe26b")}
KUROGANE_PAL = {"body": rgb("#1c1c26"), "plate": rgb("#55555f"), "dark": rgb("#121218"), "horn": rgb("#c0392b"),
                "core": rgb("#ff3c3c"), "eye": rgb("#ff3c3c")}

BOSS_POSES = ["idle", "idle_b", "carica_carica", "carica", "raffica_carica", "raffica", "colpito", "sconfitto"]
BOSS_SIZE = (56, 60)
BOSS_PALETTES = {
    "invasori": ("#8a96a3", "#4f5d6b", "#c0c8d0", "#d82e18", "#ffe26b"),
    "corazzati": ("#8a5a33", "#5a3a1c", "#c08a4a", "#e07a1f", "#ff5a3c"),
    "veloci": ("#2aa198", "#1a6b65", "#7fd6c9", "#8fe3ff", "#eaff7a"),
    "rigeneranti": ("#5fa83a", "#3a6b22", "#a8e07a", "#e2574c", "#ff5a3c"),
    "divoratori": ("#5a2a7a", "#34174a", "#8a5aa8", "#ffe26b", "#ffe26b"),
    "spettri": ("#9ab8d8", "#5a7898", "#d8ecff", "#ffffff", "#2a3b55"),
    "sciame": ("#a0782a", "#6b4e1a", "#d8b060", "#3a2a10", "#ff5a3c"),
    "vampiri": ("#3a1f3f", "#1f0f22", "#6a3f6f", "#a0203a", "#ff3c3c"),
    "viaggiatori": ("#6a3fb0", "#3f2470", "#a888e0", "#8fe3ff", "#ffffff"),
    "ferrofagi": ("#8a96a3", "#4a525c", "#b8c2cc", "#c0392b", "#ff5a3c"),
}
BOSS_ROWS = list(BOSS_PALETTES.keys()) + ["robot_nero"]

def boss_frame(pose, colors):
    main, dark, light, accent, eye = (rgb(c) for c in colors)
    W, H = BOSS_SIZE
    im = Image.new("RGBA", (W, H), CLEAR)
    d = ImageDraw.Draw(im)
    sx, sy, jaw, arm_up, eyes = 0, 0, 0, False, eye
    if pose == "idle_b":
        sy = 1
    elif pose == "carica_carica":
        sx, arm_up = 3, True
    elif pose == "carica":
        sx = -6
    elif pose == "raffica_carica":
        jaw = 3
    elif pose == "raffica":
        jaw = 4
    elif pose == "colpito":
        sx, sy = 3, -1
    elif pose == "sconfitto":
        sy, eyes = 10, dark
    X, Y = sx, sy
    # coda e gamba dietro
    poly(d, [(40 + X, 40 + Y), (55, 50), (55, 54), (37 + X, 47 + Y)], dark)
    boxo(d, 33, 42 + max(Y, 0) // 2, 9, 14 - max(Y, 0) // 2, dark)
    poly(d, [(31, 55), (43, 55), (43, 59), (29, 59)], dark)
    # braccio dietro
    if arm_up:
        poly(d, [(30 + X, 22 + Y), (34 + X, 22 + Y), (30 + X, 6 + Y), (26 + X, 8 + Y)], dark)
    else:
        poly(d, [(30 + X, 22 + Y), (34 + X, 24 + Y), (26 + X, 38 + Y), (22 + X, 36 + Y)], dark)
    # busto con aculei
    for k in range(4):
        x0 = 28 + X + k * 4
        poly(d, [(x0, 18 + Y - k // 2), (x0 + 3, 9 + Y + k), (x0 + 6, 18 + Y)], accent)
    poly(d, [(16 + X, 18 + Y), (40 + X, 15 + Y), (45 + X, 42 + Y), (20 + X, 44 + Y)], main)
    poly(d, [(22 + X, 28 + Y), (36 + X, 26 + Y), (38 + X, 40 + Y), (24 + X, 42 + Y)], light)
    for k in range(3):
        d.line([(24 + X, 31 + Y + k * 4), (36 + X, 30 + Y + k * 4)], fill=main)
    # gamba davanti
    boxo(d, 22, 42 + max(Y, 0) // 2, 10, 14 - max(Y, 0) // 2, main)
    poly(d, [(17, 55), (32, 55), (32, 59), (15, 59)], main)
    for x in (16, 19):
        im.putpixel((x, 59), rgb("#f7ecd9"))
    # testa
    hx, hy = 0 + X, 0 + Y
    poly(d, [(12 + hx, 11 + hy), (10 + hx, 2 + hy), (16 + hx, 10 + hy)], accent)
    poly(d, [(18 + hx, 11 + hy), (21 + hx, 3 + hy), (22 + hx, 12 + hy)], accent)
    poly(d, [(5 + hx, 14 + hy), (20 + hx, 9 + hy), (25 + hx, 21 + hy), (8 + hx, 23 + hy)], main)
    d.rectangle([10 + hx, 14 + hy, 12 + hx, 15 + hy], fill=eyes)
    d.rectangle([16 + hx, 13 + hy, 18 + hx, 14 + hy], fill=eyes)
    poly(d, [(6 + hx, 21 + hy + jaw), (20 + hx, 21 + hy + jaw), (18 + hx, 26 + hy + jaw), (8 + hx, 26 + hy + jaw)], dark)
    for x in range(8, 19, 3):
        im.putpixel((x + hx, 21 + hy + jaw), rgb("#f7ecd9"))
    if jaw:
        d.rectangle([8 + hx, 22 + hy, 18 + hx, 20 + hy + jaw], fill=rgb("#ffe26b") if pose == "raffica" else rgb("#ff9a2a"))
        if pose == "raffica":
            for (x, y) in ((3, 22), (2, 24), (4, 25), (1, 23)):
                im.putpixel((x + hx if x + hx >= 0 else 0, y + hy), rgb("#fff3c4"))
    # braccio davanti con artigli
    if arm_up:
        claw = seg(d, (20 + X, 24 + Y), 160, 16, 7, main, light, 5, 8)
    elif pose == "carica":
        claw = seg(d, (20 + X, 24 + Y), -95, 18, 7, main, light, 5, 8)
    else:
        claw = seg(d, (20 + X, 24 + Y), 30, 14, 7, main, light, 5, 8)
    cx, cy = round(claw[0]), round(claw[1])
    for (dx, dy) in ((-1, 0), (-2, 1), (0, 1)):
        x, y = cx + dx, cy + dy
        if 0 <= x < W and 0 <= y < H:
            im.putpixel((x, y), rgb("#f7ecd9"))
    return im

ROBOT_TO_BOSS = {"idle": "idle", "idle_b": "idle_b", "carica_carica": "maglio_carica", "carica": "maglio",
                 "raffica_carica": "raggio_carica", "raffica": "raggio", "colpito": "colpito", "sconfitto": "colpito"}

def boss_sheet():
    rows = []
    for key in BOSS_ROWS:
        row = []
        for pose in BOSS_POSES:
            if key == "robot_nero":
                rf = robot_frame(ROBOT_TO_BOSS[pose], KUROGANE_PAL).transpose(Image.FLIP_LEFT_RIGHT)
                frame = Image.new("RGBA", BOSS_SIZE, CLEAR)
                frame.alpha_composite(rf, ((BOSS_SIZE[0] - ROBOT_SIZE[0]) // 2, 0))
                row.append(frame)
            else:
                row.append(boss_frame(pose, BOSS_PALETTES[key]))
        rows.append(row)
    return grid(rows)

def impact_frames():
    out = []
    for f in range(4):
        im = Image.new("RGBA", (16, 16), CLEAR)
        r = [3, 6, 7, 7][f]
        cols = [rgb("#ffffff"), rgb("#fff3c4"), rgb("#ffd25a"), rgb("#ff9a2a", 150)]
        for k in range(8):
            a = k * math.tau / 8 + (0.4 if k % 2 else 0)
            length = r if k % 2 == 0 else r * 0.6
            for s in range(int(length) + 1):
                x, y = round(8 + math.cos(a) * s), round(8 + math.sin(a) * s)
                if 0 <= x < 16 and 0 <= y < 16:
                    im.putpixel((x, y), cols[f] if s > (1 if f > 1 else -1) else cols[0])
        if f < 2:
            disc(im, 8, 8, 2 + f, rgb("#ffffff"))
        out.append(im)
    return out

def barrier_frames():
    out = []
    for f in range(2):
        im = Image.new("RGBA", (12, 44), CLEAR)
        for y in range(44):
            for x in range(12):
                edge = abs(x - 6)
                if edge <= 4 - abs(y - 22) // 12:
                    hexline = (y + f * 2 + (x // 3) * 2) % 6 == 0 or (x + (y // 6) * 3) % 6 == 0
                    im.putpixel((x, y), rgb("#8fe3ff", 220) if hexline else rgb("#5ad1ff", 70))
        out.append(im)
    return out

def boss_main():
    robot_sheet = strip([robot_frame(p, ROBOT_PAL) for p in ROBOT_POSES])
    robot_sheet.save(os.path.join(OUT, "combat", "robot.png"))
    boss_sheet().save(os.path.join(OUT, "combat", "boss.png"))
    strip(impact_frames()).save(os.path.join(OUT, "combat", "impatto.png"))
    strip(barrier_frames()).save(os.path.join(OUT, "combat", "barriera.png"))
    return {
        "boss": {
            "pixel_height": 100,
            "robot": {"image": "combat/robot.png", "size": list(ROBOT_SIZE), "anchor": [24, 59], "names": ROBOT_POSES},
            "boss": {"image": "combat/boss.png", "size": list(BOSS_SIZE), "anchor": [28, 59], "names": BOSS_POSES,
                     "rows": BOSS_ROWS},
            "impatto": {"image": "combat/impatto.png", "size": [16, 16], "frames": 4},
            "barriera": {"image": "combat/barriera.png", "size": [12, 44], "frames": 2},
        }
    }


# === Aggancio ===================================================================

def pilder_frames():
    out = []
    for f in range(2):
        rows = ["......oooooooo......",
                "....ooCCCCCCCCoo....",
                "..ooWWWWWWWWWWWWoo..",
                ".oRRRRRRRRRRRRRRRRo.",
                "oRRRRRRRRRRRRRRRRRRo",
                ".ooGGGooooooooGGGoo.",
                "...oFo........oFo...",
                "...." + ("F" if f == 0 else ".") + "..........." + ("F" if f == 0 else ".") + "....",
                ]
        out.append(ascii_sprite(rows, {"o": INK, "C": rgb("#5ad1ff"), "W": rgb("#e8e4dc"), "R": rgb("#d82e18"),
                                       "G": rgb("#4f5d6b"), "F": rgb("#ffd25a")}, (22, 10)))
    return out

def head_big():
    """La testa del Robot vista da davanti, grande, con l'aggancio del Pilder in cima."""
    W, H = 72, 46
    im = Image.new("RGBA", (W, H), CLEAR)
    d = ImageDraw.Draw(im)
    body, plate, horn, core, eye = ROBOT_PAL["body"], ROBOT_PAL["plate"], ROBOT_PAL["horn"], ROBOT_PAL["core"], ROBOT_PAL["eye"]
    poly(d, [(26, 18), (2, 2), (30, 24)], horn)
    poly(d, [(46, 18), (70, 2), (42, 24)], horn)
    poly(d, [(18, 45), (16, 16), (36, 8), (56, 16), (54, 45)], body)
    boxo(d, 24, 26, 25, 15, plate)
    d.rectangle([26, 27, 46, 29], fill=eye)
    boxo(d, 30, 34, 13, 4, rgb("#9aa6b2"))
    boxo(d, 33, 12, 7, 7, core)
    # aggancio in cima: due ganasce e la luce guida
    boxo(d, 26, 5, 6, 5, rgb("#9aa6b2")); boxo(d, 41, 5, 6, 5, rgb("#9aa6b2"))
    d.rectangle([32, 7, 40, 8], fill=rgb("#ffd25a"))
    return im

def cloud(seed):
    im = Image.new("RGBA", (32, 12), CLEAR)
    for k in range(5):
        x = 5 + k * 5 + (seed * 3 + k * 7) % 4
        r = 3 + (seed + k) % 3
        disc(im, x, 7, r, rgb("#ffffff", 235))
    for y in range(9, 12):
        for x in range(32):
            if im.getpixel((x, y))[3]:
                im.putpixel((x, y), rgb("#d8e4f0", 235))
    return im

def core_sprite():
    """Nucleo del Modulare: busto e testa del Robot senza braccia e gambe."""
    W, H = 48, 44
    im = Image.new("RGBA", (W, H), CLEAR)
    d = ImageDraw.Draw(im)
    body, plate, horn, core, eye = ROBOT_PAL["body"], ROBOT_PAL["plate"], ROBOT_PAL["horn"], ROBOT_PAL["core"], ROBOT_PAL["eye"]
    poly(d, [(15, 1), (21, 8), (23, 10)], horn)
    poly(d, [(33, 1), (27, 8), (25, 10)], horn)
    poly(d, [(18, 14), (18, 6), (24, 3), (30, 6), (30, 14), (24, 16)], body)
    boxo(d, 20, 9, 9, 5, plate)
    d.rectangle([21, 9, 27, 9], fill=eye)
    poly(d, [(12, 16), (36, 16), (32, 36), (16, 36)], body)
    boxo(d, 18, 19, 12, 8, plate)
    boxo(d, 22, 21, 4, 4, core)
    boxo(d, 18, 28, 12, 3, horn)
    boxo(d, 16, 35, 16, 6, plate)
    # attacchi magnetici: spalle e anche
    for (x, y) in ((8, 17), (36, 17), (16, 40), (28, 40)):
        boxo(d, x, y, 4, 4, rgb("#5ad1ff"))
    return im

def limb(kind, angle):
    W = 18
    im = Image.new("RGBA", (W, W), CLEAR)
    d = ImageDraw.Draw(im)
    if kind == "braccio":
        seg(d, (9, 9), angle, 7, 6, ROBOT_PAL["body"], ROBOT_PAL["plate"], 3, 7)
        seg(d, (9, 9), angle + 180, 3, 6, ROBOT_PAL["body"])
    else:
        seg(d, (9, 9), angle, 7, 7, ROBOT_PAL["body"], ROBOT_PAL["plate"], 3, 9)
        seg(d, (9, 9), angle + 180, 4, 7, ROBOT_PAL["body"])
    return im

def launcher():
    rows = ["..........oooo........",
            ".........oGGGGo.......",
            "........oGGGGGGo......",
            ".......oGGGGGGo.......",
            "......oGGGGGGo........",
            "....ooGGGGGGo.........",
            "...oYYoGGGGo..........",
            "..oYYYYooooo..........",
            ".oYYYYYYYYYYYo........",
            "oKKKKKKKKKKKKKo.......",
            "oKoKoKoKoKoKoKo.......",
            ".ooooooooooooo........"]
    return ascii_sprite(rows, {"o": INK, "G": rgb("#7d8a97"), "Y": rgb("#ecaa11"), "K": rgb("#3a3a4a")}, (24, 14))

def docking_main():
    strip(pilder_frames()).save(os.path.join(OUT, "combat", "pilder.png"))
    head_big().save(os.path.join(OUT, "combat", "testa.png"))
    strip([cloud(0), cloud(1), cloud(2)]).save(os.path.join(OUT, "combat", "nuvole.png"))
    core_sprite().save(os.path.join(OUT, "combat", "nucleo.png"))
    grid([[limb(k, a) for a in (0, 90, 180, 270)] for k in ("braccio", "gamba")]).save(os.path.join(OUT, "combat", "pezzi.png"))
    launcher().save(os.path.join(OUT, "combat", "lanciatore.png"))
    return {
        "docking": {
            "pixel_height": 110,
            "pilder": {"image": "combat/pilder.png", "size": [22, 10], "frames": 2},
            "testa": {"image": "combat/testa.png", "size": [72, 46]},
            "nuvole": {"image": "combat/nuvole.png", "size": [32, 12], "frames": 3},
            "nucleo": {"image": "combat/nucleo.png", "size": [48, 44],
                       "note": "attacchi: spalle (10,19) (38,19), anche (18,42) (30,42)"},
            "pezzi": {"image": "combat/pezzi.png", "size": [18, 18], "rows": ["braccio", "gamba"],
                      "note": "colonne: ruotato di 0, 90, 180, 270 gradi"},
            "lanciatore": {"image": "combat/lanciatore.png", "size": [24, 14]},
        }
    }


if __name__ == "__main__":
    main()
