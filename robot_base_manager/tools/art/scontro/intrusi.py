"""intrusi.py - Le incursioni nella base: gli intrusi (ragno, incursore, ariete), la trivella con cui bucano la parete,
le porte blindate e le torrette dei corridoi.
    python3 intrusi.py ../../../assets/art      scrive base/incursioni/*.png e la sezione "raids" di art.json
    python3 intrusi.py                          solo un'anteprima: anteprima_intrusi.png"""
import json, os, sys
import numpy as np
from PIL import Image, ImageDraw
from engine import *
from kit import at, ik, chain, unit

NF = 4                                              # fotogrammi per azione
AZIONI = ['cammina', 'spara', 'lavora']
TIPI = ['ragno', 'incursore', 'ariete']
W, H, A = 64, 56, (28, 51)                          # figurina e punto dei piedi
SG = dict(sun=(0.8, 0.4, -0.2), key=(0.45, 0.80, 0.50))


def M(scuro, ombra, base, luce, rim='#ffb0e0', **k):
    return Mat([scuro, ombra, ombra, base, base, luce], rim=rim, **k)


MATS = dict(
    guscio=M('#1c1236', '#3a2468', '#6440a8', '#a47ce8', spec=1.2),
    corpo=M('#120e1e', '#241c38', '#3a3054', '#665a88'),
    osso=M('#4c4030', '#96845c', '#dccca0', '#fff6dc', rim='#fff8e4'),
    ferro=M('#1a2230', '#46566c', '#8496ac', '#dce8f4', rim='#ffffff', spec=1.5),
    occhio=Mat(['#c81c18', '#ff4a24', '#ff8c34', '#ffe08c'], glow=True),
    lama=Mat(['#c86410', '#ffa020', '#ffdc60', '#fffbe0'], glow=True),
    ambra=M('#3c1808', '#8c4014', '#e07c24', '#ffc868'))


def zampa(m, anca, piede, ginocchio, r=(1.5, 1.1, 0.7), a='corpo', b='guscio'):
    k = ik(np.array(anca, float), np.array(piede, float), 6.4, 7.6, np.array(ginocchio, float))
    m.group().limb(anca, k, r[0], r[1], a)
    m.group().limb(k, piede, r[1] * 1.15, r[2], b)
    m.group().ell(tr(*k), r[1] * 1.3, r[1] * 1.3, r[1] * 1.3, 'osso')


def ragno(az, i):
    """un guscio basso su quattro zampe, un occhio solo e due tenaglie che tagliano"""
    m = Model(); a = 2 * np.pi * i / NF; s, c = np.sin(a), np.cos(a)
    cammina = az == 'cammina'; y = 9.0 + (0.6 * abs(s) if cammina else 0.3 * s) - (1.4 if az == 'lavora' else 0)
    B = tr(0, y, 0) @ rx(-4 if az == 'spara' and i == 1 else 3)
    for lato in (-1, 1):
        for n, z in enumerate((5.2, -5.2)):
            f = a + (0 if (lato > 0) == (n == 0) else np.pi)
            dz, su = (3.2 * np.sin(f), max(0, np.cos(f)) * 2.6) if cammina else (0, 0)
            zampa(m, at(B, lato * 3.4, -0.4, z * 0.6), (lato * 8.4, 0.6 + su, z * 1.9 + dz), (lato * 1.0, 1.6, z * 0.12))
    m.group().ell(B, 5.4, 3.7, 6.6, 'guscio'); m.ell(B @ tr(0, 1.6, -3.4), 4.2, 3.0, 4.6, 'guscio', k=2)
    m.group().box(B @ tr(0, -1.6, 0), 4.0, 1.3, 5.2, 'corpo', r=1.0)
    m.group().fin(B @ tr(0, 3.0, -2.2), 4.4, 2.8, 0.7, 'osso')
    m.group().ell(B @ tr(0, 0.8, 5.6), 2.5, 2.2, 1.7, 'corpo'); m.group().ell(B @ tr(0, 0.9, 6.7), 1.7, 1.5, 1.0, 'occhio')
    ap = 3.0 + (1.6 * s if az == 'lavora' else 0)
    for lato in (-1, 1):
        g = at(B, lato * ap, -2.4, 9.4)
        m.group().limb(at(B, lato * 2.6, -1.4, 4.6), g, 1.0, 0.8, 'ferro'); m.group().limb(g, at(B, lato * 0.6, -3.0, 12.2), 0.8, 0.3, 'osso' if az != 'lavora' else 'lama')
    if az == 'spara' and i == 1: m.group().ell(B @ tr(0, 0.9, 9.6), 2.4, 2.4, 2.0, 'lama')
    return m


