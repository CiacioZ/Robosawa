#!/usr/bin/env python3
"""mondo.py - Il planisfero della mappa del mondo in pixel art.

Le coste, i confini, le montagne e la vegetazione vengono da dati veri di pubblico dominio (Natural Earth,
NOAA ETOPO1, NASA Blue Marble); il disegno è rifatto da capo con una tavolozza nostra: pochi toni per
ambiente, montagne e boschi a figurine, coste rialzate.

    pip download --no-deps basemap-data && unzip basemap_data-*.whl -d geo
    npm pack world-atlas && tar xzf world-atlas-*.tgz -C geo
    python3 mondo.py geo out/

Scrive mondo.png (il disegno), regioni.png (R = numero della regione, G = segni: 1 confine, 2 costa,
4 luce di città, B = distanza dalla costa in mare) e mondo.json (misure, ancore, città).
"""
import json, math, os, sys
import numpy as np, cv2, cairo
from backdrop import fbm, hx

W = 480; DEG = 360.0 / W; LON0 = -170.0; TOP, BOTTOM = 77.5, -56.5
mil = lambda la: 1.25 * np.arcsinh(np.tan(0.8 * np.radians(la)))            # proiezione di Miller
inv = lambda y: np.degrees(1.25 * np.arctan(np.sinh(0.8 * y)))
K = W / (2 * math.pi); Y0 = float(mil(TOP)) * K; H = int(round(Y0 - float(mil(BOTTOM)) * K))
def xy(lon, lat): return ((lon - LON0) % 360) / DEG, Y0 - float(mil(lat)) * K
BAY = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16 - 0.47
bay = np.tile(BAY, (H // 4 + 1, W // 4 + 1))[:H, :W]
REG = ["", "nord_america", "sud_america", "europa", "africa", "medio_oriente", "asia", "giappone", "oceania"]
R = {n: i for i, n in enumerate(REG)}

# --- Nazioni -> regioni del gioco ---
A3 = {}
def assign(region, codes):
    for c in codes.split(): A3[int(c)] = R[region]
assign("nord_america", "840 124 484 304 320 340 222 558 188 591 192 388 332 214 630 044 084 660 670 662 308 780 052 028 212 659 850 092 796 136 060 666 533 531 534 500 652 663")
assign("sud_america", "254 032 076 152 170 862 604 068 218 858 600 328 740 238 239")
assign("europa", "250 276 380 724 620 826 372 352 578 752 246 208 616 203 703 348 040 756 056 528 442 440 428 233 112 804 498 642 100 300 008 807 688 070 191 705 499 383 196 470 020 674 336 438 492 234 833 831 832 248 744")
assign("africa", "012 434 818 788 504 732 478 466 562 148 729 728 231 232 262 706 404 800 834 646 108 180 178 266 120 140 566 204 768 288 384 854 430 694 324 624 270 686 132 226 678 024 894 454 508 716 072 516 710 426 748 450 174 480 690 638 654")
assign("medio_oriente", "792 368 364 760 422 376 275 400 682 784 634 048 414 512 887 268 051 031")
assign("asia", "643 156 356 398 496 408 410 586 004 860 795 762 417 050 524 064 144 104 764 418 116 704 458 702 096 360 626 608 158 462 344 446")
assign("giappone", "392")
assign("oceania", "036 554 598 090 548 540 242 882 776 583 584 585 316 580 296 520 798 184 570 876 258 772 574 612 316")

# Il Giappone è la patria dei Robot: disegnato una volta e mezza più grande e un po' più al largo
JAPAN = ((138.5, 37.0), 142.6, 35.6, 1.5)

# laghi: longitudine, latitudine, semiassi in pixel, inclinazione
LAKES = [(-88, 47.8, 4.2, 1.5, -8), (-87.2, 44, 1.2, 2.6, 0), (-82.4, 44.8, 1.6, 1.8, 0), (-79.6, 42.8, 2.8, 0.9, -20), (33, -1, 2.0, 2.0, 0), (30, -6, 0.7, 2.6, 10), (108.4, 53.6, 1.0, 3.4, 35),
         (31.6, 61, 1.8, 1.7, 0), (-114, 62, 2.8, 1.1, -10), (-121, 66, 2.2, 1.4, 0), (-98, 52.8, 1.0, 2.8, -15), (34.6, -12.4, 0.7, 1.8, 0)]

def layers(geo):
    """regione per pixel d'arte (la maggioranza dei campioni, con le isole piccole salvate)"""
    top = json.load(open(os.path.join(geo, "package", "countries-50m.json"))); sx, sy = top["transform"]["scale"]; tx, ty = top["transform"]["translate"]
    arcs = []
    for a in top["arcs"]:
        p = np.cumsum(np.array(a), 0); arcs.append(np.column_stack([p[:, 0] * sx + tx, p[:, 1] * sy + ty]))
    def ring(ids):
        q = np.vstack([(arcs[i] if i >= 0 else arcs[~i][::-1])[(1 if n else 0):] for n, i in enumerate(ids)])
        return np.column_stack([np.degrees(np.unwrap(np.radians(q[:, 0]))), q[:, 1]])      # niente salti a 180 gradi
    S = 4; votes = np.zeros((9, H, W), np.float32)
    geos = top["objects"]["countries"]["geometries"]; fr = next(g for g in geos if g.get("id") == "250"); far = [p for p in fr["arcs"] if -56 < ring(p[0])[:, 0].mean() < -50]
    for g in geos + [dict(type="MultiPolygon", id="254", arcs=far, properties=dict(name="Guyana francese"))]:
        if g.get("type") is None: continue
        cid = int(g["id"]) if g.get("id") else -1; polys = [g["arcs"]] if g["type"] == "Polygon" else g["arcs"]
        if cid == 10: continue
        srf = cairo.ImageSurface(cairo.FORMAT_A8, W * S, H * S); c = cairo.Context(srf); c.set_antialias(cairo.ANTIALIAS_NONE); c.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
        if cid == 250: polys = [p for p in polys if -10 < ring(p[0])[:, 0].mean() < 15]        # senza i territori lontani
        for poly in polys:
            rs = [ring(r) for r in poly]; base = rs[0][:, 0].mean(); rs = [np.column_stack([q[:, 0] + 360 * np.round((base - q[:, 0].mean()) / 360), q[:, 1]]) for q in rs]
            if cid == 392: rs = [np.column_stack([JAPAN[1] + (q[:, 0] - JAPAN[0][0]) * JAPAN[3], JAPAN[2] + (q[:, 1] - JAPAN[0][1]) * JAPAN[3]]) for q in rs]
            for off in (-720, -360, 0, 360, 720):
                for q in rs:
                    xs = (q[:, 0] - LON0 + off) / DEG * S; ys = (Y0 - mil(np.clip(q[:, 1], -85, 85)) * K) * S
                    if xs.max() < 0 or xs.min() > W * S: continue
                    c.move_to(xs[0], ys[0]); [c.line_to(x, y) for x, y in zip(xs[1:], ys[1:])]; c.close_path()
                c.fill()
        srf.flush(); m = np.frombuffer(srf.get_data(), np.uint8).reshape(H * S, srf.get_stride())[:, :W * S] > 0
        if not m.any(): continue
        cov = m.reshape(H, S, W, S).mean((1, 3)); reg = A3.get(cid)
        if reg is None:
            reg = R["europa"] if g["properties"]["name"] in ("Kosovo", "N. Cyprus") else R["africa"] if g["properties"]["name"] == "Somaliland" else R["asia"]
        if cid == 643:                                       # la Russia fino agli Urali sta in Europa
            lon = LON0 + (np.arange(W) + 0.5) * DEG; yy = np.arange(H)[:, None]; e = (lon > 15) & (lon < 59.5 + 2.2 * np.sin(yy * 0.31) + 1.4 * np.sin(yy * 0.83 + 1)); votes[R["europa"]] += cov * e; votes[reg] += cov * ~e
        elif cid == 392: votes[reg] += cov * 9
        else: votes[reg] += cov
    land = votes.sum(0); idx = votes.argmax(0); idx[land < 0.40] = 0
    # isole e penisole sottili: un pixel resta terra se è il migliore dei suoi vicini
    blur = cv2.blur(land, (3, 3)); near = cv2.dilate((idx > 0).astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
    small = (land > 0.16) & (idx == 0) & ~near & (land >= cv2.dilate(land, np.ones((3, 3), np.uint8)) - 1e-6); idx[small] = votes.argmax(0)[small]
    return idx

def sample(path):
    """media dell'immagine (lat/lon) dentro ogni pixel d'arte"""
    im = cv2.imread(path)[..., ::-1]; h, w = im.shape[:2]; S = 3
    xs = (LON0 + (np.arange(W * S) + 0.5) / S * DEG + 180) % 360 / 360 * w; la = inv((Y0 - (np.arange(H * S) + 0.5) / S) / K); ys = (90 - la) / 180 * h
    im = cv2.blur(im, (max(1, w // (W * S * 1)), max(1, w // (W * S * 1)))); mx, my = np.meshgrid(xs.astype(np.float32), ys.astype(np.float32)); o = cv2.remap(im, mx, my, cv2.INTER_LINEAR, borderMode=cv2.BORDER_WRAP).astype(np.float32)
    return o.reshape(H, S, W, S, 3).mean((1, 3)), o.reshape(H, S, W, S, 3).mean(-1).std((1, 3))

# --- Tavolozza: dal tono più scuro al più chiaro ---
PAL = {
    "giungla": "#0f3a2c #185030 #24683a #358446 #56a04e", "bosco": "#1d4630 #2a5e36 #3d7a3c #5a9646 #80b256",
    "taiga": "#1c3f3a #285448 #3a6c52 #55865e #7ca274", "prato": "#3f6e34 #5a8c3c #7ba848 #9dc058 #c0d674",
    "steppa": "#7a6c34 #99883e #b8a44c #d2be64 #e8d88a", "deserto": "#a06432 #c4863e #e0a852 #f2c878 #fde4a6",
    "rosso": "#7e3a28 #a4502c #c66c36 #de8c4c #f0b06e", "tundra": "#50645c #6a8070 #8a9c84 #aab69a #ccd2b8",
    "roccia": "#3c3444 #5a4e58 #7e6e6c #a4927e #ccbc9c", "neve": "#7e9cc0 #a6c0da #cadcec #e8f2f8 #ffffff"}
PAL = {k: np.array([hx(c[:7]) for c in v.split()]) for k, v in PAL.items()}; NAMES = list(PAL)

def paint(geo):
    d = os.path.join(geo, "mpl_toolkits", "basemap_data"); idx = layers(geo); land = idx > 0
    bm, _ = sample(os.path.join(d, "bmng.jpg")); et, _ = sample(os.path.join(d, "etopo1.jpg")); rl, rough = sample(os.path.join(d, "shadedrelief.jpg"))
    bm0 = bm.copy()
    # dove la foto dice mare ma da noi è terra (coste, isole) si prende il colore della terra più vicina
    sea = (bm[..., 2] > bm[..., 0] * 1.25) & (bm[..., 2] > bm[..., 1] * 1.05) & (bm.sum(-1) < 330); ok = land & ~sea
    _, lab = cv2.distanceTransformWithLabels((~ok).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL); pts = np.zeros(lab.max() + 1, int); pts[lab[ok]] = np.flatnonzero(ok)
    near = pts[lab]; fill = lambda a: a.reshape(-1, a.shape[-1])[near] if a.ndim == 3 else a.reshape(-1)[near]
    bm, et, rl, rough = fill(bm), fill(et), fill(rl), fill(rough)
    inner0 = cv2.erode(land.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
    # altezza (0..1) dai colori di ETOPO1
    ramp = [("#1f7a33", 0.0), ("#63cf6b", 0.05), ("#b9e09a", 0.10), ("#f3d3ab", 0.20), ("#dbb57e", 0.30), ("#c08f22", 0.45), ("#8f6410", 0.60), ("#5f3f28", 0.74), ("#7c5a5a", 0.86), ("#a49090", 1.0)]
    cols = np.array([hx(c) for c, _ in ramp]); hs = np.array([h for _, h in ramp]); D = ((et[:, :, None] - cols) ** 2).sum(-1); w = 1 / (D + 60) ** 2; hgt = (w * hs).sum(-1) / w.sum(-1)
    lat = np.broadcast_to(inv((Y0 - (np.arange(H) + 0.5)) / K)[:, None], (H, W)); lon = np.broadcast_to(LON0 + (np.arange(W) + 0.5) * DEG, (H, W))
    white = et.min(-1) > 205; hgt = np.where(white, 0.5, hgt); hgt[(et[..., 2] > et[..., 0] + 8) & ~white] = 0.05; hgt = np.where(land & ~inner0, np.minimum(hgt, cv2.erode(hgt.astype(np.float32), np.ones((3, 3), np.uint8)) + 0.18), hgt)
    X, Y = np.meshgrid(np.arange(W, dtype=float), np.arange(H, dtype=float)); n = fbm(X / 9, Y / 9, 5, 4) - 0.5; n2 = fbm(X / 3.4, Y / 3.4, 12, 3) - 0.5
    r, g, b = [cv2.GaussianBlur(bm[..., k], (0, 0), 0.7) for k in range(3)]; lum = (r + g + b) / 3; red = r / (g + 4); lit_ = np.abs(lat)
    big = fbm(X / 14 + 5, Y / 14, 21, 4) - 0.5; v = lum + big * 34 + n2 * 14; bio = np.full((H, W), NAMES.index("prato"))
    def put(m, name): bio[m] = NAMES.index(name)
    put(v < 43, "bosco"); put((v < 42) & (lit_ < 23), "giungla"); la = lat + big * 16 + n * 5; put((v < 56) & (la > 53), "taiga")
    put((v >= 62) & (red > 1.02), "steppa"); put((v >= 74) & (la < 53), "steppa"); put((v >= 101) & (r - b > 26) & (hgt < 0.72), "deserto"); put((red > 1.24) & (lum > 52) & (idx == R["oceania"]), "rosso")
    put((v >= 66) & (la > 55), "tundra"); put((lat > 68.5 + n * 6), "tundra")
    snow = np.minimum(np.minimum(r, g), b) + n * 50 > 136; put(snow & (lat > 56), "neve"); put((lat > 60) & (lon < -18) & (lon > -58) & (lat > 60) & white, "neve")
    # luce radente da nord-ovest dal rilievo
    L = rl.mean(-1); rel = L - cv2.GaussianBlur(L, (0, 0), 3.0); rel = np.clip(rel / 16, -1.2, 1.2); tone = 2.1 + rel * 1.1 + big * 2.6 + (hgt - 0.25) * 0.8 + bay * 0.22
    tone[bio == NAMES.index("neve")] += 1.1; tone[bio == NAMES.index("deserto")] += 0.2
    q = np.clip(np.round(tone), 0, 4).astype(int); o = np.zeros((H, W, 3)); pal = np.stack([PAL[k] for k in NAMES]); o = pal[bio, q].copy()
    rng = np.random.default_rng(7); inner = cv2.erode(land.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
    # --- figurine: montagne, conifere, chiome, dune (da nord a sud, così quelle davanti coprono) ---
    rug = cv2.GaussianBlur(np.where(inner, rough, 3.0), (0, 0), 1.1).astype(float); mount = np.clip((hgt - 0.34) * 2.6, 0, 1) * 0.50 + np.clip((rug - 5.0) / 6, 0, 1) * 0.55 * np.clip((hgt - 0.22) * 6, 0, 1); mount[(bio == NAMES.index("neve")) & (lon < -18) & (lon > -60)] = 0
    used = np.zeros((H, W), bool); items = []
    order = rng.permutation(H * W); 
    for p in order:
        y, x = divmod(int(p), W)
        if not inner[y, x] or mount[y, x] < 0.50: continue
        s = 2 + int(np.clip((mount[y, x] - 0.50) * 6.5 + rng.random() * 0.9, 0, 4)); a, bb = s, max(2, s - 1)
        if used[max(0, y - bb):y + bb, max(0, x - a):x + a + 1].any() : continue
        used[max(0, y - s // 2):y + s // 2 + 1, max(0, x - s + 1):x + s] = True; items.append((y, x, "m", s))
    for p in order:
        y, x = divmod(int(p), W); k = NAMES[bio[y, x]]
        if not inner[y, x] or used[max(0, y - 1):y + 2, max(0, x - 1):x + 2].any(): continue
        thick = np.clip(0.42 - big[y, x] * 2.2, 0.04, 0.8)
        if k == "taiga" and rng.random() < thick * 0.62: items.append((y, x, "c", 0)); used[max(0, y - 2):y + 1, x - 1:x + 2] = True
        elif k in ("bosco", "giungla") and rng.random() < thick * 0.75: items.append((y, x, "t", k)); used[y - 1:y + 2, x - 1:x + 2] = True
        elif k in ("deserto", "rosso") and rng.random() < 0.05: items.append((y, x, "d", k)); used[y - 2:y + 3, x - 4:x + 5] = True
    for lo, la, sz in ((142.9, 33.4, 5), (145.6, 36.6, 3), (147.2, 45.2, 3), (138, 33.4, 2)):       # il Fuji e gli altri monti del Giappone
        x, y = xy(lo, la); items.append((int(y), int(x), "m" if sz < 5 else "f", sz))
    def px(y, x, c, need=True):
        if 0 <= y < H and 0 <= x < W and (land[y, x] or not need): o[y, x] = c
    for y, x, t, s in sorted(items, key=lambda i: (i[0], i[1])):
        P = pal[bio[y, x]]
        if t in "mf":
            rk = PAL["roccia"]; cold = t == "f" or abs(lat[y, x]) > 52 or hgt[y, x] > 0.72; cap = (s + 1) // 2 if cold else (1 if s >= 5 else 0)
            for i in range(s):                               # i = riga dalla cima
                j = int(round(i * 1.0)); yy = y - s // 2 + i
                for dx in range(-j, j + 1):
                    edge = dx == j and j > 0; lit = dx < 0 or (dx == 0 and i % 2 == 0)
                    c = rk[3 if lit and dx > -j else 4 if lit else 1 if not edge else 0]
                    if i < cap or (i == cap and cap and (dx + i) % 2 == 0): c = PAL["neve"][4 if lit else 2]
                    px(yy, x + dx, c)
        elif t == "c": px(y - 2, x, P[3]); px(y - 1, x, P[2]); px(y, x, P[1]); px(y, x - 1, P[2]); px(y, x + 1, P[0]); px(y - 1, x + 1, P[0])
        elif t == "t": px(y - 1, x, P[4]); px(y - 1, x + 1, P[3]); px(y, x, P[2]); px(y, x + 1, P[1]); px(y + 1, x, P[0]); px(y + 1, x + 1, P[0])
        else:
            for dx, dy, c in ((-3, 0, 4), (-2, -1, 4), (-1, -1, 4), (0, -1, 3), (1, 0, 3), (2, 0, 3), (-1, 0, 1), (0, 0, 1), (1, 1, 1), (2, 1, 1)): px(y + dy, x + dx, P[c])
    # --- mare: fondale a gradini, secche chiare attorno alle coste ---
    dist = cv2.distanceTransform((~land).astype(np.uint8), cv2.DIST_L2, 5); depth = cv2.GaussianBlur(et[..., 0] * 0.6 + et[..., 1] * 0.4, (0, 0), 1.6)
    raw, _ = sample(os.path.join(d, "etopo1.jpg")); dp = cv2.GaussianBlur(raw[..., 1] * 0.75 + raw[..., 0] * 0.25, (0, 0), 1.8); dp[land] = 120; dp = np.clip((dp - 70) / 150, 0, 1)
    sea_v = np.clip(dp * 0.72 + np.clip(1 - dist / 7, 0, 1) * 0.42 + n * 0.12, 0, 1); SEA = np.array([hx(c) for c in "#0e2a4e #123661 #174474 #1f5688 #2c6f9e #4590b4 #70b4c4".split()]); t = sea_v * 5.6 + bay * 0.34
    si = np.clip(np.round(t), 0, 6).astype(int); o[~land] = SEA[si][~land]
    # --- coste: orlo chiaro a nord-ovest, scarpata scura a sud, ombra sul mare ---
    up = lambda a, dy, dx: np.roll(np.roll(a, dy, 0), dx, 1)
    south = land & ~up(land, -1, 0); north = land & ~up(land, 1, 0); west = land & ~up(land, 0, 1) & ~south; east = land & ~up(land, 0, -1) & ~north
    big = cv2.dilate(inner.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    o[north | west] = o[north | west] * 0.55 + hx("#f6e8b8") * 0.45; o[(south | east) & big] = o[(south | east) & big] * 0.52 + hx("#3a2a30") * 0.10
    cliff = ~land & up(land, 1, 0); o[cliff] = hx("#0a1c34"); sh = ~land & ~cliff & (up(land, 1, 1) | up(land, 2, 0)); o[sh] = o[sh] * 0.62
    ring = ~land & ~cliff & ~sh & (dist < 1.6); o[ring] = o[ring] * 0.45 + hx("#9adcd8") * 0.55
    # --- laghi grandi ---
    lake = np.zeros((H, W), bool); yy, xx = np.mgrid[0:H, 0:W]
    for lo, la, rx, ry, tilt in LAKES:
        cx, cy = xy(lo, la); a = math.radians(tilt); dx, dy = xx + 0.5 - cx, yy + 0.5 - cy; lake |= ((dx * math.cos(a) + dy * math.sin(a)) / rx) ** 2 + ((dy * math.cos(a) - dx * math.sin(a)) / ry) ** 2 < 1
    lake &= land; o[lake] = hx("#2c6f9e"); o[lake & ~up(lake, 1, 0)] = hx("#123661"); low = land & ~lake & up(lake, -1, 0); o[low] = o[low] * 0.6 + hx("#9adcd8") * 0.4
    # --- segni per lo shader ---
    diff = np.zeros((H, W), bool); 
    for dy, dx in ((-1, 0), (0, -1)): z = up(idx, dy, dx); diff |= land & (z > 0) & (z != idx)
    edge = np.zeros((H, W), bool)
    for dy, dx in ((-1, 0), (0, -1), (1, 0), (0, 1)): edge |= land & (up(idx, dy, dx) != idx)
    flags = diff * 1 + edge * 2
    cities = []
    for name, reg, lo, la in CITIES:
        cx, cy = xy(lo, la); cx, cy = int(cx), int(cy); best = min(((y, x) for y in range(max(0, cy - 5), min(H, cy + 6)) for x in range(max(0, cx - 5), min(W, cx + 6)) if idx[y, x] == R[reg]), key=lambda p: (p[0] - cy) ** 2 + (p[1] - cx) ** 2, default=None)
        if best is None: print("città fuori:", name); continue
        cities.append([reg, best[1], best[0]]); y, x = best
        for _ in range(9):
            yy, xx = y + int(rng.normal() * 1.6), (x + int(rng.normal() * 2.2)) % W
            if 0 <= yy < H and land[yy, xx]: flags[yy, xx] |= 4
        flags[y, x] |= 4
    data = np.dstack([idx, flags, np.clip(dist * 16, 0, 255)]).astype(np.uint8)
    return o, data, cities, idx

CITIES = [(n, r, lo, la) for r, l in {
    "nord_america": [("New York", -74, 41), ("Los Angeles", -118, 34.3), ("Chicago", -88, 41.8), ("Vancouver", -122, 49.5), ("Messico", -99, 19.6), ("Houston", -96, 30.5), ("Toronto", -79.6, 44.5), ("Anchorage", -150, 61.8)],
    "sud_america": [("Rio", -43.6, -22.4), ("Buenos Aires", -59.5, -35), ("Lima", -76.4, -12), ("Bogotà", -74, 4.7), ("Santiago", -70.6, -33.5), ("Manaus", -60, -3.5), ("Caracas", -67, 10)],
    "europa": [("Parigi", 2.3, 48.8), ("Londra", -1, 52), ("Roma", 12.6, 42.2), ("Berlino", 13.4, 52.5), ("Madrid", -3.7, 40.4), ("Mosca", 37.6, 55.7), ("Stoccolma", 17, 59.6), ("Atene", 22.4, 39)],
    "africa": [("Il Cairo", 31, 29.6), ("Lagos", 4, 7.4), ("Nairobi", 36.8, -1.3), ("Città del Capo", 19.4, -33), ("Casablanca", -7, 33), ("Kinshasa", 16, -4.4), ("Dakar", -16, 14.7), ("Johannesburg", 28, -26.2)],
    "medio_oriente": [("Istanbul", 30, 40.6), ("Baghdad", 44.4, 33.3), ("Teheran", 51.4, 35.7), ("Riad", 46.7, 24.7), ("Dubai", 55, 24.4), ("Sana'a", 44.4, 15.6)],
    "asia": [("Pechino", 116, 40), ("Shanghai", 120, 31), ("Hong Kong", 113.6, 23.4), ("Seul", 127.3, 37), ("Delhi", 77.2, 28.6), ("Mumbai", 73.6, 19), ("Bangkok", 100.8, 14.4), ("Giacarta", 107, -6.8), ("Manila", 121, 15), ("Novosibirsk", 83, 55), ("Vladivostok", 132.5, 44)],
    "giappone": [("Tokyo", 144.2, 34.6), ("Osaka", 138.2, 32), ("Sapporo", 147.4, 45), ("Fukuoka", 131.2, 29.4)],
    "oceania": [("Sydney", 150.4, -33.6), ("Perth", 116.4, -31.8), ("Melbourne", 145, -37.4), ("Darwin", 131.4, -13), ("Auckland", 175.2, -37.4), ("Port Moresby", 146, -7.4)]}.items() for n, lo, la in l]
ANCHORS = {"nord_america": (-101, 44), "sud_america": (-56, -11), "europa": (17, 51.5), "africa": (19, 9), "medio_oriente": (46.5, 27), "asia": (100, 43), "giappone": (142.8, 35.6), "oceania": (134, -25)}

if __name__ == "__main__":
    geo, out = sys.argv[1], sys.argv[2]; os.makedirs(out, exist_ok=True); o, data, cities, idx = paint(geo)
    cv2.imwrite(os.path.join(out, "mondo.png"), np.clip(o, 0, 255).astype(np.uint8)[..., ::-1]); cv2.imwrite(os.path.join(out, "regioni.png"), data[..., ::-1])
    anc = {}
    for k, (lo, la) in ANCHORS.items():
        x, y = xy(lo, la); yy, xx = np.nonzero(idx == R[k]); i = np.argmin((yy - y) ** 2 + (xx - x) ** 2); anc[k] = [int(xx[i]), int(yy[i])]
    json.dump(dict(size=[W, H], lon0=LON0, top=Y0 / K, regions=REG[1:], anchors=anc, cities=cities), open(os.path.join(out, "mondo.json"), "w"), ensure_ascii=False)
    print(W, H, {n: int((idx == i).sum()) for i, n in enumerate(REG)}, anc)
