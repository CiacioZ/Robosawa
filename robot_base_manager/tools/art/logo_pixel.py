"""Robosawa: logo in pixel art ricavato dal logo vettoriale.

Ogni zona del logo è ricostruita con regole da pixel art: sole a righe disegnato
pixel per pixel, testa e corna ridotte a una tavolozza fissa (colore più frequente in
ogni blocco, poi via i pixel isolati), scritta rossa con contorno crema di 1 pixel,
katakana crema e strisce sulla fascia blu con il bordo scuro.
Uso: python3 logo_pixel.py logo.svg|logo.png uscita.png [larghezza]
"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage

PAL = {
    "ink": "#171f22", "navy_deep": "#102433", "navy_dark": "#152f44", "navy": "#1d4a67",
    "silver": "#c9b9a3", "silver_mid": "#9a948a", "grey": "#727777",
    "cream": "#eedabd", "red": "#d82e18", "red_dark": "#8d2218",
    "yellow": "#eba911", "yellow_dark": "#9c6722",
}
NAMES = list(PAL)
RGB = np.array([[int(PAL[n][i:i + 2], 16) for i in (1, 3, 5)] for n in NAMES])
K = {n: i for i, n in enumerate(NAMES)}
CLEAR = len(NAMES)


def load(path, width):
    if path.endswith(".svg"):
        import subprocess, io
        png = subprocess.run(["rsvg-convert", "-w", str(width), path], capture_output=True, check=True).stdout
        return Image.open(io.BytesIO(png)).convert("RGBA")
    im = Image.open(path).convert("RGBA")
    return im.resize((width, round(width * im.height / im.width)), Image.LANCZOS)


def classify(a):
    rgb = a[..., :3].reshape(-1, 3).astype(np.int32)
    idx = np.empty(len(rgb), np.int32)
    for s in range(0, len(rgb), 400000):
        d = ((rgb[s:s + 400000, None, :] - RGB[None]) ** 2).sum(-1)
        idx[s:s + 400000] = d.argmin(1)
    idx = idx.reshape(a.shape[:2])
    idx[a[..., 3] < 128] = CLEAR
    return idx


def blocks(shape, w, h):
    ys = np.linspace(0, shape[0], h + 1).astype(int)
    xs = np.linspace(0, shape[1], w + 1).astype(int)
    return ys, xs


def mode_down(idx, w, h):
    ys, xs = blocks(idx.shape, w, h)
    out = np.empty((h, w), np.int32)
    for j in range(h):
        for i in range(w):
            out[j, i] = np.bincount(idx[ys[j]:ys[j + 1], xs[i]:xs[i + 1]].ravel(), minlength=CLEAR + 1).argmax()
    return out


def frac_down(mask, w, h):
    ys, xs = blocks(mask.shape, w, h)
    out = np.empty((h, w))
    for j in range(h):
        for i in range(w):
            out[j, i] = mask[ys[j]:ys[j + 1], xs[i]:xs[i + 1]].mean()
    return out


def despeckle(img, keep=()):
    """Un pixel diverso da tutti e quattro i vicini prende il colore più frequente attorno."""
    for _ in range(2):
        p = np.pad(img, 1, mode="edge")
        n = np.stack([p[:-2, 1:-1], p[2:, 1:-1], p[1:-1, :-2], p[1:-1, 2:]])
        lone = (n != img).all(0)
        for k in keep:
            # un pixel di contorno resta se tocca (anche in diagonale) un altro pixel uguale
            d = np.stack([p[:-2, :-2], p[:-2, 2:], p[2:, :-2], p[2:, 2:]])
            lone &= (img != k) | ((d != k).all(0))
        for y, x in zip(*np.nonzero(lone)):
            vals = np.bincount(n[:, y, x], minlength=CLEAR + 1)
            img[y, x] = vals.argmax()
    return img


def _polish_head(out, idx, head, W, H):
    """Ritocchi a mano (in codice): gemma tonda con l'anello, inserti rossi degli
    auricolari, via le briciole di contorno sulla maschera."""
    inner = head & ~ring(~head)
    # briciole scure (meno di 3 pixel) dentro la testa: prendono il colore attorno
    ink = (out == K["ink"]) & inner
    lab, n = ndimage.label(ink, np.ones((3, 3), bool))
    for i in range(1, n + 1):
        cells = np.argwhere(lab == i)
        if len(cells) < 3:
            for y, x in cells:
                nb = out[max(0, y - 1):y + 2, max(0, x - 1):x + 2].ravel()
                nb = nb[(nb != K["ink"]) & (nb != CLEAR)]
                if len(nb):
                    out[y, x] = np.bincount(nb).argmax()
    ys, xs = np.nonzero(head)
    top, bottom = ys.min(), ys.max()
    cx = (W - 1) / 2
    # gemma: il rosso nella parte alta della testa, vicino al centro
    red_f = frac_down(idx == K["red"], W, H)
    yy, xx = np.mgrid[0:H, 0:W]
    gem_zone = head & (yy < top + (bottom - top) * 0.45) & (np.abs(xx - cx) < W * 0.06)
    gem = gem_zone & (red_f > 0.3)
    if gem.any():
        gy, gx = np.argwhere(gem).mean(0)
        r = max(2.0, np.sqrt(gem.sum() / np.pi))
        d2 = (xx - gx) ** 2 + (yy - gy) ** 2
        # resti rossi della gemma vecchia fuori dall'anello: il colore attorno
        stray = head & (d2 <= (r + 3.5) ** 2) & (d2 > (r + 1.2) ** 2) & \
            np.isin(out, [K["red"], K["red_dark"], K["cream"]])
        for y, x in np.argwhere(stray):
            nb = out[max(0, y - 2):y + 3, max(0, x - 2):x + 3].ravel()
            nb = nb[~np.isin(nb, [K["red"], K["red_dark"], K["cream"], CLEAR])]
            if len(nb):
                out[y, x] = np.bincount(nb).argmax()
        out[(d2 <= (r + 1.2) ** 2) & head] = K["silver"]
        out[(d2 <= (r + 1.2) ** 2) & (d2 > (r + 0.5) ** 2) & (yy > gy + r * 0.3) & head] = K["silver_mid"]
        disc = d2 <= (r + 0.2) ** 2
        out[disc] = K["red"]
        out[disc & ((xx - gx) + (yy - gy) > r * 0.55)] = K["red_dark"]
        hx, hy = int(round(gx - r * 0.45)), int(round(gy - r * 0.45))
        out[hy, hx] = K["cream"]
        if r >= 3:
            out[hy, hx + 1] = K["cream"]
            out[hy + 1, hx] = K["cream"]
    # auricolari: inserti rossi ai lati della testa
    side = head & (np.abs(xx - cx) > W * 0.13) & (yy > top + (bottom - top) * 0.35)
    insert = side & (red_f > 0.3)
    for y, x in np.argwhere(insert):
        out[y, x] = K["red"] if red_f[y, x] > 0.55 else K["red_dark"]


def ring(mask, diag=False):
    st = np.ones((3, 3), bool) if diag else ndimage.generate_binary_structure(2, 1)
    return ndimage.binary_dilation(mask, st) & ~mask


def build(src_path, W):
    H = W * 2 // 3
    S = 12                       # sovracampionamento
    a = np.array(load(src_path, W * S))
    idx = classify(a)
    alpha = a[..., 3] >= 128
    out = np.full((H, W), CLEAR, np.int32)
    auto = mode_down(idx, W, H)
    opaque = frac_down(alpha, W, H) >= 0.5

    # Zone (in frazioni dell'altezza): sopra il sole e la testa, sotto la fascia
    split = int(round(H * 0.475))   # dove comincia la fascia della scritta

    # --- Sole a righe, disegnato pixel per pixel ---
    sun_mask = (auto == K["red"]) | (auto == K["cream"])
    top_rows = np.zeros((H, W), bool)
    top_rows[:split] = True
    sun_px = np.argwhere(opaque & top_rows & ((auto == K["red"])))
    cx = (W - 1) / 2
    top = sun_px[:, 0].min()
    bottom = split - 6
    r = (np.abs(sun_px[:, 1] - cx).max()) + 0.5
    cy = top + r - 0.5
    yy, xx = np.mgrid[0:H, 0:W]
    disc = ((xx - cx) ** 2 + (yy - cy) ** 2 <= r * r) & (yy <= bottom)
    stripes = np.zeros(H, bool)
    # righe crema sempre più fitte verso il basso, come nel logo
    gap = max(1, round(H / 64))
    band_rows = [int(round(top + (bottom - top) * f)) for f in (0.58, 0.72, 0.86)]
    for b in band_rows:
        stripes[b:b + gap] = True
    sun = disc & ~stripes[:, None]
    out[sun] = K["red"]

    # --- Testa e corna: tavolozza fissa e via il rumore ---
    head_any = top_rows & opaque & ~np.isin(auto, [K["red"], K["cream"], CLEAR])
    lab, n = ndimage.label(head_any)
    sizes = ndimage.sum(head_any, lab, range(1, n + 1))
    keep_lbl = [i + 1 for i, s in enumerate(sizes) if s >= max(20, sizes.max() * 0.02)]
    head = ndimage.binary_fill_holes(np.isin(lab, keep_lbl))
    head_img = despeckle(np.where(head, auto, CLEAR).copy(), keep=(K["ink"],))
    out[head] = head_img[head]
    _polish_head(out, idx, head, W, H)
    # contorno scuro continuo attorno alla testa e alle corna
    out[ring(head) & top_rows & (out != CLEAR)] = K["ink"]
    out[ring(head) & top_rows & (out == CLEAR)] = K["ink"]

    # --- Fascia: blu scuro con il bordo, scritta rossa con il contorno crema ---
    low = np.zeros((H, W), bool)
    low[split:] = True
    banner = low & opaque
    banner = ndimage.binary_opening(banner, iterations=1) | (banner & ndimage.binary_erosion(banner))
    banner = ndimage.binary_fill_holes(banner)
    out[banner] = K["navy_deep"]
    out[ring(banner) & low] = K["ink"]

    split_y = split
    # zone della scritta e del katakana
    txt_bottom = int(round(H * 0.78))
    text_zone = np.zeros((H, W), bool)
    text_zone[split_y:txt_bottom] = True
    red_f = frac_down(idx == K["red"], W, H)
    text = (red_f >= 0.42) & text_zone & banner
    text = despeckle(np.where(text, 1, 0).astype(np.int32)).astype(bool)
    halo = ring(text, diag=True) & banner
    out[halo] = K["cream"]
    out[text] = K["red"]
    # ombra: un pixel rosso scuro sotto ogni colonna della lettera (rilievo)
    below = np.roll(text, 1, axis=0) & ~text & ~halo & banner
    # (lasciata al contorno crema)

    kata_zone = np.zeros((H, W), bool)
    kata_zone[txt_bottom:] = True
    cream_f = frac_down(idx == K["cream"], W, H)
    yel_f = frac_down(idx == K["yellow"], W, H)
    kata = (cream_f >= 0.45) & kata_zone & banner & ~ring(banner)
    stripe_y = (yel_f >= 0.5) & kata_zone & banner
    stripe_r = (red_f >= 0.5) & kata_zone & banner & ~stripe_y
    out[stripe_y] = K["yellow"]
    out[stripe_r] = K["red"]
    out[kata] = K["cream"]
    return out


def to_image(out):
    img = np.zeros(out.shape + (4,), np.uint8)
    for k in range(len(NAMES)):
        img[out == k, :3] = RGB[k]
        img[out == k, 3] = 255
    return Image.fromarray(img)


if __name__ == "__main__":
    W = int(sys.argv[3]) if len(sys.argv) > 3 else 192
    im = to_image(build(sys.argv[1], W))
    im.save(sys.argv[2])
    print(im.size)