def gambe(m, bacino, passo, kg=1.0, larg=2.4, alta=1.0):
    """gambe da rapace, con il ginocchio all'indietro. passo = (avanti, su) per ogni lato"""
    for lato, (av, su) in zip((-1, 1), passo):
        an = at(bacino, lato * larg, 0, 0); pi = np.array([lato * (larg + 0.5), 1.0 + su, av])
        g = ik(an, pi + [0, 3.8 * alta, -2.6], 5.6 * alta, 5.8 * alta, np.array([0, 0, 1.0])); t = pi + [0, 3.8 * alta, -2.6]
        m.group().limb(an, g, 2.2 * kg, 1.6 * kg, 'corpo'); m.group().limb(g, t, 1.7 * kg, 1.1 * kg, 'guscio'); m.group().limb(t, pi, 1.1 * kg, 1.2 * kg, 'corpo')
        m.group().box(tr(*(pi + [0, -0.1, 1.2])), 1.4 * kg, 0.9, 2.6 * kg, 'osso', r=0.6)


def incursore(az, i):
    """il soldato: elmo allungato all'indietro con una fessura accesa, corazza, un fucile al posto della mano destra"""
    m = Model(); a = 2 * np.pi * i / NF; s, c = np.sin(a), np.cos(a); cam = az == 'cammina'
    if cam: passo = ((6.2 * s, max(0, c) * 3.2), (-6.2 * s, max(0, -c) * 3.2))
    elif az == 'spara': passo = ((5.0, 0), (-5.0, 0))
    else: passo = ((3.4, 0), (-3.4, 0))
    y = 13.4 + (0.7 * abs(c) if cam else 0) - (1.2 if az == 'lavora' else 0)
    B = tr(0, y, -0.6); T = B @ rx({'cammina': 14, 'spara': 6 - (5 if i == 1 else 0), 'lavora': 26 + 3 * s}[az])
    gambe(m, B, passo)
    m.group().ell(T @ tr(0, 0.6, 0), 3.0, 2.2, 2.6, 'corpo')
    m.group().spike(T @ tr(0, 1.6, 0), 2.5, 4.6, 7.0, 'guscio'); m.ell(T @ tr(0, 7.4, 0.4), 4.8, 3.0, 3.4, 'guscio', k=1.5)
    m.group().box(T @ tr(0, 5.4, 3.1) @ rx(-8), 1.5, 2.8, 0.7, 'osso', r=0.5)
    for lato in (-1, 1): m.group().ell(T @ tr(lato * 5.0, 8.8, 0) @ rz(-lato * 26), 2.9, 2.0, 3.0, 'osso')
    # la testa: guscio lungo, collo sottile, la fessura rossa
    K = T @ tr(0, 10.2, 1.6) @ rx({'cammina': -12, 'spara': -5, 'lavora': 0}[az])
    m.group().ell(K @ tr(0, 2.6, -1.2) @ rx(24), 2.9, 3.0, 5.6, 'guscio'); m.ell(K @ tr(0, 1.8, 2.0), 2.4, 2.4, 2.6, 'guscio', k=1.2)
    m.group().box(K @ tr(0, 1.9, 4.2), 2.1, 0.75, 0.9, 'occhio', r=0.4); m.group().box(K @ tr(0, -0.1, 3.4), 1.3, 0.9, 1.2, 'corpo', r=0.4)
    m.group().fin(K @ tr(0, 5.0, -2.2) @ rx(18), 5.0, 2.6, 0.6, 'osso')
    # le braccia
    S = at(T, 5.0, 8.0, 0.4); Z = at(T, -5.0, 8.0, 0.4)
    if az == 'lavora': gd, gs = at(T, 1.8 + 0.8 * s, 0.2, 9.0), at(T, -1.8, 1.4 - 0.8 * s, 8.4)
    else: r = 1.6 if az == 'spara' and i == 1 else 0; gd, gs = at(T, 2.2, 3.6, 6.4 - r), at(T, -0.8, 2.8, 8.2 - r)
    for sp, ma in ((S, gd), (Z, gs)):
        g = ik(sp, ma, 4.6, 5.0, np.array([np.sign(sp[0]) * 0.6, -1.0, -0.4])); m.group().limb(sp, g, 1.6, 1.2, 'corpo'); m.group().limb(g, ma, 1.5, 1.2, 'guscio')
    if az == 'lavora':
        m.group().ell(tr(*gd), 1.3, 1.3, 1.3, 'corpo'); m.group().limb(gd, gd + unit(at(T, 0, -0.35, 1) - at(T, 0, 0, 0)) * (5.0 + 1.2 * c), 1.0, 0.3, 'lama')
    else:
        d = unit(at(T, 0, 0.12 if cam else 0.09, 1) - at(T, 0, 0, 0)); p = gd - d * 3
        m.group().limb(p, gd + d * 5.0, 1.7, 1.4, 'ferro'); m.group().limb(gd + d * 4.6, gd + d * 9.0, 0.9, 0.9, 'corpo'); m.group().ell(tr(*(gd + d * 2.0 + [0, 1.6, 0])), 0.9, 0.9, 1.6, 'occhio')
        if az == 'spara' and i == 1: m.group().ell(tr(*(gd + d * 11.0)), 2.3, 2.3, 3.0, 'lama')
    return m


