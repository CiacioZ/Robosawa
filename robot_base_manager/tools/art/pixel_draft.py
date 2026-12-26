#!/usr/bin/env python3
"""Bozza in pixel art di stanze e personale di Robosawa.

Genera le immagini in assets/art/ e il file di specifiche assets/art/art.json che il
gioco legge (PixelArt). Le immagini sono la fonte vera: si possono ridisegnare a mano
rispettando il formato descritto in assets/art/README.md, senza toccare il codice.

Uso:  python3 tools/art/pixel_draft.py [cartella_del_progetto]
Serve Pillow (pip install pillow).
"""
import json, math, os, sys
from PIL import Image, ImageDraw

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..")
OUT = os.path.join(ROOT, "assets", "art")

CELL = (28, 26)           # una casella della mappa in pixel d'arte (1 pixel = 2 punti allo zoom 100%)
FLOOR = 3                 # righe del pavimento in fondo alla stanza
SPRITE = (24, 24)         # riquadro di un fotogramma del personale
ANCHOR = (12, 22)         # punto del riquadro che va sulla posizione (piedi, al centro)
ICON = (9, 9)

def rgb(h, a=255):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)

def mix(c, f):
    """f < 0 scurisce, f > 0 schiarisce."""
    if f < 0:
        return tuple(round(v * (1 + f)) for v in c[:3]) + (c[3],)
    return tuple(round(v + (255 - v) * f) for v in c[:3]) + (c[3],)

def col(t):
    return tuple(round(v * 255) for v in t) + (255,)

INK = rgb("#0b1620"); CREAM = rgb("#f7ecd9"); RED = rgb("#d82e18"); YEL = rgb("#ecaa11")
NAVY = rgb("#132e42"); GREY = rgb("#7d8a97"); GREYD = rgb("#4f5d6b"); GREYL = rgb("#aab6c2")
WOOD = rgb("#a8794a"); WOODD = rgb("#6b4e2e"); STEEL = rgb("#6f8496"); DARK = rgb("#1b2733")
WHITE = (255, 255, 255, 255); SHADE = (205, 205, 205, 255); CLEAR = (0, 0, 0, 0)

ROOM_COLORS = {
    "GENERATORE": (0.78, 0.58, 0.14), "LABORATORIO": (0.22, 0.48, 0.78), "HANGAR": (0.42, 0.45, 0.52),
    "ALLOGGI": (0.5, 0.36, 0.66), "OFFICINA": (0.68, 0.36, 0.18), "BAR": (0.74, 0.27, 0.42),
    "INFERMERIA": (0.24, 0.62, 0.56), "ACCUMULATORE": (0.78, 0.72, 0.22), "DEPOSITO_SCORIE": (0.42, 0.6, 0.16),
    "SERRA": (0.25, 0.55, 0.22), "STABILIZZATORE": (0.46, 0.28, 0.78), "BIBLIOTECA": (0.5, 0.36, 0.22),
    "SALA_GIOCHI": (0.82, 0.46, 0.2), "GIARDINO_ZEN": (0.36, 0.64, 0.42), "RADAR": (0.18, 0.6, 0.72),
    "FONDERIA": (0.8, 0.3, 0.12),
}
ROOM_SIZE = {"GENERATORE": (2, 1), "LABORATORIO": (3, 1), "HANGAR": (2, 3), "ALLOGGI": (2, 1), "OFFICINA": (3, 1),
             "BAR": (2, 1), "INFERMERIA": (2, 1), "ACCUMULATORE": (1, 1), "DEPOSITO_SCORIE": (2, 1), "SERRA": (3, 1),
             "STABILIZZATORE": (1, 1), "BIBLIOTECA": (2, 1), "SALA_GIOCHI": (3, 1), "GIARDINO_ZEN": (4, 1),
             "RADAR": (2, 1), "FONDERIA": (3, 1)}

