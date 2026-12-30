"""installa_mondo.py - Copia la mappa del mondo (mondo.py, segnalini.py, vedute.py) in assets/art/world e
aggiorna la sezione "world" di art.json.   python3 installa_mondo.py out/ [cartella del progetto]"""
import json, os, sys
from PIL import Image
def main(src, root):
    D = os.path.join(root, "assets", "art"); os.makedirs(os.path.join(D, "world"), exist_ok=True); g = json.load(open(os.path.join(src, "mondo.json")))
    def put(n):
        im = Image.open(os.path.join(src, n))
        if n not in ("regioni.png", "nuvole.png"):          # pochi colori: tavolozza
            im = im.convert("RGBA"); cols = im.getcolors(256)
            if cols:
                pal = [c for _, c in cols]; at = {c: i for i, c in enumerate(pal)}; p = Image.new("P", im.size); p.putdata([at[c] for c in im.get_flattened_data()] if hasattr(im, "get_flattened_data") else [at[c] for c in im.getdata()]); p.putpalette([v for c in pal for v in c[:3]] + [0] * (768 - 3 * len(pal)), "RGB"); p.save(os.path.join(D, "world", n), transparency=bytes(c[3] for c in pal)); return "world/" + n, im.size
        im.save(os.path.join(D, "world", n)); return "world/" + n, im.size
    fig = lambda n, fr: (lambda q: dict(image=q[0], size=[q[1][0] // fr, q[1][1]], frames=fr))(put(n))
    w = dict(size=g["size"], ground=put("mondo.png")[0], regions=put("regioni.png")[0], clouds=put("nuvole.png")[0], lon0=g["lon0"], top=round(g["top"], 5), names=g["regions"], anchors=g["anchors"], towns=g["cities"],
             figures=dict(stemma=fig("stemma.png", 1), bandiera=fig("bandiera.png", 6), citta=fig("citta.png", 7)))
    if os.path.exists(os.path.join(src, "vedute.png")): w["views"] = fig("vedute.png", len(g["regions"]))
    p = os.path.join(D, "art.json"); J = json.load(open(p))
    old = J.get("world", {})                    # il varco e lo stemma del Robot nero li mette varco.py: restano
    if "gate" in old: w["gate"] = old["gate"]
    if "stemma_nero" in old.get("figures", {}): w["figures"]["stemma_nero"] = old["figures"]["stemma_nero"]
    J["world"] = w; json.dump(J, open(p, "w"), indent=1, ensure_ascii=False)
main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