def ariete(az, i):
    """il bestione: spalle enormi, testa incassata, al posto del braccio destro un maglio a punta"""
    m = Model(); a = 2 * np.pi * i / NF; s, c = np.sin(a), np.cos(a); cam = az == 'cammina'
    passo = ((5.6 * s, max(0, c) * 2.6), (-5.6 * s, max(0, -c) * 2.6)) if cam else ((4.6, 0), (-4.8, 0))
    y = 13.0 + (0.8 * abs(c) if cam else 0); B = tr(0, y, -0.8)
    colpo = [-9, -14, 12, 4][i] if az == 'lavora' else 0
    T = B @ rx({'cammina': 12, 'spara': 5 - (4 if i == 1 else 0), 'lavora': 12 + colpo}[az])
    gambe(m, B, passo, kg=1.5, larg=3.8)
    m.group().ell(T @ tr(0, 0.8, 0), 4.8, 3.0, 3.8, 'corpo')
    m.group().spike(T @ tr(0, 1.8, 0), 4.0, 7.0, 8.6, 'guscio'); m.ell(T @ tr(0, 9.0, -0.4), 7.6, 5.0, 5.8, 'guscio', k=2)
    m.group().box(T @ tr(0, 5.2, 4.6) @ rx(-14), 3.0, 3.2, 0.9, 'osso', r=0.6); m.group().ell(T @ tr(0, 5.4, 5.6), 1.5, 1.5, 0.8, 'ambra')
    for lato in (-1, 1):
        m.group().ell(T @ tr(lato * 8.4, 10.8, 0) @ rz(-lato * 20), 4.6, 3.6, 5.0, 'osso')
        for z in (-2.4, 1.4): m.group().limb(at(T, lato * 9.6, 12.6, z), at(T, lato * 11.8, 16.6, z - 0.8), 1.2, 0.3, 'osso')
    K = T @ tr(0, 11.6, 4.2)
    m.group().ell(K, 3.4, 3.0, 3.6, 'corpo'); m.group().ell(K @ tr(0, 1.2, -0.6), 3.7, 2.6, 3.4, 'guscio'); m.group().box(K @ tr(0, 0.1, 3.3), 2.2, 0.8, 0.8, 'occhio', r=0.4)
    av = {'cammina': 1.0 * s, 'spara': 0, 'lavora': [-4.5, -6.0, 4.5, 2.0][i]}[az]
    S = at(T, 8.2, 8.6, 0.6); g = at(T, 9.4, 2.2, 1.2 + av * 0.4); ma = at(T, 8.0, 0.8, 7.0 + av)
    m.group().limb(S, g, 2.8, 2.2, 'corpo'); m.group().limb(g, ma, 2.6, 2.4, 'guscio'); d = unit(ma - g); d = unit(np.array([d[0] * 0.3, d[1] * 0.4, d[2]]))
    m.group().limb(ma, ma + d * 4.6, 3.6, 3.6, 'ferro'); m.group().limb(ma + d * 4.2, ma + d * 11.0, 3.2, 0.5, 'osso' if az != 'lavora' else 'ambra')
    S = at(T, -8.2, 8.6, 0.6); r = 1.8 if az == 'spara' and i == 1 else 0; g = at(T, -9.4, 2.4, 1.4); ma = at(T, -7.0, 2.4, 7.6 - r)
    m.group().limb(S, g, 2.8, 2.2, 'corpo'); m.group().limb(g, ma, 2.6, 2.2, 'guscio'); m.group().limb(ma, ma + [0, 0.3, 4.6], 2.4, 1.9, 'ferro')
    if az == 'spara' and i == 1: m.group().ell(tr(*(ma + [0, 0.4, 7.4])), 3.0, 3.0, 3.4, 'lama')
    return m


