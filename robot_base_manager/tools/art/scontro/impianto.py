# impianto.py - La scatola di derivazione dell'impianto elettrico, nei suoi tre stati: accesa,
# spenta (leva giù), fusibile saltato. Una figurina è 20 × 22 pixel.
#   python3 impianto.py ../../../assets/art      scrive base/impianto.png e lo aggiunge ad art.json
import json, sys
from PIL import Image, ImageDraw

W, H = 20, 22
INK = (10, 13, 20, 255)
BODY = [(38, 47, 60, 255), (66, 79, 96, 255), (98, 114, 134, 255), (168, 184, 200, 255)]
LED = {0: [(20, 96, 58, 255), (72, 226, 134, 255), (214, 255, 228, 255)],
       1: [(70, 30, 34, 255), (150, 52, 52, 255), (190, 96, 90, 255)],
       2: [(112, 48, 10, 255), (255, 138, 36, 255), (255, 226, 170, 255)]}
BRASS = [(139, 86, 14, 255), (217, 146, 24, 255), (255, 205, 92, 255)]


def box(state):
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for x in (4, 14):                                   # i passacavi, sopra e sotto
        for y in (0, 19):
            d.rectangle([x - 1, y, x + 2, y + 2], fill=INK)
            d.rectangle([x, y, x + 1, y + 2], fill=BRASS[1])
    d.rectangle([1, 2, 18, 19], fill=INK)
    d.rectangle([2, 3, 17, 18], fill=BODY[1])
    d.line([2, 3, 17, 3], fill=BODY[3])
    d.line([2, 4, 2, 18], fill=BODY[2])
    d.line([3, 18, 17, 18], fill=BODY[0])
    d.line([17, 4, 17, 18], fill=BODY[0])
    for x, y in ((3, 4), (16, 4), (3, 17), (16, 17)):   # viti
        d.point((x, y), fill=BODY[3])
    # il quadrante con la leva: su è acceso, giù è spento
    d.rectangle([5, 6, 10, 15], fill=INK)
    d.rectangle([6, 7, 9, 14], fill=BODY[0])
    y = 7 if state == 0 else 11
    d.rectangle([6, y, 9, y + 3], fill=BRASS[1])
    d.line([6, y, 9, y], fill=BRASS[2])
    d.line([6, y + 3, 9, y + 3], fill=BRASS[0])
    # la spia
    dark, mid, light = LED[state]
    d.rectangle([12, 6, 15, 9], fill=INK)
    d.rectangle([12, 7, 14, 9], fill=mid)
    d.point((12, 7), fill=light)
    d.point((14, 9), fill=dark)
    # la targhetta col fulmine, bruciata se è saltato il fusibile
    for p in [(14, 11), (13, 12), (12, 13), (13, 13), (14, 13), (13, 14), (12, 15)]:
        d.point(p, fill=BRASS[2] if state != 2 else INK)
    if state == 2:
        for p in [(4, 5), (5, 5), (11, 11), (12, 11), (11, 16), (15, 15), (10, 17), (16, 12)]:
            d.point(p, fill=INK)
    return im


def main(out):
    sheet = Image.new('RGBA', (W * 3, H), (0, 0, 0, 0))
    for i in range(3):
        sheet.paste(box(i), (i * W, 0))
    sheet.save(out + '/base/impianto.png')
    spec = json.load(open(out + '/art.json'))
    spec['terrain']['junction'] = {'image': 'base/impianto.png', 'size': [W, H], 'frames': 3, 'anchor': [W // 2, H // 2],
                                   'note': 'accesa, spenta, fusibile saltato'}
    json.dump(spec, open(out + '/art.json', 'w'), ensure_ascii=False, indent=1)


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else '../../../assets/art')
