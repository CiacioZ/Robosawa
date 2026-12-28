# rete.py - I pezzi della rete di corridoi e scale: rampa di scale, aperture nel soffitto e nel
# pavimento, testata di un corridoio che finisce, macerie. Una casella è 56 × 52 pixel.
#   python3 rete.py ../../../assets/art      scrive i PNG in base/terreno e li aggiunge ad art.json
import json, random, sys
from PIL import Image, ImageDraw

W, H = 56, 52
INK = (10, 13, 20, 255)
DEEP = (17, 23, 33, 255)
STEEL = [(57, 67, 79, 255), (84, 97, 112, 255), (120, 134, 149, 255), (201, 211, 220, 255)]
RAIL = [(139, 86, 14, 255), (217, 146, 24, 255), (255, 205, 92, 255)]
FEET = 49                       # riga del pavimento dove si appoggiano i piedi
RISE, RUN = 4, 3                # un gradino: 4 pixel in su, 3 (qualche volta 4) in avanti


def steps():
    """I gradini della rampa: (x, y) dell'angolo in alto a sinistra di ognuno, dal pavimento al
    pavimento del piano di sopra (y negativa: stanno nella casella sopra)."""
    out, x = [], 5
    for i in range(13):
        out.append((x, FEET - RISE * (i + 1)))
        x += RUN + (1 if i % 2 else 0)
    return out


def flight(draw, dy=0):
    s = steps()
    for x, y in s:              # trave di sostegno sotto i gradini
        draw.rectangle([x, y + 3 + dy, x + 5, y + 8 + dy], fill=INK)
    for x, y in s:
        draw.rectangle([x, y + 4 + dy, x + 4, y + 6 + dy], fill=RAIL[1])
        draw.line([x, y + 7 + dy, x + 4, y + 7 + dy], fill=RAIL[0])
    for x, y in s:              # gradino: bordo chiaro, alzata scura
        draw.rectangle([x - 1, y - 1 + dy, x + 5, y + 2 + dy], fill=INK)
        draw.line([x, y + dy, x + 4, y + dy], fill=STEEL[3])
        draw.line([x, y + 1 + dy, x + 4, y + 1 + dy], fill=STEEL[1])
    rail = [(x + 2, y - 13 + dy) for x, y in s]
    for i, (x, y) in enumerate(rail):   # corrimano e montanti
        if i % 3 == 0:
            draw.line([x, y, x, y + 12], fill=STEEL[2])
    draw.line(rail, fill=INK, width=3)
    draw.line(rail, fill=RAIL[2], width=1)


def new(w=W, h=H):
    im = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)


def ramp():
    im, d = new()
    # il soffitto si apre dove passa la rampa
    d.rectangle([30, 0, 54, 15], fill=INK)
    d.rectangle([31, 0, 53, 14], fill=DEEP)
    d.line([31, 14, 53, 14], fill=STEEL[0])
    flight(d)
    d.rectangle([0, FEET + 1, W, H], fill=(0, 0, 0, 0))
    return im


def hole():
    """Nel pavimento del piano di sopra: l'arrivo della rampa, con il parapetto."""
    im, d = new()
    d.rectangle([33, 42, 55, 51], fill=INK)
    d.rectangle([34, 43, 54, 51], fill=DEEP)
    flight(d, H)
    d.rectangle([0, 0, 32, 51], fill=(0, 0, 0, 0))
    d.rectangle([33, 0, 55, 28], fill=(0, 0, 0, 0))
    for x in (33, 44):          # parapetto davanti all'apertura
        d.rectangle([x - 1, 30, x + 1, 43], fill=INK)
        d.line([x, 31, x, 43], fill=STEEL[2])
    d.rectangle([32, 29, 46, 32], fill=INK)
    d.line([33, 30, 45, 30], fill=RAIL[2])
    d.line([33, 31, 45, 31], fill=RAIL[1])
    return im