VISTA = dict(ragno=52, incursore=48, ariete=46)


def figura(tipo, az, i):
    return Image.fromarray(render(globals()[tipo](az, i), MATS, W, H, A, VISTA[tipo], pitch=-6, ss=5, rim=0.72, ink=hexrgb('#0a0814'), **SG))


# ---- la trivella, che sbuca dalla parete verso destra: 4 fotogrammi di giro
TW, TH = 60, 44


def trivella(i):
    m = Model(); R = tr(0, 0, 0) @ rz(-90)            # l'asse della punta va lungo +x
    giro = i / NF
    solchi = lambda p, n: np.where(((p[:, 1] / 7.0 + np.arctan2(p[:, 2], p[:, 0]) / (2 * np.pi) + giro) % 1) < 0.30, -0.5, 0).astype(np.float32)
    m.group().spike(R @ tr(0, 4, 0), 15.5, 1.2, 26, 'osso', pat=solchi)
    m.group().cyl(R @ tr(0, 1, 0), 17.0, 3.2, 'ferro', b=1.0); m.group().cyl(R @ tr(0, -8, 0), 15.0, 7.0, 'guscio', b=1.4)
    for k in range(8):
        t = 2 * np.pi * (k + 0.5) / 8; m.group().ell(tr(-0.6 + 2.6, 16.4 * np.sin(t), 16.4 * np.cos(t)), 1.4, 1.4, 1.4, 'ambra')
    return Image.fromarray(render(m, MATS, TW, TH, (20, 22), 0, pitch=-4, ss=4, rim=0.72, ink=hexrgb('#0a0814'), **SG))


# ---- porte blindate e torrette, disegnate a quadretti
INK = (10, 13, 20, 255)
AC = [(34, 42, 56, 255), (62, 76, 96, 255), (96, 114, 138, 255), (142, 162, 184, 255), (204, 218, 230, 255)]
GI = [(120, 74, 8, 255), (236, 172, 28, 255), (255, 222, 104, 255)]
SPIA = {'v': [(16, 96, 52, 255), (74, 232, 132, 255), (216, 255, 228, 255)], 'r': [(110, 20, 24, 255), (240, 56, 44, 255), (255, 186, 160, 255)], 'x': [(30, 34, 44, 255), (52, 58, 72, 255), (70, 78, 94, 255)]}
PW, PH = 34, 40                                      # la porta, coi piedi in (17, 37)


def spia(d, x, y, c):
    d.rectangle([x - 1, y - 1, x + 2, y + 2], fill=INK); d.rectangle([x, y, x + 1, y + 1], fill=SPIA[c][1]); d.point((x, y), fill=SPIA[c][2])


