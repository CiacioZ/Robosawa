#!/usr/bin/env python3
"""segnalini.py - Le figurine della mappa del mondo: lo stemma della base, la bandiera ONU, le città
(di giorno, di notte, in fiamme, abbandonate), le nuvole.   python3 segnalini.py out/"""
import json, os, sys
import numpy as np, cv2
from backdrop import hx
W, H = 480, 217
PAL = dict(i="#0b1620", n="#1d3a5c", N="#2f5d8e", c="#f7ecd9", w="#ffffff", g="#b9b2a6", r="#d82e18", R="#ff6a48", y="#ecaa11", Y="#ffd75b", d="#a06a10", b="#3f86d8", B="#6fb0f0", s="#7d8a97", S="#4b5866", o="#ff9a2a", k="#2c3440", K="#454f5e", l="#ffe08a", a="#6e767e", A="#8f979e", m="#3a3f48")
def art(rows):
    h, w = len(rows), max(map(len, rows)); a = np.zeros((h, w, 4), np.uint8)
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch in PAL: a[y, x] = [*hx(PAL[ch]), 255]
    return a
# Lo stemma: la testa del Robot su uno scudo a punta, che tocca il posto della base
STEMMA = """
ii...............ii
iyi.............iyi
iyyi....iii....iyyi
.iyYi..inrni..iYyi.
.idyYiinNRNniiYydi.
..idyYnNNNNNnYydi..
...idnNNNNNNNndi...
....innnnnnnnni....
....inYYnnnYYni....
..iiinkYnnnYkniii..
.irrincwcccwcnirri.
.irrrigcccccgirrri.
.irrrigcgggcgirrri.
..irrrigcccgirrri..
..iirrriiiiirrrii..
....iirrrrrrrii....
......iirrrii......
........iri........
.........i.........
""".strip("\n").split("\n")
STEMMA = [r.ljust(19, ".")[:19] for r in STEMMA]
def flag():
    out = []
    for f in range(6):
        a = np.zeros((17, 18, 4), np.uint8); put = lambda x, y, c: a.__setitem__((y, x), [*hx(PAL[c]), 255]) if 0 <= y < 17 and 0 <= x < 18 else None
        for y in range(1, 17): put(1, y, "i"); put(2, y, "g" if y < 15 else "s"); put(3, y, "i")
        put(2, 0, "y")
        for x in range(13):
            dy = int(round(1.1 * np.sin((x - f * 13 / 6) * 2 * np.pi / 13) * min(1, x / 5))); lit = np.cos((x - f * 13 / 6) * 2 * np.pi / 13)
            for y in range(10):
                e = y in (0, 9) or x == 12; put(4 + x, 1 + y + dy, "i" if e else "B" if lit > 0.35 else "b")
            mid = int(round(1.1 * np.sin((5.5 - f * 13 / 6) * 2 * np.pi / 13)))
            for y in range(1, 9):
                d = ((x - 5.5) / 3.2) ** 2 + ((y - 4.5) / 2.9) ** 2
                if 0.50 < d < 1.25 or (abs(x - 5.5) < 1 and abs(y - 4.5) < 1): put(4 + x, 1 + y + mid, "w")
        out.append(a)
    return np.hstack(out)
def towns():
    """9×12: giorno, notte, quattro fotogrammi d'incendio, abbandonata"""
    day = [".........", ".........", ".........", ".........", "....i....", "...iwi...", "...iwgii.", ".iiiwgwgi", "iwgiwgwgi", "iwgcwgwgi", "iiiiiiiii", "........."]
    night = [r.replace("w", "K").replace("g", "k").replace("c", "k") for r in day]; night = [list(r) for r in night]
    for x, y in ((1, 9), (4, 6), (5, 8), (7, 8), (4, 9), (2, 8), (6, 9)): night[y][x] = "l"
    grey = [r.replace("w", "a").replace("g", "m").replace("c", "m") for r in day]; grey[5] = "....m...."; grey[4] = "........."
    o = [art(day), art(["".join(r) for r in night])]
    for f in range(4):
        a = art([r.replace("w", "K").replace("g", "k").replace("c", "k") for r in day]); rng = np.random.default_rng(3)
        for x in range(1, 8):
            h = 2 + (0.5 + 0.5 * np.sin(x * 2.3 + f * np.pi / 2)) * 3.0 * (1 - abs(x - 4) / 6)
            for k in range(int(round(h))):
                t = k / h; a[9 - k, x] = [*hx(PAL["Y" if t < 0.35 else "o" if t < 0.7 else "r"]), 255]
        for k in range(3):                                   # fumo che sale
            y = 4 - ((f + k * 2) % 5); x = 4 + [0, 1, -1, 1][(f + k) % 4]
            if 0 <= y < 5: a[y, x] = [*hx("#5a5560"), 255]; a[y, x + 1] = [*hx("#3e3a46"), 255]
        o.append(a)
    o.append(art(grey)); return np.hstack(o)
def clouds():
    """nuvole a batuffoli che si ripetono da destra a sinistra; 1 ombra, 2 mezza luce, 3 luce"""
    rng = np.random.default_rng(11); z = np.zeros((H, W)); lit = np.zeros((H, W)); y, x = np.mgrid[0:H, 0:W].astype(float)
    for _ in range(30):
        cx, cy = rng.uniform(0, W), rng.uniform(8, H - 8); n = rng.integers(5, 15); ln = n * 1.6; tilt = rng.uniform(-0.35, 0.35)
        for k in range(n):
            u = rng.uniform(-1, 1); px, py = cx + u * ln, cy + u * ln * tilt + rng.normal() * 1.6; r = (1 - u * u * 0.6) * rng.uniform(2.0, 4.6)
            dx = (x - px + W / 2) % W - W / 2; dy = (y - py) * 1.25; q = r * r - dx * dx - dy * dy; m = q > 0; h = np.sqrt(np.clip(q, 0, None)); w = m & (h > z)
            z[w] = h[w]; lit[w] = ((-0.55 * dx - 0.62 * dy + 0.55 * h) / r)[w]
    q = np.where(lit > 0.42, 3, np.where(lit > -0.05, 2, 1)); q[z <= 0] = 0; return (q * 80).astype(np.uint8)
if __name__ == "__main__":
    out = sys.argv[1]; os.makedirs(out, exist_ok=True)
    sv = lambda n, a: cv2.imwrite(os.path.join(out, n), cv2.cvtColor(a, cv2.COLOR_RGBA2BGRA) if a.ndim == 3 else a)
    sv("stemma.png", art(STEMMA)); sv("bandiera.png", flag()); sv("citta.png", towns()); sv("nuvole.png", clouds())
    ims = [cv2.copyMakeBorder(cv2.imread(os.path.join(out, n), -1), 1, 24, 1, 2, cv2.BORDER_CONSTANT, value=(120, 90, 60, 255))[:26] for n in ("stemma.png", "bandiera.png", "citta.png")]; a = np.hstack(ims); al = a[..., 3:] / 255; cv2.imwrite("anteprima_mappa.png", cv2.resize((a[..., :3] * al + np.array([120, 90, 60]) * (1 - al)).astype(np.uint8), None, fx=8, fy=8, interpolation=cv2.INTER_NEAREST))