class Canvas:
    def __init__(self, w, h):
        self.im = Image.new("RGBA", (w, h), CLEAR)
        self.d = ImageDraw.Draw(self.im)
        self.w, self.h = w, h

    def r(self, x, y, w, h, c):
        if w > 0 and h > 0:
            self.d.rectangle([x, y, x + w - 1, y + h - 1], fill=c)

    def p(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.im.putpixel((x, y), c)

    def box(self, x, y, w, h, c, light=True):
        self.r(x, y, w, h, INK)
        self.r(x + 1, y + 1, w - 2, h - 2, c)
        if light and w > 3 and h > 3:
            self.r(x + 1, y + 1, w - 2, 1, mix(c, 0.28))
            self.r(x + 1, y + h - 2, w - 2, 1, mix(c, -0.25))

    def paste(self, other, x, y):
        self.im.alpha_composite(other, (x, y))

GLYPHS = {
    "B": ["11.", "1.1", "11.", "1.1", "11."], "A": [".1.", "1.1", "111", "1.1", "1.1"],
    "R": ["11.", "1.1", "11.", "1.1", "1.1"], "Z": ["111", "..1", ".1.", "1..", "111"],
    "!": ["1", "1", "1", ".", "1"],
}

def ptext(cv, x, y, s, c):
    for ch in s:
        g = GLYPHS[ch]
        for j, row in enumerate(g):
            for i, v in enumerate(row):
                if v == "1":
                    cv.p(x + i, y + j, c)
        x += len(g[0]) + 1

def outline_of(im):
    w, h = im.size
    a = im.split()[3].load()
    out = Image.new("RGBA", (w, h), CLEAR)
    o = out.load()
    for y in range(h):
        for x in range(w):
            if a[x, y] == 0 and any(0 <= x + dx < w and 0 <= y + dy < h and a[x + dx, y + dy] > 0
                                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                o[x, y] = INK
    return out

# --- Personale ----------------------------------------------------------------
# Ogni figura è fatta di tre strati con gli stessi fotogrammi:
#   body_<ruolo>: divisa, pantaloni, scarpe, occhi, attrezzi (colori veri)
#   skin: pelle in bianco/grigio (il gioco la colora col tono di pelle)
#   hair_<stile>: capelli in bianco/grigio + il contorno scuro di tutta la figura
#                 (il gioco li colora col colore dei capelli; il nero resta nero)
ROLES = ["PILOTA", "TECNICO_HANGAR", "MANUTENTORE_BASE", "ADDETTO_SICUREZZA", "TECNICO_LABORATORIO", "MEDICO"]
ROLE_COLORS = {
    "PILOTA": ("#d82e18", "#f7ecd9", "#b42412"),
    "TECNICO_HANGAR": ("#e07a1f", "#5a3a1c", "#a8570f"),
    "MANUTENTORE_BASE": ("#5f8a3a", "#4a3220", "#3f5f26"),
    "ADDETTO_SICUREZZA": ("#24476f", "#ecaa11", "#152a44"),
    "TECNICO_LABORATORIO": ("#f2eee6", "#2a6fb0", "#2a3b55"),
    "MEDICO": ("#f2eee6", "#2aa198", "#2a8c84"),
}
HAIR_STYLES = ["corti", "lunghi", "coda"]
POSES = ["attesa", "chiave", "pc", "martello", "ampolla", "cartella", "rilassa", "sciopero",
         "dorme", "a_letto", "seduto", "folle", "medita"]
FRAMES = 2
LYING = ("dorme", "a_letto")

# Testa 6x5 rivolta a destra: h capelli, s pelle, e occhio
HEADS = {
    "corti": [".hhhh.", "hhhhhh", "hssese", "hsssss", ".ssss."],
    "lunghi": [".hhhh.", "hhhhhh", "hhsese", "hhssss", "hhsss."],
    "coda": [".hhhh.", "hhhhhh", "hssese", "hsssss", ".ssss."],
}
EXTRA_HAIR = {"lunghi": [(0, 5), (1, 5), (0, 6)], "coda": [(-1, 1), (-2, 1), (-1, 2), (-2, 2), (-1, 3)]}

def figure(pose, frame, role, style):
    """Restituisce {(x, y): (strato, colore)} nella griglia della figura (piedi sulla riga 11)."""
    U, T, P = (rgb(c) for c in ROLE_COLORS[role])
    Ud = mix(U, -0.28)
    px = {}

    def put(x, y, layer, c):
        px[(x, y)] = (layer, c)

    seated = pose in ("rilassa", "seduto", "medita")
    dy = 1 if seated else 0                      # da seduti busto e testa scendono di uno
    if pose == "seduto":
        dy = 3
    if pose == "medita":
        dy = 3
    head_dy = dy + (1 if pose == "seduto" else 0)
    blink = (pose == "attesa" and frame == 1) or pose in ("dorme", "medita")
    # testa
    for j, row in enumerate(HEADS[style]):
        for i, v in enumerate(row):
            if v == "h":
                put(i, j + head_dy, "hair", WHITE if j == 0 else SHADE)
            elif v == "s":
                put(i, j + head_dy, "skin", WHITE)
            elif v == "e":
                if blink:
                    put(i, j + head_dy, "skin", SHADE)
                elif pose == "seduto":
                    put(i, j + head_dy + 1, "body", INK)
                    put(i, j + head_dy, "skin", WHITE)
                else:
                    put(i, j + head_dy, "body", INK)
    for (i, j) in EXTRA_HAIR.get(style, []):
        put(i, j + head_dy, "hair", SHADE)
    # busto (colonne 1-4, righe 5-8)
    for j in range(5, 9):
        for i in range(1, 5):
            c = U
            if role == "PILOTA" and j == 7:
                c = T
            elif role in ("TECNICO_HANGAR", "MANUTENTORE_BASE") and j == 7:
                c = T
            elif role == "ADDETTO_SICUREZZA" and (i, j) == (3, 6):
                c = T
            elif role == "ADDETTO_SICUREZZA" and j == 7:
                c = INK
            elif role in ("TECNICO_LABORATORIO", "MEDICO") and i in (2, 3) and j < 8:
                c = T
            if role == "MEDICO" and (i, j) == (4, 6):
                c = RED
            put(i, j + dy, "body", c)
    # gambe
    if pose == "rilassa":
        for i in range(1, 6):
            put(i, 9, "body", P)
        put(5, 10, "body", P); put(5, 11, "body", INK); put(6, 11, "body", INK)
    elif pose in ("seduto", "medita"):
        for i in range(0, 6) if pose == "medita" else range(1, 7):
            put(i, 11, "body", P)
        if pose == "seduto":
            put(7, 11, "body", INK)
    else:
        for i in (1, 2, 3, 4):
            put(i, 9, "body", P)
        put(1, 10, "body", P); put(4, 10, "body", P)
        put(1, 11, "body", INK); put(4, 11, "body", INK); put(5, 11, "body", INK)

    def arm(points, back=False):
        for k, (x, y) in enumerate(points):
            if k == len(points) - 1:
                put(x, y + dy, "skin", SHADE if back else WHITE)
            else:
                put(x, y + dy, "body", Ud if back else U)

    def tool(points, c):
        for (x, y) in points:
            put(x, y + dy, "body", c)

    f = frame
    if pose == "attesa":
        arm([(0, 5), (0, 6), (0, 7)], True); arm([(5, 5), (5, 6), (5, 7)])
    elif pose == "chiave":
        arm([(0, 5), (0, 6), (0, 7)], True)
        if f == 0:
            arm([(5, 5), (6, 5), (7, 4)]); tool([(8, 3), (8, 4), (9, 3)], GREYL)
        else:
            arm([(5, 5), (6, 6), (7, 6)]); tool([(8, 6), (9, 6), (9, 7)], GREYL)
    elif pose == "pc":
        arm([(0, 5), (0, 6), (1, 7)], True)
        arm([(5, 5), (6, 6), (7, 6 + f)])
    elif pose == "martello":
        arm([(0, 5), (0, 6), (0, 7)], True)
        if f == 0:
            arm([(5, 5), (6, 4), (6, 3)]); tool([(6, 2), (5, 1), (6, 1), (7, 1)], GREYD); tool([(6, 2)], WOOD)
        else:
            arm([(5, 5), (6, 6), (7, 7)]); tool([(8, 7), (9, 6), (9, 7), (9, 8)], GREYD); tool([(8, 7)], WOOD)
    elif pose == "ampolla":
        arm([(0, 5), (0, 6), (0, 7)], True)
        arm([(5, 5), (6, 4), (6, 3)])
        tool([(6 + f, 2), (6 + f, 1)], rgb("#bfe9d6")); tool([(5 + f, 1), (7 + f, 1), (6 + f, 0)], rgb("#3bd17a"))
        tool([(6 + f, 1)], rgb("#3bd17a"))
    elif pose == "cartella":
        arm([(0, 5), (1, 6), (2 + f, 7)], True)
        arm([(5, 5), (6, 6), (7, 6)])
        tool([(8, 4), (8, 5), (8, 6), (8, 7)], WOOD); tool([(7, 4), (7, 5)], CREAM)
    elif pose == "rilassa":
        arm([(0, 5), (0, 6), (0, 7)], True)
        if f == 0:
            arm([(5, 5), (6, 6), (7, 6)]); tool([(8, 5), (8, 6)], CREAM)
        else:
            arm([(5, 5), (6, 4), (6, 3)]); tool([(7, 2), (7, 3)], CREAM)
    elif pose == "sciopero":
        b = -f
        arm([(0, 5), (0, 4), (1, 3 + b)], True); arm([(5, 5), (5, 4), (4, 3 + b)])
        tool([(3, y + b) for y in range(-4, 3)], WOOD)
        for y in range(-9, -4):
            for x in range(-1, 8):
                put(x, y + b, "body", CREAM)
        tool([(3, -8 + b), (3, -7 + b), (3, -6 + b)], RED); tool([(3, -4 + b)], WOOD)
    elif pose == "seduto":
        arm([(0, 5), (0, 6), (1, 7)], True); arm([(5, 5), (5, 6), (6, 7)])
    elif pose == "folle":
        if f == 0:
            arm([(0, 5), (-1, 4), (-1, 3)], True); arm([(5, 5), (6, 4), (6, 3)])
        else:
            arm([(0, 5), (-1, 6), (-2, 6)], True); arm([(5, 5), (6, 6), (7, 6)])
    elif pose == "medita":
        arm([(0, 5), (0, 6), (-1, 7)], True); arm([(5, 5), (5, 6), (6, 7)])
    return px

def lying_figure(frame, role, style, awake):
    """Sdraiato supino, testa a destra sul cuscino, coperta sul corpo."""
    px = {}
    head = HEADS[style]
    # testa ruotata: le righe della testa diventano colonne (nuca a destra, viso in alto)
    for j, row in enumerate(head):
        for i, v in enumerate(row):
            x, y = 10 + (4 - j), 5 - i            # ruota di 90°: capelli verso destra
            if v == "h":
                px[(x + 1, y + 5)] = ("hair", SHADE)
            elif v == "s":
                px[(x + 1, y + 5)] = ("skin", WHITE)
            elif v == "e":
                px[(x + 1, y + 5)] = ("body", INK) if awake else ("skin", SHADE)
    bump = 1 if frame == 1 else 0
    blanket = rgb("#8fb3d9")
    for x in range(-4, 10):
        top = 8 - (1 if 0 <= x <= 6 else 0) - (bump if 1 <= x <= 5 else 0)
        for y in range(top, 11):
            px[(x, y)] = ("body", mix(blanket, 0.3) if y == top else blanket)
    return px

def render_layers(px, origin):
    """Divide i pixel di una figura negli strati, con il contorno dell'insieme nello strato capelli."""
    layers = {k: Image.new("RGBA", SPRITE, CLEAR) for k in ("body", "skin", "hair")}
    union = Image.new("RGBA", SPRITE, CLEAR)
    ox, oy = origin
    for (x, y), (layer, c) in px.items():
        X, Y = ox + x, oy + y
        if 0 <= X < SPRITE[0] and 0 <= Y < SPRITE[1]:
            layers[layer].putpixel((X, Y), c)
            union.putpixel((X, Y), WHITE)
    layers["hair"].alpha_composite(outline_of(union))
    return layers

ICON_OFFSET = {}

def staff_sheets():
    cols = len(POSES) * FRAMES
    W, H = SPRITE
    body = Image.new("RGBA", (cols * W, len(ROLES) * H), CLEAR)
    skin = Image.new("RGBA", (cols * W, H), CLEAR)
    hair = Image.new("RGBA", (cols * W, len(HAIR_STYLES) * H), CLEAR)
    origin = (ANCHOR[0] - 3, ANCHOR[1] - 11)
    for pi, pose in enumerate(POSES):
        for f in range(FRAMES):
            c = pi * FRAMES + f
            for ri, role in enumerate(ROLES):
                for si, style in enumerate(HAIR_STYLES):
                    if pose in LYING:
                        px = lying_figure(f, role, style, pose == "a_letto")
                        layers = render_layers(px, (ANCHOR[0] - 8, ANCHOR[1] - 10))
                    else:
                        layers = render_layers(figure(pose, f, role, style), origin)
                    if f == 0 and ri == 0 and si == 0:
                        union = Image.new("RGBA", SPRITE, CLEAR)
                        for k in ("body", "skin", "hair"):
                            union.alpha_composite(layers[k])
                        x0, y0, x1, y1 = union.getbbox()
                        if pose == "sciopero":
                            y0 += 7
                        ICON_OFFSET[pose] = [x1 - 4 - ANCHOR[0], y0 - ICON[1] + 2 - ANCHOR[1]]
                    if si == 0:
                        body.alpha_composite(layers["body"], (c * W, ri * H))
                        if ri == 0:
                            skin.alpha_composite(layers["skin"], (c * W, 0))
                    if ri == 0:
                        hair.alpha_composite(layers["hair"], (c * W, si * H))
    return body, skin, hair

ICONS = ["z", "cuore", "nota", "puntini", "spirale", "attenzione"]

def icon_sheet():
    W, H = ICON
    sheet = Image.new("RGBA", (len(ICONS) * W, H), CLEAR)
    for k, name in enumerate(ICONS):
        cv = Canvas(W, H)
        if name == "z":
            z = Canvas(W, H)
            ptext(z, 3, 2, "Z", CREAM)
            cv.paste(outline_of(z.im), 0, 0); cv.paste(z.im, 0, 0)
        else:
            cv.r(1, 0, 7, 7, CREAM); cv.r(0, 1, 9, 5, CREAM); cv.r(2, 7, 2, 1, CREAM)
            if name == "cuore":
                for (i, j) in [(2, 2), (3, 2), (5, 2), (6, 2), (2, 3), (3, 3), (4, 3), (5, 3), (6, 3), (3, 4), (4, 4), (5, 4), (4, 5)]:
                    cv.p(i, j, RED)
            elif name == "nota":
                for (i, j) in [(5, 1), (5, 2), (5, 3), (5, 4), (6, 1), (7, 2), (3, 4), (4, 4), (3, 5), (4, 5)]:
                    cv.p(i, j, RED)
            elif name == "puntini":
                for i in (2, 4, 6):
                    cv.p(i, 4, NAVY)
            elif name == "spirale":
                for (i, j) in [(3, 1), (4, 1), (5, 1), (6, 2), (6, 3), (5, 4), (4, 4), (3, 3), (4, 2)]:
                    cv.p(i, j, rgb("#8a3fd1"))
            elif name == "attenzione":
                for j in (1, 2, 3):
                    cv.p(4, j, RED)
                cv.p(4, 5, RED)
            o = outline_of(cv.im)
            cv.paste(o, 0, 0)
        sheet.alpha_composite(cv.im, (k * W, 0))
    return sheet

# --- Stanze -------------------------------------------------------------------

def shell(cv, base, w, h, floors=1):
    wall = mix(base, -0.08)
    cv.r(0, 0, w, h, wall)
    for x in range(7, w, 7):
        cv.r(x, 2, 1, h - 5, mix(base, -0.16))
    cv.r(0, 0, w, 2, mix(base, -0.32))
    fl = mix(base, -0.5)
    cv.r(0, h - FLOOR, w, FLOOR, fl)
    for x in range(0, w, 4):
        cv.r(x, h - 2 + (x // 4) % 2, 2, 1, mix(base, -0.6))
    cv.r(0, h - FLOOR, w, 1, INK)

def frames_of(n, draw, w, h, base, floors=1):
    strip = Image.new("RGBA", (w * n, h), CLEAR)
    for f in range(n):
        cv = Canvas(w, h)
        shell(cv, base, w, h, floors)
        draw(cv, f, w, h)
        strip.alpha_composite(cv.im, (f * w, 0))
    return strip

def spot(x, face=1, pose=None, y=None, seat=False):
    d = {"x": x, "face": face}
    if pose:
        d["pose"] = pose
    if y is not None:
        d["y"] = y
    if seat:
        d["seat"] = True     # y vale solo per la posa del posto (lo sgabello); le altre stanno a terra
    return d

ROOMS = {}

def room(name, frames=2, fps=2.0):
    def deco(fn):
        ROOMS[name] = {"draw": fn, "frames": frames, "fps": fps}
        return fn
    return deco

@room("GENERATORE")
def _gen(cv, f, w, h):
    fy = h - FLOOR
    cv.box(26, 1, 3, fy - 12, GREY, light=False)
    cv.box(24, fy - 12, 7, 3, GREY)
    cv.box(25, fy - 16, 5, 4, RED)
    cv.r(27, fy - 17, 1, 1, INK)
    cv.box(36, fy - 17, 17, 17, STEEL)
    cv.r(37, fy - 17, 15, 1, mix(STEEL, 0.35))
    cv.r(37, fy - 13, 15, 1, NAVY); cv.r(37, fy - 4, 15, 1, NAVY)
    cv.box(41, fy - 12, 7, 8, rgb("#ffd25a") if f == 0 else rgb("#f0b030"), light=False)
    for (i, j) in [(3, 1), (2, 2), (3, 3), (4, 3), (3, 4), (2, 5)]:
        cv.p(41 + i, fy - 12 + j, rgb("#fff3c4"))
    cv.box(31, fy - 9, 4, 4, CREAM, light=False)
    cv.p(32 + f, fy - 8, RED)

@room("LABORATORIO")
def _lab(cv, f, w, h):
    fy = h - FLOOR
    cv.box(20, fy - 7, 24, 3, rgb("#3a4a5c"), light=False)
    cv.r(21, fy - 4, 2, 4, rgb("#3a4a5c")); cv.r(41, fy - 4, 2, 4, rgb("#3a4a5c"))
    for i, mx in enumerate((21, 32)):
        cv.box(mx, fy - 15, 10, 8, DARK, light=False)
        cv.r(mx + 1, fy - 14, 8, 6, rgb("#1f6f8b"))
        for k in range(3):
            yy = fy - 14 + (k * 2 + f * (1 + i)) % 6
            cv.r(mx + 2, yy, 2 + (k * 3 + i + f) % 5, 1, rgb("#8fe3ff"))
        cv.r(mx + 4, fy - 8, 2, 1, rgb("#3a4a5c"))
    cv.box(51, fy - 21, 9, 21, rgb("#7fcfb4"))
    cv.r(52, fy - 20, 1, 19, rgb("#b8eedc"))
    cv.box(50, fy - 22, 11, 3, GREY); cv.box(50, fy - 3, 11, 3, GREY)
    for (i, j) in [(0, -1), (-1, 0), (0, 0), (1, 0), (0, 1)]:
        cv.p(55 + i, fy - 13 + j, rgb("#e8a0b8"))
    for k in range(3):
        cv.p(53 + k * 2, fy - 5 - (f * 5 + k * 6) % 14, rgb("#eafff6"))
    cv.box(63, fy - 16, 19, 2, WOOD, light=False)
    for k, c in enumerate(("#e2574c", "#3bd17a", "#ecaa11", "#5aa0e8")):
        cv.box(64 + k * 4, fy - 20, 3, 4, rgb(c), light=False)

@room("HANGAR")
def _hangar(cv, f, w, h):
    fy = h - FLOOR
    for x in range(w):
        for j in range(FLOOR):
            cv.p(x, fy + j, YEL if ((x + j) // 3) % 2 == 0 else INK)
    cv.r(0, fy, w, 1, INK)
    for gx in (2, 17):
        cv.box(gx, 12, 3, fy - 12, YEL, light=False)
    for yy in range(16, fy - 2, 8):
        for k in range(13):
            cv.p(4 + k, yy + k // 2, rgb("#b88a10"))
    for row in (23, 49):
        cv.box(1, row, 21, 2, GREY, light=False)
    # luci di servizio
    for x in (30, 44):
        cv.r(x, 2, 4, 1, CREAM if f == 0 else mix(CREAM, -0.2))

def robot_overlay():
    w, h = 2 * CELL[0], 3 * CELL[1]
    cv = Canvas(w, h)
    fy = h - FLOOR
    cx = 36
    body, plate, dark = rgb("#24476f"), rgb("#d8d2c4"), rgb("#1f3d5f")
    for side in (-1, 1):
        cv.box(cx + side * 6 - 4, fy - 22, 8, 21, body)
        cv.box(cx + side * 6 - 5, fy - 14, 10, 3, plate, light=False)
        cv.box(cx + side * 6 - 6, fy - 4, 12, 4, plate)
    cv.box(cx - 8, fy - 27, 16, 6, plate)
    for j in range(22):
        wv = 24 - j // 3
        cv.r(cx - wv // 2, fy - 48 + j, wv, 1, dark)
    cv.r(cx - 12, fy - 48, 25, 1, INK)
    for j in range(22):
        wv = 24 - j // 3
        cv.p(cx - wv // 2 - 1, fy - 48 + j, INK); cv.p(cx + wv // 2, fy - 48 + j, INK)
    cv.box(cx - 7, fy - 46, 14, 8, plate)
    cv.box(cx - 4, fy - 37, 9, 3, YEL, light=False)
    cv.box(cx - 2, fy - 44, 4, 4, RED, light=False)
    for side in (-1, 1):
        cv.box(cx + side * 15 - 5, fy - 51, 10, 7, plate)
        cv.box(cx + side * 15 - 3, fy - 44, 7, 14, body)
        cv.box(cx + side * 15 - 4, fy - 31, 8, 6, plate)
    hy = fy - 53
    cv.box(cx - 5, hy - 6, 11, 10, dark)
    for k in range(8):
        for side in (-1, 1):
            x = cx + side * (5 + k) + (0 if side > 0 else 0)
            cv.p(x, hy - 4 - k // 2, YEL); cv.p(x, hy - 3 - k // 2, YEL)
    cv.r(cx - 3, hy - 2, 2, 1, YEL); cv.r(cx + 2, hy - 2, 2, 1, YEL)
    cv.box(cx - 2, hy, 5, 4, plate, light=False)
    cv.r(cx - 1, hy - 6, 2, 2, RED)
    return cv.im

@room("ALLOGGI")
def _alloggi(cv, f, w, h):
    fy = h - FLOOR
    cv.box(2, fy - 17, 8, 17, GREY)
    for k in range(3):
        cv.r(4, fy - 14 + k * 2, 4, 1, INK)
    cv.r(8, fy - 8, 1, 2, INK)
    cv.box(12, 8, 6, 7, CREAM, light=False); cv.box(13, 10, 4, 3, RED, light=False)
    for bx in (20, 38):
        cv.box(bx, fy - 17, 2, 17, GREY, light=False); cv.box(bx + 15, fy - 17, 2, 17, GREY, light=False)
        cv.box(bx, fy - 4, 17, 2, GREYD, light=False)
        cv.box(bx, fy - 13, 17, 2, GREYD, light=False)

@room("BAR", fps=3.0)
def _bar(cv, f, w, h):
    fy = h - FLOOR
    cv.box(34, 3, 19, 8, rgb("#2a1424"), light=False)
    ptext(cv, 38, 4, "BAR", rgb("#ff8cc8") if f == 0 else rgb("#b0507c"))
    cv.box(35, fy - 11, 19, 2, WOOD, light=False)
    for k, c in enumerate(("#3bd17a", "#e2574c", "#ecaa11", "#5aa0e8")):
        cv.box(36 + k * 4, fy - 15, 3, 4, rgb(c), light=False)
        cv.p(37 + k * 4, fy - 16, rgb(c))
    cv.r(28, fy - 8, 1, 8, GREY)
    cv.box(23, fy - 9, 11, 2, rgb("#c8a27a"), light=False)
    for x in (18, 38):
        cv.r(x, fy - 3, 1, 3, GREY)
        cv.box(x - 2, fy - 4, 5, 2, rgb("#c0392b"), light=False)

@room("INFERMERIA")
def _inf(cv, f, w, h):
    fy = h - FLOOR
    cv.box(43, 2, 11, 11, CREAM, light=False)
    cv.r(47, 4, 3, 7, RED); cv.r(45, 6, 7, 3, RED)
    cv.box(2, fy - 14, 11, 7, DARK, light=False)
    cv.r(3, fy - 13, 9, 5, rgb("#0f3b2e"))
    k = (f * 4) % 9
    for i in range(9):
        cv.p(3 + i, fy - 11 - (2 if i == k else 0) + (1 if i == (k + 1) % 9 else 0), rgb("#5dff9e"))
    cv.r(7, fy - 7, 1, 7, GREY)
    cv.r(18, fy - 17, 1, 17, INK); cv.r(18, fy - 17, 3, 1, INK)
    cv.box(19, fy - 16, 3, 5, rgb("#c8ebff"), light=False)
    for bx in (22, 39):
        cv.box(bx, fy - 4, 16, 3, rgb("#d9dde2"), light=False)
        cv.r(bx + 1, fy - 1, 1, 1, GREY); cv.r(bx + 14, fy - 1, 1, 1, GREY)
        cv.box(bx + 14, fy - 8, 2, 8, GREYL, light=False)

@room("OFFICINA", fps=3.0)
def _off(cv, f, w, h):
    fy = h - FLOOR
    cv.box(3, 8, 24, 10, rgb("#b08a5a"), light=False)
    for i in range(5):
        for j in range(2):
            cv.p(6 + i * 5, 10 + j * 5, WOODD)
    cv.r(6, 10, 1, 6, GREYD); cv.r(5, 10, 3, 2, GREYD)
    cv.r(12, 10, 1, 6, GREYD); cv.r(11, 15, 3, 2, GREYD)
    cv.r(18, 10, 3, 1, GREYD); cv.r(19, 11, 1, 5, GREYD)
    cv.box(20, fy - 7, 10, 2, GREYD, light=False); cv.r(30, fy - 6, 2, 1, GREYD)
    cv.box(23, fy - 5, 4, 2, GREYD, light=False); cv.box(21, fy - 3, 8, 3, GREYD, light=False)
    if f == 1:
        for (i, j) in [(-2, -10), (-4, -11), (2, -11), (3, -12), (0, -12), (5, -9)]:
            cv.p(24 + i, fy + j, YEL)
    cv.box(46, fy - 7, 22, 2, WOOD, light=False)
    cv.r(47, fy - 5, 2, 5, WOODD); cv.r(65, fy - 5, 2, 5, WOODD)
    cv.box(58, fy - 9, 5, 2, GREY, light=False)
    cv.box(72, fy - 6, 10, 6, WOOD)

@room("ACCUMULATORE", fps=1.5, frames=4)
def _acc(cv, f, w, h):
    fy = h - FLOOR
    for k in range(3):
        x = 3 + k * 8
        cv.box(x, fy - 16, 6, 16, DARK, light=False)
        cv.r(x + 2, fy - 17, 2, 1, GREYL)
        level = 3 + ((f + k) % 4) * 3
        cv.r(x + 1, fy - 1 - level, 4, level, rgb("#7fe36a") if level > 6 else rgb("#ecaa11"))

@room("DEPOSITO_SCORIE")
def _dep(cv, f, w, h):
    fy = h - FLOOR
    cv.box(3, fy - 9, 15, 9, GREY)
    cv.r(4, fy - 8, 13, 2, rgb("#7fff4f") if f == 0 else rgb("#5fd63a"))
    cv.p(7 + f * 3, fy - 9, rgb("#c8ff9a")); cv.p(12 - f * 2, fy - 10, rgb("#c8ff9a"))
    for (x, y) in ((36, fy - 7), (43, fy - 7), (50, fy - 7), (40, fy - 14)):
        cv.box(x, y, 6, 7, YEL, light=False)
        cv.r(x + 1, y + 2, 4, 1, INK)
        cv.p(x + 2, y + 4, INK); cv.p(x + 3, y + 4, INK)

@room("SERRA")
def _serra(cv, f, w, h):
    fy = h - FLOOR
    cv.r(2, 2, w - 4, 2, rgb("#ff7ad9")); cv.r(2, 4, w - 4, 1, rgb("#c04aa8"))
    for bx in (4, 32, 60):
        cv.box(bx, fy - 4, 18, 4, rgb("#6b4e2e"), light=False)
        for k in range(4):
            x = bx + 2 + k * 4
            hgt = 5 + (k * 3 + bx) % 6
            cv.r(x, fy - 4 - hgt, 1, hgt, rgb("#2f7a2a"))
            sway = (1 if (f + k) % 2 else 0)
            cv.r(x - 1 + sway, fy - 4 - hgt, 3, 2, rgb("#5fbf3a"))
            cv.p(x - 1, fy - 3 - hgt // 2, rgb("#5fbf3a"))
            if k % 2 == 0:
                cv.p(x + 1, fy - 2 - hgt // 2, RED)

@room("STABILIZZATORE", frames=2, fps=3.0)
def _stab(cv, f, w, h):
    fy = h - FLOOR
    cv.box(9, fy - 6, 10, 6, GREY)
    cx, cy = 14, fy - 13
    glow = rgb("#d08aff") if f == 0 else rgb("#9a52e0")
    cv.box(cx - 3, cy - 3, 6, 6, glow, light=False)
    for a in range(0, 360, 15):
        rad = math.radians(a)
        if f == 0:
            cv.p(round(cx + 8 * math.cos(rad)) - 0, round(cy + 3 * math.sin(rad)), GREYL)
        else:
            cv.p(round(cx + 3 * math.cos(rad)), round(cy + 7 * math.sin(rad)), GREYL)

@room("BIBLIOTECA")
def _bib(cv, f, w, h):
    fy = h - FLOOR
    books = ["#c0392b", "#2a6fb0", "#ecaa11", "#2aa198", "#8a3fd1", "#e07a1f"]
    for bx in (2, 40):
        cv.box(bx, fy - 19, 14, 19, WOOD, light=False)
        for shelf in range(3):
            y = fy - 18 + shelf * 6
            for k in range(6):
                hgt = 4 + (k + shelf) % 2
                cv.r(bx + 1 + k * 2, y + 5 - hgt, 2, hgt, rgb(books[(k + shelf * 2 + bx) % 6]))
            cv.r(bx + 1, y + 5, 12, 1, WOODD)
    cv.box(20, fy - 7, 16, 2, WOOD, light=False)
    cv.r(21, fy - 5, 1, 5, WOODD); cv.r(34, fy - 5, 1, 5, WOODD)
    cv.box(31, fy - 11, 3, 2, rgb("#2f7a2a"), light=False); cv.r(32, fy - 9, 1, 2, GREYD)
    if f == 0:
        cv.p(32, fy - 8, rgb("#fff3c4"))

@room("SALA_GIOCHI", fps=3.0)
def _giochi(cv, f, w, h):
    fy = h - FLOOR
    for k, (bx, c) in enumerate(((10, "#c0392b"), (32, "#2a6fb0"), (54, "#8a3fd1"))):
        cv.box(bx, fy - 17, 10, 17, rgb(c))
        scr = [rgb("#5dff9e"), rgb("#ff8cc8"), rgb("#8fe3ff")][(k + f) % 3]
        cv.box(bx + 1, fy - 15, 8, 6, DARK, light=False)
        cv.r(bx + 2, fy - 14, 6, 4, scr)
        cv.p(bx + 3 + (f * 2 + k) % 4, fy - 13, CREAM)
        cv.r(bx + 1, fy - 8, 8, 2, GREYD); cv.p(bx + 3, fy - 8, RED); cv.p(bx + 6, fy - 8, YEL)
    cv.box(66, fy - 8, 14, 4, rgb("#2a1424"), light=False)
    cv.r(67, fy - 4, 1, 4, GREYD); cv.r(78, fy - 4, 1, 4, GREYD)
    for k in range(4):
        cv.p(68 + k * 3, fy - 7, YEL if (k + f) % 2 else RED)

@room("GIARDINO_ZEN", fps=1.5)
def _zen(cv, f, w, h):
    fy = h - FLOOR
    cv.r(0, fy - 1, w, 1, rgb("#e8dcc0"))
    for x in range(0, w, 3):
        cv.p(x, fy - 1, rgb("#cbbd9c"))
    paper = mix(col(ROOM_COLORS["GIARDINO_ZEN"]), 0.12)
    for i in range(1, w // 14):
        cv.r(i * 14, 3, 1, fy - 5, paper)
    cv.r(0, 9, w, 1, paper)
    for (x, rw, rh) in ((30, 7, 4), (38, 4, 3), (64, 6, 5)):
        cv.box(x, fy - 1 - rh, rw, rh + 1, GREYL)
    # lanterna di pietra
    cv.box(52, fy - 10, 5, 2, GREYL, light=False); cv.box(53, fy - 8, 3, 3, rgb("#fff3c4") if f == 0 else GREYL, light=False)
    cv.box(53, fy - 5, 3, 5, GREYL, light=False)
    # bonsai
    cv.box(86, fy - 4, 10, 4, rgb("#8a3a2a"), light=False)
    cv.r(90, fy - 10, 2, 6, WOODD); cv.r(88, fy - 11, 2, 2, WOODD)
    for (x, y) in ((84, fy - 15), (90, fy - 17), (94, fy - 13)):
        cv.box(x, y, 7, 4, rgb("#3f8f4a"), light=False)
    # petalo che cade
    cv.p(70 + f * 2, 6 + f * 4, rgb("#ffb3c8"))

@room("RADAR", frames=4, fps=3.0)
def _radar(cv, f, w, h):
    fy = h - FLOOR
    cv.box(30, 2, 19, 19, DARK, light=False)
    cx, cy = 39, 11
    for a in range(0, 360, 10):
        rad = math.radians(a)
        cv.p(round(cx + 7 * math.cos(rad)), round(cy + 7 * math.sin(rad)), rgb("#1f6f3b"))
        cv.p(round(cx + 4 * math.cos(rad)), round(cy + 4 * math.sin(rad)), rgb("#1f6f3b"))
    ang = math.radians(f * 90 - 90)
    for k in range(1, 8):
        cv.p(round(cx + k * math.cos(ang)), round(cy + k * math.sin(ang)), rgb("#5dff9e"))
    cv.p(cx + 3, cy - 4, rgb("#ff6a4d") if f % 2 == 0 else rgb("#5dff9e"))
    cv.box(4, fy - 8, 22, 3, rgb("#3a4a5c"), light=False)
    cv.r(5, fy - 5, 2, 5, rgb("#3a4a5c")); cv.r(23, fy - 5, 2, 5, rgb("#3a4a5c"))
    for k in range(5):
        cv.p(7 + k * 4, fy - 7, [RED, YEL, rgb("#5dff9e")][(k + f) % 3])

@room("FONDERIA", fps=3.0)
def _fond(cv, f, w, h):
    fy = h - FLOOR
    cv.box(57, fy - 20, 24, 20, rgb("#5a3a2a"))
    for y in range(fy - 18, fy, 3):
        cv.r(58, y, 22, 1, rgb("#3f281c"))
    cv.box(62, fy - 11, 13, 7, rgb("#ffb030") if f == 0 else rgb("#ff7a1f"), light=False)
    cv.r(36, 0, 1, 6, GREYD)
    cv.box(32, 6, 9, 5, GREY)
    for y in range(11, fy - 3):
        if (y + f) % 3 != 0:
            cv.p(36, y, rgb("#ff9a2a"))
    cv.box(30, fy - 4, 13, 4, DARK, light=False)
    cv.r(31, fy - 3, 11, 1, rgb("#ff7a1f"))
    cv.box(4, fy - 4, 10, 4, GREYL)
    cv.box(6, fy - 7, 6, 3, GREYL)

# Posti per il personale (x dei piedi, verso, posa per chi usa la stanza) e letti
SPOTS = {
    "GENERATORE": [spot(18, 1, "chiave"), spot(10, 1, "chiave"), spot(33, 1, "chiave"), spot(5, 1), spot(54, -1)],
    "LABORATORIO": [spot(16, 1, "pc"), spot(68, -1, "ampolla"), spot(46, -1, "pc"), spot(8, 1), spot(77, -1)],
    "HANGAR": [spot(10, 1, "chiave", 48), spot(10, 1, "chiave", 22), spot(21, 1, "chiave", 74),
               spot(48, -1, None, 74), spot(53, -1, None, 74), spot(26, 1, None, 74)],
    "ALLOGGI": [spot(12, 1), spot(6, 1), spot(16, 1)],
    "OFFICINA": [spot(16, 1, "martello"), spot(42, 1, "chiave"), spot(70, -1, "chiave"), spot(8, 1), spot(56, 1)],
    "BAR": [spot(18, 1, "rilassa", 19, True), spot(38, -1, "rilassa", 19, True), spot(8, 1, "rilassa"),
            spot(48, -1, "rilassa"), spot(28, 1, "rilassa")],
    "INFERMERIA": [spot(14, 1, "cartella"), spot(8, 1, "cartella"), spot(3, 1, "cartella")],
    "ACCUMULATORE": [spot(7, 1), spot(20, -1), spot(14, 1)],
    "DEPOSITO_SCORIE": [spot(22, -1, "chiave"), spot(30, 1, "chiave"), spot(14, 1, "chiave"), spot(26, 1)],
    "SERRA": [spot(26, 1, "ampolla"), spot(54, 1, "ampolla"), spot(80, -1, "ampolla"), spot(12, 1), spot(40, 1)],
    "STABILIZZATORE": [spot(5, 1, "pc"), spot(23, -1, "pc"), spot(2, 1, "pc")],
    "BIBLIOTECA": [spot(19, 1, "cartella"), spot(37, -1, "cartella"), spot(25, 1, "cartella"), spot(31, -1, "cartella")],
    "SALA_GIOCHI": [spot(6, 1, "pc"), spot(28, 1, "pc"), spot(50, 1, "pc"), spot(62, 1, "pc"), spot(42, -1)],
    "GIARDINO_ZEN": [spot(20, 1, "medita"), spot(46, -1, "medita"), spot(78, 1, "medita"), spot(104, -1, "medita"),
                     spot(12, 1, "medita"), spot(60, 1, "medita")],
    "RADAR": [spot(10, 1, "pc"), spot(22, 1, "pc"), spot(52, -1, "pc"), spot(4, 1)],
    "FONDERIA": [spot(22, 1, "martello"), spot(48, 1, "chiave"), spot(12, 1, "martello"), spot(52, -1)],
}
# Letti: dove va il punto di riferimento di chi dorme (dorme) o si cura (a_letto)
BEDS = {
    "ALLOGGI": [{"x": 28, "y": 22 - 4}, {"x": 46, "y": 22 - 4}, {"x": 28, "y": 22 - 13}, {"x": 46, "y": 22 - 13}],
    "INFERMERIA": [{"x": 30, "y": 22 - 4}, {"x": 47, "y": 22 - 4}],
}

def main():
    os.makedirs(os.path.join(OUT, "staff"), exist_ok=True)
    os.makedirs(os.path.join(OUT, "rooms"), exist_ok=True)
    body, skin, hair = staff_sheets()
    body.save(os.path.join(OUT, "staff", "body.png"))
    skin.save(os.path.join(OUT, "staff", "skin.png"))
    hair.save(os.path.join(OUT, "staff", "hair.png"))
    icon_sheet().save(os.path.join(OUT, "staff", "icons.png"))
    rooms = {}
    for name, info in ROOMS.items():
        cw, ch = ROOM_SIZE[name]
        w, h = cw * CELL[0], ch * CELL[1]
        strip = frames_of(info["frames"], info["draw"], w, h, col(ROOM_COLORS[name]), ch)
        strip.save(os.path.join(OUT, "rooms", name.lower() + ".png"))
        rooms[name] = {"image": "rooms/" + name.lower() + ".png", "frames": info["frames"], "fps": info["fps"],
                       "floor": h - FLOOR - 1, "spots": SPOTS[name]}
        if name in BEDS:
            rooms[name]["beds"] = BEDS[name]
    robot_overlay().save(os.path.join(OUT, "rooms", "hangar_robot.png"))
    rooms["HANGAR"]["overlay"] = "rooms/hangar_robot.png"
    spec = {
        "version": 1,
        "cell": list(CELL),
        "sprite": {"size": list(SPRITE), "anchor": list(ANCHOR), "frames": FRAMES, "fps": 2.5,
                   "poses": POSES, "roles": ROLES, "hair_styles": HAIR_STYLES,
                   "body": "staff/body.png", "skin": "staff/skin.png", "hair": "staff/hair.png",
                   "icon_offset": ICON_OFFSET},
        "icons": {"image": "staff/icons.png", "size": list(ICON), "names": ICONS},
        "rooms": rooms,
    }
    path = os.path.join(OUT, "art.json")
    if os.path.exists(path):
        old = json.load(open(path))
        for key in old:
            spec.setdefault(key, old[key])   # tiene le altre sezioni (es. "combat")
    with open(path, "w") as fh:
        json.dump(spec, fh, indent=1, ensure_ascii=False)
    print("Immagini salvate in", os.path.abspath(OUT))

if __name__ == "__main__":
    main()