def porta(stato):
    """0 aperta (per i nostri), 1 chiusa, 2 chiusa e ammaccata, 3 sfondata"""
    im = Image.new('RGBA', (PW, PH), (0, 0, 0, 0)); d = ImageDraw.Draw(im); T, B = 4, 36
    d.rectangle([8, T + 4, 25, B], fill=(16, 20, 30, 255))                       # il vano
    if stato in (0, 3):
        for y in range(T + 6, B, 5): d.line([10, y, 23, y], fill=(24, 30, 42, 255))
    if stato == 0:
        for x0, x1 in ((8, 9), (24, 25)): d.rectangle([x0, T + 4, x1, B], fill=AC[2]); d.line([x0, T + 4, x0, B], fill=AC[3])
    else:
        d.rectangle([8, T + 4, 25, B], fill=AC[1]); d.rectangle([9, T + 5, 24, B - 1], fill=AC[2]); d.line([9, T + 5, 24, T + 5], fill=AC[4])
        d.line([9, T + 5, 9, B - 1], fill=AC[3]); d.line([24, T + 6, 24, B - 1], fill=AC[1])
        d.line([16, T + 5, 16, B], fill=INK); d.line([17, T + 6, 17, B], fill=AC[3])
        for y in (T + 10, T + 23):
            d.line([10, y, 24, y], fill=AC[1]); d.line([10, y + 1, 24, y + 1], fill=AC[3])
        d.rectangle([12, T + 13, 21, T + 16], fill=INK); d.rectangle([13, T + 14, 20, T + 15], fill=(255, 176, 60, 255))   # la feritoia
        for x in range(9, 25):                                                   # la fascia a strisce
            for y in range(B - 6, B - 1): d.point((x, y), fill=GI[1] if (x + y) % 6 < 3 else INK)
        for x, y in ((11, T + 7), (22, T + 7), (11, T + 20), (22, T + 20)): d.point((x, y), fill=AC[4])
    if stato == 2:
        for p in ([(12, T + 6), (13, T + 8), (12, T + 10), (14, T + 12)], [(21, T + 18), (20, T + 20), (22, T + 22), (21, T + 25)], [(10, B - 9), (12, B - 8), (13, B - 10)]):
            d.line(p, fill=INK)
        d.ellipse([18, T + 7, 22, T + 11], fill=AC[1]); d.point((19, T + 8), fill=INK)
    if stato == 3:
        d.rectangle([8, T + 4, 25, B], fill=(16, 20, 30, 255))
        d.polygon([(8, T + 4), (14, T + 4), (12, T + 12), (13, T + 19), (8, T + 24)], fill=AC[2], outline=INK); d.polygon([(25, T + 4), (20, T + 4), (22, T + 10), (21, T + 15), (25, T + 18)], fill=AC[1], outline=INK)
        d.polygon([(9, B), (12, B - 5), (18, B - 3), (24, B - 6), (25, B)], fill=AC[1], outline=INK); d.line([13, B - 2, 20, B - 1], fill=AC[3])
    # il telaio
    for x0, x1 in ((3, 7), (26, 30)):
        d.rectangle([x0, T, x1, B], fill=INK); d.rectangle([x0 + 1, T + 1, x1 - 1, B], fill=AC[2]); d.line([x0 + 1, T + 1, x0 + 1, B], fill=AC[4]); d.line([x1 - 1, T + 2, x1 - 1, B], fill=AC[1])
        for y in (T + 8, T + 18, T + 28): d.point((x0 + 2, y), fill=INK)
    d.rectangle([2, T - 3, 31, T + 4], fill=INK); d.rectangle([3, T - 2, 30, T + 3], fill=AC[2]); d.line([3, T - 2, 30, T - 2], fill=AC[4]); d.line([3, T + 3, 30, T + 3], fill=AC[1])
    for x in list(range(5, 13)) + list(range(21, 29)): d.point((x, T), fill=GI[1] if x % 4 < 2 else INK); d.point((x, T + 1), fill=GI[1] if (x + 1) % 4 < 2 else INK)
    spia(d, 16, T, 'v' if stato == 0 else 'r' if stato in (1, 2) else 'x')
    return im


CW, CH = 40, 26                                      # la torretta appesa al soffitto, attacco in (20, 0)


