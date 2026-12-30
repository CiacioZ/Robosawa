"""soldati.py - I soldati che le nazioni mandano a difendere il Cantiere (Atto III, rivale arrestato): i corpi degli Addetti
Sicurezza in tuta verde oliva e i volti del personale sotto un elmetto azzurro. Quattro soldati (una riga l'uno), le pose POSE.
  python3 soldati.py                    anteprima_soldati.png
  python3 soldati.py esporta CARTELLA   scrive soldati.png in CARTELLA/base/incursioni (assets/art) e aggiorna art.json"""
import numpy as np, json, os, sys
from PIL import Image
import persone as P, volti as V
POSE=['attesa','cammina','guardia','mira']; CHI=['Ryoma','Jun','Tetsuya','Daijiro']; NF=P.NF
V.VESTI['SOLDATO']=('#73803e','#465028','#a2ae62','#4f9fe0','#2a649c','#a4dcfa')
V.SOTTO['SOLDATO']="-20,33 19,33! 27,29 36,25.5 48,24.5 62,28! 66,32 110,32 110,120 -20,120"
_cap=V.cappello
def cappello(T,ruolo,solo=False):
    if ruolo!='SOLDATO': return _cap(T,ruolo,solo)
    n,F=V.N,T.metti
    def pezzo(p,c,sh=2.6,luce=None): m=T.forma(p); F(m,n[c+'1']); F(V.ombra(T,m,-sh,sh*0.7),n[c+'2']); luce and F(m&T.forma(luce),n[c+'3']); F(T.bordo(m,1.0),n['ink']); return m
    pezzo("18.6,38.6! 17.4,17.0 28.0,3.6 44.0,0.6 58.6,5.0 66.0,16.6 67.0,30.4! 56.0,25.6 43.0,24.6 31.0,27.4 27.4,39.0!",'b',luce="47,3.0! 57,7.6 61.6,16.0! 54.0,11.4")
    pezzo("16.0,35.4! 18.0,30.0 30.0,25.0 44.0,22.4 58.0,23.6 69.6,28.6! 69.0,32.4! 57.0,27.6 43.6,26.8 31.0,29.4 20.0,36.6!",'b',sh=1.6)
    m=T.forma("25.6,38.0! 28.6,38.0! 33.6,60.4! 41.0,66.0! 40.0,68.0! 31.6,62.4!"); F(m,n['a2'])
V.cappello=cappello
def tavola():
    """la tuta: verde oliva al posto del blu, cuoio al posto del bianco"""
    D=dict(P.D); a=V.VESTI['SOLDATO']; D['ADDETTO_SICUREZZAa']=P.CEL(*a[:3]); D['ADDETTO_SICUREZZAb']=P.CEL('#5c4a34','#342618','#8c7454'); D['bianco']=P.CEL('#4c4230','#2a2218','#7c6c4c'); D['oro_']=P.CEL('#4f9fe0','#2a649c','#a4dcfa'); return D
def figura(nome,posa,i):
    vecchia=P.D; P.D=tavola()
    try: q=P.posa(posa,2*np.pi*i/NF); im,(x,y)=P.rcorpo('ADDETTO_SICUREZZA',q,P.tipo_di(nome))
    finally: P.D=vecchia
    h=P.rtesta(nome,q['testa'],'SOLDATO'); pad=Image.new('RGBA',(P.CORPO[0]+60,P.CORPO[1]+60)); pad.alpha_composite(Image.fromarray(im),(30,30)); pad.alpha_composite(Image.fromarray(h),(30+P.CA[0]+x-P.TA[0],30+P.CA[1]+y-P.TA[1]))
    return pad.crop((30,30,30+P.CORPO[0],30+P.CORPO[1]))
def foglio():
    o=Image.new('RGBA',(P.CORPO[0]*len(POSE)*NF,P.CORPO[1]*len(CHI)))
    for r,nome in enumerate(CHI):
        for c,p in enumerate(POSE):
            for i in range(NF): o.paste(figura(nome,p,i),((c*NF+i)*P.CORPO[0],r*P.CORPO[1]))
    return o
if __name__=='__main__':
    f=foglio()
    if len(sys.argv)>2 and sys.argv[1]=='esporta':
        D=sys.argv[2]; f.save(os.path.join(D,'base/incursioni/soldati.png'),optimize=True); p=os.path.join(D,'art.json'); J=json.load(open(p))
        J['raids']['soldiers']=dict(image='base/incursioni/soldati.png',size=list(P.CORPO),anchor=list(P.CA),frames=NF,poses=POSE,looks=len(CHI)); json.dump(J,open(p,'w'),indent=1,ensure_ascii=False); print('soldati',f.size)
    else:
        o=Image.new('RGBA',(f.width,f.height),(84,92,110,255)); o.alpha_composite(f); o.resize((o.width*2,o.height*2),0).save('anteprima_soldati.png')
