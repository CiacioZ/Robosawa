"""installa.py - Copia i disegni pronti (out/) in assets/art/combat e aggiorna la sezione \"boss\" di art.json."""
import json,os,glob
from PIL import Image
D=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','..','assets','art',''); J=json.load(open(D+'art.json')); o='out/'
os.makedirs(D+'combat/lottatori',exist_ok=True); os.makedirs(D+'combat/sfondo',exist_ok=True); os.makedirs(D+'combat/effetti',exist_ok=True)
def put(src,dst):
    im=Image.open(src).convert('RGBA'); cols=im.getcolors(256)
    if cols: 
        pal=[c for _,c in cols]; idx={c:i for i,c in enumerate(pal)}; p=Image.new('P',im.size); p.putdata([idx[c] for c in im.getdata()]); p.putpalette([v for c in pal for v in c[:3]]+[0]*(768-3*len(pal)),'RGB')
        p.save(dst,transparency=bytes([c[3] for c in pal]),optimize=False)
    else: im.save(dst)
def main():
    F={}
    import numpy as np, varianti, export, bestie, seconda, nuove, colossi
    KEEP=['robot','robot_squadra','robot_modulare','robot_nero','invasori']+list(bestie.MODELS)+list(nuove.MODELS)+list(colossi.MODELS)+list(seconda.MODELS)
    for f in sorted(glob.glob(o+'*.json')):
        k=os.path.basename(f)[:-5]
        if k not in KEEP: continue
        d=json.load(open(f))
        if True:        # le misure si rifanno sempre dai disegni
            a=np.array(Image.open(o+k+'.png').convert('RGBA')); w,h=d['size']; ims=[a[(i//d['cols'])*h:(i//d['cols']+1)*h,(i%d['cols'])*w:(i%d['cols']+1)*w] for i in range(max(x['start']+x['count'] for x in d['anims'].values()))]
            d['misure']=export.measures(ims,d['anims'],d['anchor']); [d.__setitem__('misure'+x,export.measures(ims,d['anims'],d['anchor'],x)) for x in export.SUFFISSI(k)]; json.dump(d,open(f,'w'))
        if k in varianti.T: d['tinte']=varianti.table(k)
        if k in varianti.COMUNI: d['generale']=varianti.generale(k)
        put(o+k+'.png',D+f'combat/lottatori/{k}.png'); d['image']=f'combat/lottatori/{k}.png'; F[k]=d
    E=json.load(open(o+'effetti.json'))
    for k,d in E.items(): put(o+k+'.png',D+f'combat/effetti/{k}.png'); d['image']=f'combat/effetti/{k}.png'
    C={}
    for parte in('piccoli','nidi'):      # la Covata: i piccoli e il nido
        if not os.path.exists(o+parte+'.json'): continue
        C[parte]=json.load(open(o+parte+'.json'))
        for k,d in C[parte].items(): n=('piccoli_' if parte=='piccoli' else 'nido_')+k; put(o+n+'.png',D+f'combat/lottatori/{n}.png'); d['image']=f'combat/lottatori/{n}.png'
    S={}
    for k in('cielo','sole','nuvole_a','nuvole_b','monti','citta_lontana','citta','luci','strada','primo_piano'): put(o+k+'.png',D+f'combat/sfondo/{k}.png'); S[k]=f'combat/sfondo/{k}.png'
    put(o+'icone_scontro.png',D+'combat/icone_scontro.png')
    J['combat']['boss']=J['combat'].get('boss',{})|dict(pixel_height=200,lottatori={**J['combat'].get('boss',{}).get('lottatori',{}),**F},**C,effetti={**J['combat'].get('boss',{}).get('effetti',{}),**E},sfondo=S,icone=dict(image='combat/icone_scontro.png',size=[48,48],names=json.load(open(o+'icone.json'))))
    json.dump(J,open(D+'art.json','w'),ensure_ascii=False,indent=1)
    for p in glob.glob(D+'combat/lottatori/*.png'):
        if os.path.basename(p)[:-4] not in J['combat']['boss']['lottatori'] and not os.path.basename(p).startswith(('piccoli_','nido_')):
            os.remove(p); os.path.exists(p+'.import') and os.remove(p+'.import')
    print(sorted(F), sum(os.path.getsize(p) for p in glob.glob(D+'combat/**/*.png',recursive=True))//1024,'KB')
if __name__=='__main__': main()
