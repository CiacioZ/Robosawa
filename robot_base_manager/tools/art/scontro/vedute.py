#!/usr/bin/env python3
"""vedute.py - Le otto cartoline delle regioni (una per riquadro, nell'ordine di mondo.py).   python3 vedute.py out/"""
import os, sys, math
import numpy as np, cv2, cairo
from backdrop import hx
W, H = 112, 48
BAY = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16 - 0.47; bay = np.tile(BAY, (H // 4, W // 4))
class Card:
    def __init__(s, sky, horizon=36):
        cols = np.array([hx(c) for c in sky.split()]); n = len(cols); t = np.clip(np.arange(H)[:, None] / horizon, 0, 1) * (n - 1) + bay * 0.62; s.a = cols[np.clip(np.round(t), 0, n - 1).astype(int)].astype(np.uint8); s.rng = np.random.default_rng(5)
    def shape(s, draw, col):
        srf = cairo.ImageSurface(cairo.FORMAT_A8, W, H); c = cairo.Context(srf); c.set_antialias(cairo.ANTIALIAS_NONE); draw(c); c.fill(); srf.flush(); m = np.frombuffer(srf.get_data(), np.uint8).reshape(H, srf.get_stride())[:, :W] > 127; s.a[m] = hx(col); return m
    def poly(s, pts, col): return s.shape(lambda c: [c.move_to(*pts[0])] + [c.line_to(*p) for p in pts[1:]], col)
    def disc(s, x, y, r, col): Y, X = np.mgrid[0:H, 0:W]; m = (X + 0.5 - x) ** 2 + (Y + 0.5 - y) ** 2 < r * r; s.a[m] = hx(col); return m
    def box(s, x, y, w, h, col): s.a[max(0, y):max(0, y + h), max(0, x):max(0, x + w)] = hx(col)
    def dot(s, x, y, col):
        if 0 <= x < W and 0 <= y < H: s.a[int(y), int(x)] = hx(col)
    def line(s, x0, y0, x1, y1, col):
        n = int(max(abs(x1 - x0), abs(y1 - y0), 1))
        for i in range(n + 1): s.dot(round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n), col)
    def tower(s, x, y, w, base, lit, dark, win=None, dens=0.5):
        s.box(x, y, w, base - y, dark); s.box(x, y, max(1, w // 3), base - y, lit)
        if win:
            for yy in range(y + 2, base - 1, 2):
                for xx in range(x + 1, x + w - 1, 2):
                    if s.rng.random() < dens: s.dot(xx, yy, win)
    def hills(s, y, amp, seed, col, light=None, f=1.0):
        r = np.random.default_rng(seed); p = r.uniform(0, 6.28, 4); x = np.arange(W); h = y + amp * (np.sin(x * 0.05 * f + p[0]) * 0.6 + np.sin(x * 0.13 * f + p[1]) * 0.3 + np.sin(x * 0.31 * f + p[2]) * 0.12)
        for i in range(W):
            k = int(round(h[i])); s.a[k:, i] = hx(col)
            if light and 0 <= k < H: s.a[k, i] = hx(light)
        return h
    def water(s, y, cols, glint, x=None):
        cs = [hx(c) for c in cols.split()]; n = len(cs)
        for yy in range(y, H): t = np.clip((yy - y) / (H - y) * (n - 1) + bay[yy] * 0.9, 0, n - 1); s.a[yy] = np.array(cs)[np.round(t).astype(int)]
        for _ in range(34):
            yy = int(s.rng.integers(y + 1, H)); xx = int(s.rng.normal(x, 5 + (yy - y) * 0.8)) if x is not None else int(s.rng.integers(0, W)); s.line(xx, yy, xx + int(s.rng.integers(1, 4)), yy, glint)
    def cloud(s, x, y, n, hi, lo):
        keep = s.a[y + 1:].copy()
        for k in range(n):
            u = (k - (n - 1) / 2) * 3.4; r = (4.4 if k % 2 else 3.0) * (1 - abs(u) / (n * 2.4)); s.shape(lambda c: c.arc(x + u, y - r * 0.4, r, 0, 7), hi)
        s.a[y + 1:] = keep; w = n * 1.8 + 1; s.box(int(x - w), int(y), int(2 * w), 1, lo)

def america():
    c = Card("#1c2450 #3a3470 #7a4478 #c85a62 #f08a4e #ffc46a", 32); c.disc(26, 27, 7, "#ffe9a8"); c.cloud(84, 9, 6, "#e88a7a", "#a85a74"); c.cloud(50, 14, 5, "#f0a07a", "#b8627a")
    for x, y, w in ((2, 22, 7), (9, 25, 6), (32, 24, 6), (38, 18, 6), (46, 21, 7), (54, 12, 7), (64, 19, 6), (70, 23, 8), (79, 16, 6), (86, 22, 7), (95, 20, 6), (102, 25, 8)): c.tower(x, y, w, 36, "#8a4a6a", "#4a2e58")
    for x, y, w in ((14, 23, 7), (41, 21, 5), (58, 16, 8), (73, 20, 7), (90, 24, 6)): c.tower(x, y, w, 36, "#5a3a62", "#2a2244", "#ffd27a", 0.55)
    c.poly([(58, 16), (62, 9), (66, 16)], "#3a2a50"); c.line(62, 4, 62, 9, "#3a2a50"); c.line(76, 14, 76, 20, "#2a2244")
    c.water(36, "#6a3f6c #3a3264 #1e2450", "#ffb46a", 26)
    for x in (8, 60, 112): pass
    c.box(0, 40, W, 1, "#141a34"); c.box(0, 41, W, 1, "#8a4a5a")                               # il ponte
    for x in (22, 78):
        c.box(x, 26, 2, 21, "#141a34"); c.box(x + 4, 26, 2, 21, "#141a34"); c.box(x, 26, 6, 1, "#8a4a5a"); c.box(x, 32, 6, 1, "#141a34")
    for x in range(W):
        u = (x - 53) / 28; y = 27 + 12 * u * u if abs(u) < 1 else 27 + (abs(x - 53) - 28) * 0.5
        if y < 40: c.dot(x, y, "#141a34"); [c.dot(x, k, "#2a2a50") for k in range(int(y) + 1, 40)] if x % 4 == 0 else None
    return c.a
def brasile():
    c = Card("#3a8ad0 #6ab4e4 #a4d8ec #f8e0b8 #ffc890", 30); c.cloud(20, 9, 6, "#ffffff", "#c4dcec"); c.cloud(92, 13, 5, "#fff4e4", "#e8c8b4"); c.hills(28, 5, 3, "#6a94b4", "#86acc4")
    c.poly([(48, 34), (52, 22), (57, 12), (62, 8), (67, 9), (71, 15), (75, 25), (80, 34)], "#5a5264"); c.poly([(48, 34), (52, 22), (57, 12), (62, 8), (63, 14), (60, 24), (61, 34)], "#a08478"); c.poly([(44, 34), (52, 29), (64, 30), (76, 28), (86, 34)], "#2c6a3c"); c.line(52, 29, 60, 29, "#58984a")
    c.poly([(78, 34), (84, 25), (91, 22), (99, 26), (104, 34)], "#3e5a4e"); c.poly([(78, 34), (84, 25), (90, 22), (89, 34)], "#6a8a5c"); c.line(65, 9, 91, 22, "#20283a"); c.box(77, 16, 3, 2, "#d82e18")   # la funivia
    c.water(34, "#58b8c8 #2c8cb0 #1c6494", "#c8f0ec"); c.poly([(0, 48), (0, 40), (14, 41), (30, 44), (44, 48)], "#e8c88a"); c.line(0, 40, 14, 41, "#fff0c4")
    for i, x in enumerate(range(2, 40, 5)): c.tower(x, 27 + (i * 7) % 5, 4, 42 + x // 14, "#f8f0e0", "#b8b0b8", "#7a8aa0", 0.4)
    for x, y in ((98, 44), (106, 47)):
        c.line(x, y + 4, x + 2, y - 14, "#5a3a2a"); c.line(x + 1, y + 4, x + 3, y - 14, "#7a5638")
        for a in range(0, 360, 45): dx, dy = math.cos(math.radians(a)) * 8, math.sin(math.radians(a)) * 4; c.line(x + 2, y - 14, x + 2 + dx * 0.6, y - 15 + dy * 0.6, "#4a9a48"); c.line(x + 2 + dx * 0.6, y - 15 + dy * 0.6, x + 2 + dx, y - 12 + dy, "#1e5a38")
    return c.a
def europa():
    c = Card("#2a2a5c #54407c #9a5a8c #e08a80 #ffc48c", 34); c.disc(84, 25, 6, "#fff0b4"); c.cloud(24, 12, 7, "#d88a98", "#8a5a8c"); c.cloud(94, 9, 5, "#c07c9a", "#7a5288")
    for x, y, w in ((0, 31, 12), (12, 29, 9), (68, 30, 10), (78, 32, 12), (90, 29, 9), (99, 31, 13)): c.tower(x, y, w, 40, "#a86a80", "#6a4a72"); c.poly([(x, y), (x + 2, y - 3), (x + w - 2, y - 3), (x + w, y)], "#4a3a66")
    ink, mid = "#2a1e3c", "#8a5248"                                                         # la torre di ferro
    for y in range(3, 41):
        t = (y - 3) / 37; w = 0.6 + 10.5 * t ** 2.3
        if y > 32: arch = math.sqrt(max(0, 1 - ((40 - y) / 8) ** 2)) * 6.5
        else: arch = 0
        for x in range(int(48 - w), int(48 + w) + 1):
            if abs(x - 48) < arch: continue
            inner = w > 3.2 and abs(x - 48) < w - 2.2 and y <= 32
            if inner and (x + y) % 3 and (x - y) % 3: continue
            c.dot(x, y, mid if x < 48 - w * 0.3 else ink)
    c.box(44, 21, 9, 1, ink); c.box(41, 31, 15, 2, ink); c.line(41, 31, 47, 31, mid); c.line(48, 0, 48, 3, ink)
    for x, y, w in ((-2, 37, 13), (11, 35, 11), (22, 38, 12), (64, 38, 11), (75, 36, 12), (87, 38, 11), (98, 35, 14)):
        c.tower(x, y, w, 48, "#d8a08a", "#8a5a72", "#ffe08a", 0.4); c.poly([(x, y), (x + 2, y - 4), (x + w - 2, y - 4), (x + w, y)], "#3e4470"); c.line(max(x, 0) + 2, y - 4, x + w - 3, y - 4, "#7a84b0"); c.box(x + w - 4, y - 6, 2, 3, "#a85a50")
    c.poly([(34, 48), (38, 41), (58, 41), (62, 48)], "#5a7a4a"); c.poly([(45, 48), (47, 41), (49, 41), (51, 48)], "#e8c89a"); return c.a
def africa():
    c = Card("#7a2a3c #c04a3a #e87a38 #ffa840 #ffd468", 32); c.disc(74, 20, 11, "#fff2b0"); c.cloud(100, 9, 5, "#ffb060", "#c85a40")
    c.poly([(0, 33), (10, 24), (20, 15), (26, 13), (34, 13), (42, 19), (54, 28), (62, 33)], "#7a4a5c"); c.poly([(20, 15), (26, 13), (34, 13), (39, 17), (34, 17), (32, 20), (29, 17), (26, 21), (23, 17), (19, 18)], "#ffeede"); c.poly([(30, 13), (34, 13), (42, 19), (54, 28), (62, 33), (40, 33)], "#5c3650"); c.poly([(31, 13), (34, 13), (39, 17), (34, 17)], "#d8b4b4")
    c.hills(33, 1.4, 8, "#c8823a", "#f0b050"); c.hills(37, 1.4, 4, "#9a5a2c", "#d08a3c"); c.hills(43, 1.8, 9, "#5a301e", "#8a4c26")
    def acacia(x, y, s):
        c.line(x, y, x - 1, y - 6 * s, "#2c1a1c"); c.line(x + 1, y, x, y - 5 * s, "#2c1a1c"); c.line(x - 1, y - 6 * s, x - 5 * s, y - 9 * s, "#2c1a1c"); c.line(x, y - 5 * s, x + 5 * s, y - 9 * s, "#2c1a1c")
        for dx, dy, r in ((-6, -10, 4), (0, -11.5, 5), (6, -10, 4), (3, -12, 4), (-3, -12, 4)): c.shape(lambda q: (q.save(), q.translate(x + dx * s, y + dy * s), q.scale(1.5, 0.55), q.arc(0, 0, r * s, 0, 7), q.restore()), "#2e3a22")
        c.line(x - 8 * s, y - 12.6 * s, x + 6 * s, y - 13.6 * s, "#7a7a34")
    acacia(94, 45, 1.7); acacia(50, 39, 0.8)
    def giraffa(x, y, f=1):
        k = "#3a1f1c"; [c.line(x + d * f, y, x + d * f, y - 6, k) for d in (0, 1, 5, 6)]; c.box(x if f > 0 else x - 6, y - 9, 7, 4, k); c.line(x + 6 * f, y - 8, x + 9 * f, y - 17, k); c.line(x + 7 * f, y - 8, x + 10 * f, y - 17, k); c.line(x + 9 * f, y - 17, x + 12 * f, y - 16, k); c.dot(x + 9 * f, y - 19, k); c.dot(x + 9 * f, y - 18, k); [c.dot(x + dx * f, y + dy, "#c8803a") for dx, dy in ((2, -8), (4, -7), (7, -11), (8, -14))]
    giraffa(66, 40); giraffa(20, 42, -1); return c.a
def oriente():
    c = Card("#0e1a3c #1c3468 #2c5a8c #5a8ca0 #e0b484", 32)
    for _ in range(34): c.dot(c.rng.integers(0, W), c.rng.integers(0, 18), ["#ffffff", "#a4c4e4", "#6a8cc0"][c.rng.integers(0, 3)])
    c.disc(90, 10, 7, "#fff4d0"); sky = c.a[4, 60].copy(); Y, X = np.mgrid[0:H, 0:W]; m = ((X + 0.5 - 93.5) ** 2 + (Y + 0.5 - 8.5) ** 2 < 36) & ((X + 0.5 - 90) ** 2 + (Y + 0.5 - 10) ** 2 < 49); c.a[m] = hx("#14244c")
    c.hills(31, 2.5, 4, "#7a6a80", "#b89a94")
    def dome(x, y, r, a, b, base):
        c.box(int(x - r), int(y), int(2 * r), base - int(y), b); c.box(int(x - r), int(y), max(1, int(r * 0.7)), base - int(y), a)
        c.shape(lambda q: (q.move_to(x - r, y), q.curve_to(x - r * 1.35, y - r * 1.0, x - r * 0.3, y - r * 1.2, x, y - r * 1.9), q.curve_to(x + r * 0.3, y - r * 1.2, x + r * 1.35, y - r, x + r, y)), "#1f7a8c"); c.shape(lambda q: (q.move_to(x - r, y), q.curve_to(x - r * 1.35, y - r, x - r * 0.3, y - r * 1.2, x, y - r * 1.9), q.line_to(x - r * 0.35, y)), "#58c4c0"); c.line(x, y - r * 1.9 - 3, x, y - r * 1.9, "#ffd75b")
    def minaret(x, y, base): c.box(x, y, 3, base - y, "#a87a5c"); c.box(x, y, 1, base - y, "#f0cc98"); c.box(x - 1, y + 6, 5, 1, "#f0cc98"); c.poly([(x - 0.5, y), (x + 1.5, y - 5), (x + 3.5, y)], "#1f7a8c"); c.dot(x + 1, y - 6, "#ffd75b"); c.dot(x + 1, y + 3, "#3a2a3c")
    minaret(24, 15, 40); minaret(66, 15, 40); dome(34, 30, 5, "#e8c08c", "#a07060", 40); dome(58, 30, 5, "#e8c08c", "#a07060", 40); dome(46, 26, 9, "#f4d4a0", "#b48464", 40)
    for x in (32, 43, 46, 49, 56): c.box(x, 35, 2, 5, "#3a2a3c"); c.dot(x, 34, "#3a2a3c")
    c.box(28, 40, 40, 1, "#7a5650"); c.hills(39, 2.2, 12, "#c88a50", "#ffd89a"); c.hills(43, 2.4, 3, "#8a5440", "#d89a5c")
    for x in (82, 91, 100):                                                                 # carovana
        k = "#3a2230"; c.box(x, 39, 5, 2, k); c.dot(x + 1, 38, k); c.dot(x + 3, 38, k); c.line(x, 41, x, 43, k); c.line(x + 4, 41, x + 4, 43, k); c.line(x + 5, 39, x + 6, 36, k); c.dot(x + 7, 36, k)
    return c.a
def asia():
    c = Card("#5aa0c4 #94c8cc #d4e4c4 #f8e4b0", 28); c.cloud(16, 8, 5, "#ffffff", "#b4d0d0")
    for y, a, s, col, li in ((20, 7, 21, "#8cb4b4", "#b4d4c8"), (26, 7, 5, "#5a8c84", "#88b498"), (33, 6, 14, "#2f6a54", "#62a066")): c.hills(y, a, s, col, li, 1.7)
    pts = [(0, 41), (12, 36), (24, 38), (36, 32), (50, 33), (62, 27), (74, 26), (84, 20)]                      # la muraglia
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        for i in range(x1 - x0): y = round(y0 + (y1 - y0) * i / (x1 - x0)); x = x0 + i; c.box(x, y, 1, 4, "#a08468"); c.dot(x, y, "#e8d0a0"); c.dot(x, y + 4, "#4a3a3c"); c.dot(x, y - 1, "#e8d0a0") if x % 2 else None
    for x, y in ((12, 36), (36, 32), (62, 27)): c.box(x - 3, y - 6, 7, 10, "#8a6c58"); c.box(x - 3, y - 6, 3, 10, "#dcc090"); c.box(x - 4, y - 7, 9, 1, "#5a4440"); c.dot(x + 1, y - 3, "#3a2a30"); c.dot(x - 1, y - 3, "#3a2a30")
    x, y = 96, 40
    for k in range(5):                                                                       # la pagoda
        w = 9 - k * 1.3; yy = y - k * 6; c.box(int(x - w + 2), yy - 4, int(2 * w - 4), 4, "#8a2a24"); c.box(int(x - w + 2), yy - 4, 2, 4, "#d8583c"); c.poly([(x - w - 1.5, yy - 3), (x - w + 1, yy - 5), (x - w * 0.55, yy - 7), (x + w * 0.55, yy - 7), (x + w - 1, yy - 5), (x + w + 1.5, yy - 3)], "#24404c"); c.line(x - w, yy - 4, x - 1, yy - 4, "#5a8c94"); c.dot(x, yy - 2, "#ffd75b")
    c.line(x, y - 36, x, y - 30, "#ffd75b"); c.hills(42, 2.0, 6, "#1c4a40", "#3e7a50"); 
    for q in range(3, 82, 9): c.poly([(q, 46), (q + 3, 38 + q % 4), (q + 6, 46)], "#143a34"); c.line(q + 1, 44, q + 3, 39 + q % 4, "#3e7a50")
    return c.a
def giappone():
    c = Card("#3a6cb4 #7a9cd4 #d8a8c8 #ffc8b0 #ffe4c0", 32); c.disc(26, 15, 8, "#e8402c"); c.cloud(84, 9, 6, "#ffe8e4", "#d0a4c0")
    c.poly([(20, 34), (36, 24), (46, 14), (52, 9), (60, 9), (66, 14), (76, 24), (94, 34)], "#4a5a94"); c.poly([(20, 34), (36, 24), (46, 14), (52, 9), (55, 9), (54, 22), (50, 34)], "#7484b8")
    c.poly([(46, 14), (52, 9), (60, 9), (66, 14), (69, 17), (65, 17), (63, 21), (60, 17), (57, 22), (54, 17), (50, 21), (48, 17), (43, 17)], "#ffffff"); c.poly([(57, 9), (60, 9), (66, 14), (69, 17), (65, 17), (63, 21), (60, 17)], "#c4d0ec")
    for x, y, w in ((74, 27, 4), (79, 24, 4), (84, 28, 5), (90, 25, 4), (95, 29, 5), (101, 26, 4), (106, 29, 6)): c.tower(x, y, w, 35, "#a08cb8", "#5c5484", "#ffe8a0", 0.35)
    c.water(35, "#a4a0c8 #5c80b8 #34589c", "#ffe4d0", 28)
    r, d = "#e03a20", "#8a1c1c"                                                               # il torii
    for x in (18, 34): c.box(x, 24, 3, 20, r); c.box(x + 2, 24, 1, 20, d); c.box(x - 1, 42, 5, 2, "#2a2230")
    c.box(15, 27, 25, 2, r); c.box(15, 28, 25, 1, d); c.poly([(10, 19), (14, 21), (41, 21), (45, 19), (44, 23), (11, 23)], r); c.line(11, 23, 43, 23, d); c.poly([(9, 17), (14, 20), (41, 20), (46, 17), (45, 20), (41, 21.5), (14, 21.5), (10, 20)], "#2a2238"); c.box(26, 23, 3, 4, "#ffd75b")
    c.line(112, 6, 88, 12, "#4a2a34"); c.line(104, 8, 98, 16, "#4a2a34"); c.line(112, 7, 92, 11, "#4a2a34")
    for _ in range(120):
        t = c.rng.random(); x = 112 - 26 * t + c.rng.normal() * 3; y = 6 + 7 * t + c.rng.normal() * 3; c.dot(x, y, ["#ffd4e0", "#f8a0bc", "#d8708c", "#fff4f4"][c.rng.integers(0, 4)])
    for _ in range(12): c.dot(c.rng.integers(60, W), c.rng.integers(16, 46), "#ffb8cc")
    return c.a
def oceania():
    c = Card("#1c78c8 #3c9ce0 #7cc8ec #c4ecf0", 34); c.cloud(70, 8, 7, "#ffffff", "#b8dcec"); c.cloud(30, 13, 5, "#ffffff", "#b8dcec"); c.hills(33, 2, 7, "#4a8a78", "#78b48c")
    ink, st = "#33425c", "#7a8ca8"                                                             # il ponte ad arco
    for x in range(56, 112):
        u = (x - 86) / 26
        if abs(u) <= 1:
            y = 13 + 17 * u * u; c.dot(x, y, st); c.dot(x, y + 1, ink); y2 = 16.5 + 17 * u * u; c.dot(x, min(y2, 31), ink); [c.dot(x, k, ink) for k in range(int(y) + 1, 30)] if x % 4 == 0 else None
    c.box(50, 29, 62, 1, st); c.box(50, 30, 62, 2, ink)
    for x in (58, 110): c.box(x - 1, 23, 5, 15, "#c8b490"); c.box(x + 2, 23, 2, 15, "#8a7868")
    c.water(36, "#2c9cc0 #1c78ac #125890", "#c8f4f4"); c.box(4, 35, 48, 4, "#b89a84"); c.box(4, 35, 48, 1, "#ecd4b8"); c.box(4, 39, 48, 1, "#12406c")
    def vela(x, y, s, f=1):
        P = lambda a, b: (x + a * s * f, y - b * s); c.shape(lambda q: (q.move_to(*P(0, 0)), q.curve_to(*P(0.5, 9), *P(4, 14), *P(10, 17)), q.curve_to(*P(8.5, 9), *P(9.5, 4), *P(11, 0))), "#a8b4c8"); c.shape(lambda q: (q.move_to(*P(0, 0)), q.curve_to(*P(0.5, 9), *P(4, 14), *P(10, 17)), q.curve_to(*P(6, 11), *P(5.5, 5), *P(6, 0))), "#ffffff")
    vela(40, 35, 0.62, -1); vela(8, 35, 0.72); vela(15, 35, 1.0); vela(25, 35, 1.22); 
    for x, y in ((70, 41), (88, 44)): c.poly([(x, y), (x, y - 7), (x + 5, y)], "#ffffff"); c.poly([(x - 1, y), (x - 1, y - 5), (x - 4, y)], "#f0b050"); c.box(x - 4, y, 9, 1, "#8a2a24")
    return c.a
if __name__ == "__main__":
    a = np.hstack([f() for f in (america, brasile, europa, africa, oriente, asia, giappone, oceania)]); os.makedirs(sys.argv[1], exist_ok=True); cv2.imwrite(os.path.join(sys.argv[1], "vedute.png"), a[..., ::-1])
    b = np.vstack([np.hstack([a[:, i * W:(i + 1) * W] for i in r]) for r in ((0, 1), (2, 3), (4, 5), (6, 7))]); cv2.imwrite("anteprima_mappa.png", cv2.resize(b[..., ::-1], None, fx=7, fy=7, interpolation=cv2.INTER_NEAREST))