def cap():
    """La parete in fondo a un corridoio: a sinistra (la destra è specchiata)."""
    im, d = new(8, H)
    d.rectangle([0, 0, 7, 51], fill=INK)
    d.rectangle([0, 0, 2, 51], fill=STEEL[0])
    d.rectangle([3, 0, 4, 51], fill=STEEL[1])
    d.line([5, 0, 5, 51], fill=STEEL[2])
    for y in range(4, 50, 11):
        d.rectangle([1, y, 4, y + 1], fill=INK)
        d.point((2, y), fill=STEEL[3])
    out, _ = new(16, H)
    out.paste(im, (0, 0))
    out.paste(im.transpose(Image.FLIP_LEFT_RIGHT), (8, 0))
    return out


def heap(seed, top):
    """Un mucchio di macerie alto fino alla riga top: blocchi a strati, più stretti in alto."""
    rng = random.Random(seed)
    im, d = new()
    tones = [(74, 83, 96), (96, 106, 119), (122, 131, 143), (92, 80, 70), (120, 100, 80), (60, 68, 80)]
    y = FEET + 1
    beams = [(0.45, -1), (0.75, 1)]
    while y > top:
        h = rng.choice([4, 5, 6])
        high = (FEET + 1 - y) / (FEET + 1 - top)
        half = (W / 2 + 3) * (1.0 - high ** 1.6 * 0.72) + rng.uniform(-3, 2)
        x = W / 2 - half + rng.uniform(-2, 3)
        while x < W / 2 + half - 3:
            w = rng.choice([5, 7, 8, 10, 12])
            c = rng.choice(tones)
            sink = rng.choice([0, 0, 1, 2])
            box = [int(x), y - h + sink, int(x + w - 2), y - 1 + sink]
            d.rectangle([box[0] - 1, box[1] - 1, box[2] + 1, box[3] + 1], fill=INK)
            d.rectangle(box, fill=c + (255,))
            d.line([box[0], box[1], box[2], box[1]], fill=tuple(min(v + 38, 255) for v in c) + (255,))
            d.line([box[0], box[3], box[2], box[3]], fill=tuple(int(v * 0.72) for v in c) + (255,))
            x += w
        for at, way in list(beams):     # travi spezzate, infilate nel mucchio
            if high >= at - 0.25:
                beams.remove((at, way))
                bx, by = W / 2 - way * 9, y + 1
                d.line([bx, by, bx + way * 19, by - 10], fill=INK, width=4)
                d.line([bx, by, bx + way * 19, by - 10], fill=RAIL[1], width=2)
        y -= h - 1
    d.rectangle([0, FEET + 2, W, H], fill=(0, 0, 0, 0))
    return im


def main(out):
    d = out + '/base/terreno/'
    ramp().save(d + 'rampa.png')
    hole().save(d + 'rampa_arrivo.png')
    cap().save(d + 'testata.png')
    sheet, _ = new(W * 3, H)
    for i, (seed, top) in enumerate([(3, 30), (8, 32), (5, 4)]):
        sheet.paste(heap(seed, top), (i * W, 0))
    sheet.save(d + 'macerie.png')
    spec = json.load(open(out + '/art.json'))
    t = spec['terrain']
    t['stairs'] = {'image': 'base/terreno/rampa.png', 'size': [W, H]}
    t['stairs_top'] = {'image': 'base/terreno/rampa_arrivo.png', 'size': [W, H]}
    t['corridor_end'] = {'image': 'base/terreno/testata.png', 'size': [8, H], 'frames': 2, 'note': 'sinistra, destra'}
    t['rubble'] = {'image': 'base/terreno/macerie.png', 'size': [W, H], 'frames': 3, 'note': 'due mucchi bassi, poi una casella crollata'}
    with open(out + '/art.json', 'w') as f:
        f.write(json.dumps(spec, indent=1, ensure_ascii=False) + '\n')


main(sys.argv[1] if len(sys.argv) > 1 else '../../../assets/art')