def torretta(stato):
    """0 pronta, 1 spara, 2 senza corrente, 3 rotta. Guarda a destra"""
    im = Image.new('RGBA', (CW, CH), (0, 0, 0, 0)); d = ImageDraw.Draw(im); g = 4 if stato == 2 else 0; r = 2 if stato == 1 else 0
    d.rectangle([11, 0, 28, 4], fill=INK); d.rectangle([12, 0, 27, 3], fill=AC[1]); d.line([12, 0, 27, 0], fill=AC[3])   # la piastra
    d.rectangle([17, 4, 22, 9], fill=INK); d.rectangle([18, 4, 21, 9], fill=AC[2]); d.line([18, 4, 18, 9], fill=AC[4])
    if stato == 3:
        d.polygon([(12, 9), (24, 8), (27, 13), (22, 19), (13, 17)], fill=AC[1], outline=INK); d.line([14, 11, 22, 10], fill=AC[2])
        for p in ([(24, 13), (28, 17), (27, 21)], [(20, 18), (21, 22), (19, 24)]): d.line(p, fill=GI[1])
        for p in ((16, 13), (17, 14), (20, 13), (21, 15), (15, 15)): d.point(p, fill=INK)
        return im
    y = 9 + g // 2
    # le due canne
    for k in (0, 5):
        a, b = 25 - r, 36 - r; d.rectangle([a, y + 2 + k + g // 2, b, y + 5 + k + g // 2], fill=INK); d.rectangle([a, y + 3 + k + g // 2, b - 1, y + 4 + k + g // 2], fill=AC[3]); d.line([a, y + 4 + k + g // 2, b - 1, y + 4 + k + g // 2], fill=AC[1])
        d.rectangle([b - 3, y + 2 + k + g // 2, b, y + 5 + k + g // 2], fill=INK); d.line([b - 2, y + 3 + k + g // 2, b - 2, y + 4 + k + g // 2], fill=AC[4])
    # la cupola
    d.ellipse([10, y - 1, 28, y + 14], fill=INK); d.ellipse([11, y, 27, y + 13], fill=AC[1]); d.ellipse([11, y, 25, y + 10], fill=AC[2]); d.ellipse([13, y + 1, 20, y + 5], fill=AC[3]); d.line([15, y + 2, 18, y + 2], fill=AC[4])
    for x in range(12, 27): d.point((x, y + 9), fill=GI[1] if x % 4 < 2 else INK)
    spia(d, 21, y + 5, 'x' if stato == 2 else 'r')
    if stato == 1:
        for k in (0, 5): cx, cy = 36, y + 3 + k; d.ellipse([cx - 1, cy - 2, cx + 3, cy + 3], fill=GI[1]); d.rectangle([cx, cy, cx + 1, cy + 1], fill=(255, 255, 240, 255))
    return im


def fila(ims):
    o = Image.new('RGBA', (sum(i.width for i in ims), ims[0].height)); x = 0
    for i in ims: o.paste(i, (x, 0)); x += i.width
    return o


def tutto():
    righe = [fila([figura(t, a, i) for a in AZIONI for i in range(NF)]) for t in TIPI]
    o = Image.new('RGBA', (righe[0].width, H * len(righe)))
    for n, r in enumerate(righe): o.paste(r, (0, n * H))
    return dict(intrusi=o, trivella=fila([trivella(i) for i in range(NF)]), porta=fila([porta(i) for i in range(4)]), torretta=fila([torretta(i) for i in range(4)]))


if __name__ == '__main__':
    F = tutto()
    if len(sys.argv) > 1:
        out = sys.argv[1]; os.makedirs(out + '/base/incursioni', exist_ok=True)
        for n, im in F.items(): im.save(f'{out}/base/incursioni/{n}.png')
        J = json.load(open(out + '/art.json')); P = 'base/incursioni/'
        J['raids'] = dict(units=dict(image=P + 'intrusi.png', size=[W, H], anchor=list(A), frames=NF, kinds=TIPI, actions=AZIONI),
                          drill=dict(image=P + 'trivella.png', size=[TW, TH], frames=NF, anchor=[20, 22], note='punta verso destra'),
                          door=dict(image=P + 'porta.png', size=[PW, PH], frames=4, anchor=[17, 37], note='aperta, chiusa, ammaccata, sfondata'),
                          turret=dict(image=P + 'torretta.png', size=[CW, CH], frames=4, anchor=[20, 0], note='pronta, spara, senza corrente, rotta; guarda a destra'))
        json.dump(J, open(out + '/art.json', 'w'), ensure_ascii=False, indent=1)
    else:
        o = Image.new('RGBA', (W * 12, H * 3 + 60), (52, 60, 76, 255)); o.alpha_composite(F['intrusi'], (0, 0)); x = 0
        for n in ('trivella', 'porta', 'torretta'): o.alpha_composite(F[n], (x, H * 3 + 8)); x += F[n].width + 10
        o.resize((o.width * 2, o.height * 2), 0).save('anteprima_intrusi.png')
