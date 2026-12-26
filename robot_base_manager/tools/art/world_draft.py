#!/usr/bin/env python3
"""Bozza in pixel art del planisfero di Robosawa.

Scrive assets/art/world/mondo.png (ogni terra dipinta col colore chiave della sua regione,
il mare trasparente), assets/art/world/icone.png e la sezione "world" di assets/art/art.json.
Si può ridipingere a mano mondo.png usando gli stessi colori chiave (elencati in art.json).

Uso:  python3 tools/art/world_draft.py [cartella_del_progetto]
Servono Pillow e global-land-mask (pip install pillow global-land-mask).
"""
import json, math, os, sys
from PIL import Image
from global_land_mask import globe

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..")
OUT = os.path.join(ROOT, "assets", "art")

W, H = 192, 74                 # pixel d'arte
DEG = 360.0 / W                # gradi per pixel (1,875°)
LAT0 = 80.0                    # latitudine del bordo in alto
CLEAR = (0, 0, 0, 0)

# Colori chiave delle regioni (il gioco li riconosce e ci mette il colore del Panico)
KEYS = {
    "nord_america": "#ff0000", "sud_america": "#00ff00", "europa": "#0000ff", "africa": "#ffff00",
    "medio_oriente": "#ff00ff", "asia": "#00ffff", "giappone": "#ff8000", "oceania": "#8000ff",
}

def rgb(h, a=255):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)

def region_of(lon, lat):
    """La regione del gioco per un punto di terra (confini semplificati)."""
    if lon < -168 and lat > 60:
        return "asia"                                   # Čukotka
    if lon < -140 and lat < 30:
        return "oceania"                                # Hawaii e isole del Pacifico
    if lat > 58 and -25 < lon < -10 and lat < 67:
        return "europa"                                 # Islanda
    if lon < -25 or (lat > 58 and lon < -10):
        if lat < 8 or (lat < 12.5 and lon > -82):
            return "sud_america"
        return "nord_america"
    if (lon > 110 and lat < -10) or (131 <= lon and lat < 0):
        return "oceania"
    if lat < 37.5 and -20 <= lon <= 52 and not (lon >= 34 and lat >= 12):
        return "africa"
    if (34 <= lon <= 63 and 12 <= lat < 42) or (26 <= lon <= 45 and 36 <= lat <= 42) or (40 <= lon <= 50 and 40 <= lat < 44):
        return "medio_oriente"
    if (lon >= 129.8 or (lat < 34.5 and lon >= 128.5)) and 30 <= lat <= 46 and lon <= 147:
        return "giappone"
    if -25 <= lon <= 40 and lat >= 35:
        return "europa"
    if 40 < lon <= 60 and lat >= 45:
        return "europa"
    return "asia"

def build():
    grid = [["" for _ in range(W)] for _ in range(H)]
    samples = 4
    for y in range(H):
        for x in range(W):
            land = 0
            for sy in range(samples):
                for sx in range(samples):
                    lon = -180 + (x + (sx + 0.5) / samples) * DEG
                    lat = LAT0 - (y + (sy + 0.5) / samples) * DEG
                    if globe.is_land(lat, lon):
                        land += 1
            lon_c = -180 + (x + 0.5) * DEG
            lat_c = LAT0 - (y + 0.5) * DEG
            # soglia bassa per non perdere isole come Giappone, Regno Unito e Nuova Zelanda
            if land >= samples * samples * 0.3:
                grid[y][x] = region_of(lon_c, lat_c)
    return grid

def anchors(grid):
    out = {}
    for rid in KEYS:
        pts = [(x, y) for y in range(H) for x in range(W) if grid[y][x] == rid]
        cx = sum(p[0] for p in pts) / len(pts)
        cy = sum(p[1] for p in pts) / len(pts)
        # il punto della regione più vicino al baricentro (che potrebbe cadere in mare)
        best = min(pts, key=lambda p: (p[0] - cx) ** 2 + (p[1] - cy) ** 2)
        out[rid] = [best[0], best[1]]
    # ritocchi: punti ben dentro le terre più riconoscibili
    nudges = {"europa": (12.5, 50.0), "asia": (95.0, 45.0), "nord_america": (-100.0, 45.0),
              "medio_oriente": (45.0, 27.0), "oceania": (134.0, -25.0), "giappone": (138.5, 36.5)}
    for rid, (lon, lat) in nudges.items():
        x = int((lon + 180) / DEG)
        y = int((LAT0 - lat) / DEG)
        if grid[y][x] == rid:
            out[rid] = [x, y]
    return out

def icons():
    """Icone 11×11: base (cupola con antenna), bandiera ONU, allarme."""
    S = 11
    sheet = Image.new("RGBA", (S * 3, S), CLEAR)
    ink, cream, red, blue, yellow, steel = rgb("#0b1620"), rgb("#f7ecd9"), rgb("#d82e18"), rgb("#4a90e2"), rgb("#ecaa11"), rgb("#7d8a97")
    base = [
        ".....r.....",
        ".....i.....",
        ".....i.....",
        "...iiiii...",
        "..iCCCCCi..",
        ".iCCCCCCCi.",
        ".iCYCCCYCi.",
        "iSSSSSSSSSi",
        "iSiiSSSiiSi",
        "iSSSSSSSSSi",
        "iiiiiiiiiii",
    ]
    onu = [
        ".i.........",
        ".iiiiiiii..",
        ".iBBBBBBBi.",
        ".iBBCCCBBi.",
        ".iBCBCBCBi.",
        ".iBBCCCBBi.",
        ".iBBBBBBBi.",
        ".iiiiiiii..",
        ".i.........",
        ".i.........",
        ".i.........",
    ]
    alarm = [
        ".....i.....",
        "....iRi....",
        "....iRi....",
        "...iRCRi...",
        "...iRCRi...",
        "..iRRCRRi..",
        "..iRRCRRi..",
        ".iRRRRRRRi.",
        ".iRRRCRRRi.",
        "iRRRRRRRRRi",
        "iiiiiiiiiii",
    ]
    pal = {"i": ink, "C": cream, "r": red, "Y": yellow, "S": steel, "B": blue, "R": red}
    for k, art in enumerate((base, onu, alarm)):
        for y, row in enumerate(art):
            for x, ch in enumerate(row):
                if ch in pal:
                    sheet.putpixel((k * S + x, y), pal[ch])
    return sheet

def main():
    os.makedirs(os.path.join(OUT, "world"), exist_ok=True)
    grid = build()
    im = Image.new("RGBA", (W, H), CLEAR)
    for y in range(H):
        for x in range(W):
            if grid[y][x]:
                im.putpixel((x, y), rgb(KEYS[grid[y][x]]))
    im.save(os.path.join(OUT, "world", "mondo.png"))
    icons().save(os.path.join(OUT, "world", "icone.png"))
    world = {
        "image": "world/mondo.png", "size": [W, H], "lon0": -180.0, "lat0": LAT0, "deg_per_pixel": DEG,
        "regions": KEYS, "anchors": anchors(grid),
        "icons": {"image": "world/icone.png", "size": [11, 11], "names": ["base", "onu", "allarme"]},
    }
    path = os.path.join(OUT, "art.json")
    spec = json.load(open(path)) if os.path.exists(path) else {"version": 1}
    spec["world"] = world
    with open(path, "w") as fh:
        json.dump(spec, fh, indent=1, ensure_ascii=False)
    counts = {rid: sum(row.count(rid) for row in grid) for rid in KEYS}
    print("Planisfero salvato:", counts)

if __name__ == "__main__":
    main()
