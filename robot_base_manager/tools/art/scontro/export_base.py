"""export_base.py - Disegna tutta la base: stanze animate, personale, ritratti, segnali, terreno. → out/base/"""
import numpy as np, json, os, sys, time
from multiprocessing import Pool
from PIL import Image
import robot, terreno, segni, volti as vt
from stanze import *; from persone import *; from posti import POSTI
O='out/base/'
FR={k:8 for k in FUN}; FR.update(RADAR=12,STABILIZZATORE=12)
def fila(ims): o=Image.new('RGBA',(sum(i.width for i in ims),ims[0].height)); x=0; [(o.paste(i,(sum(j.width for j in ims[:n]),0))) for n,i in enumerate(ims)]; return o
def colonna(ims): o=Image.new('RGBA',(ims[0].width,sum(i.height for i in ims))); [o.paste(i,(0,sum(j.height for j in ims[:n]))) for n,i in enumerate(ims)]; return o
def striscia(k,**o):
    fs=[];luci=[]
    for i in range(FR[k]): im,s=disegna(k,i/FR[k],**o); fs.append(Image.fromarray(im)); luci.append(s.luci)
    # una luce che cambia colore o posto da un fotogramma all'altro tiene l'elenco dei valori
    L=[]
    for n in range(len(luci[0])):
        v=[l[n] for l in luci]; L.append(v[0] if all(x==v[0] for x in v) else [v[0][0],v[0][1],v[0][2],[x[3] for x in v],v[0][4]])
    return fila(fs),L
def stanza(k):
    n=k.lower(); info=dict(frames=FR[k],fps=8 if FR[k]==8 else 10,image=f'base/stanze/{n}.png')
    if k=='GENERATORE': r=[striscia(k,tesi=t) for t in range(6)]; im=colonna([a for a,_ in r]); info.update(varianti=6,lights=[l for _,l in r])
    elif k=='ACCUMULATORE': r=[striscia(k,carica=t) for t in range(5)]; im=colonna([a for a,_ in r]); info.update(varianti=5,lights=[l for _,l in r])
    elif k=='MAGAZZINO': r=[striscia(k,ricambi=t) for t in range(10)]; im=colonna([a for a,_ in r]); info.update(varianti=10,lights=[l for _,l in r])
    elif k=='CELLA': r=[striscia(k,aperte=t+1) for t in range(3)]; im=colonna([a for a,_ in r]); info.update(varianti=3,lights=[l for _,l in r],alcoves=[[28+j*28.2,13,25,33] for j in range(3)])      # le nicchie, da dietro la barriera
    elif k=='SALA_TRASMISSIONI': r=[striscia(k,onda_=t) for t in range(2)]; im=colonna([a for a,_ in r]); info.update(varianti=2,lights=[l for _,l in r])
    else: im,l=striscia(k); info.update(varianti=1,lights=[l])
    if k in DAVANTI: Image.fromarray(disegna_davanti(k)).save(O+f'stanze/{n}_davanti.png'); info['front']=dict(image=f'base/stanze/{n}_davanti.png')
    q=POSTI[k]; W=Image.open if 0 else im.width//FR[k]; info['spots']=q['spots']; info['walk']=q.get('walk',[10,W-11,48]); 
    if 'beds' in q: info['beds']=q['beds']
    if k=='HANGAR':
        rr=[]
        for t in('titano','squadra','modulare'): rr.append(Image.fromarray(render(robot.build({},tipo=t),robot.MATS,112,156,(56,149),0,pitch=-7,ss=4,zoom=1.16,rim=0.5,key=KEY,sun=(0.8,0.4,-0.2))))
        fila(rr).save(O+'stanze/hangar_robot.png'); info['robot']='base/stanze/hangar_robot.png'
    im.convert('RGB').save(O+f'stanze/{n}.png'); return k,info
def corpi(rt):
    r,t=rt; fs=[];of=[]
    for p in POSE:
        for i in range(NF): im,h=rcorpo(r,posa(p,2*np.pi*i/NF),t); fs.append(Image.fromarray(im)); of.append(h)
    return fila(fs),of
def teste(n):
    """una riga per ruolo e per variante: la prima (i Piloti) è a testa nuda, le altre hanno il cappello del ruolo"""
    return colonna([Image.fromarray(rtesta(n,v,r)) for r in RUOLI for v in range(NT)]),colonna([vt.ritratto(n,r) for r in RUOLI])
if __name__=='__main__':
    t0=time.time(); os.makedirs(O+'stanze',exist_ok=True); os.makedirs(O+'personale',exist_ok=True); solo=sys.argv[1:]
    J=json.load(open('out/base.json')) if os.path.exists('out/base.json') else dict(rooms={})
    with Pool(2) as p:
        if not solo or 'stanze' in solo or any(k in FUN for k in solo):
            for k,i in p.imap_unordered(stanza,[k for k in FUN if not any(s in FUN for s in solo) or k in solo],1): J['rooms'][k]=i; print(k,round(time.time()-t0),flush=True)
        if not solo or 'personale' in solo:
            c=p.map(corpi,[(r,t) for r in RUOLI for t in range(3)],1); colonna([a for a,_ in c]).save(O+'personale/corpi.png'); v=p.map(teste,list(VOLTI),2); fila([a for a,_ in v]).save(O+'personale/volti.png'); fila([b for _,b in v]).convert('RGB').save(O+'personale/ritratti.png')
            fila([Image.fromarray(segni.segno(n)) for n in segni.SEGNI]).save(O+'segnali.png'); fila([Image.fromarray(segni.fumetto(n)) for n in segni.FUM]).save(O+'personale/fumetti.png')
            # quale volto usa ogni posa: 0 normale, 2 in basso, 3 beve, 4 dorme… (per fotogramma)
            teste=[]
            for n in POSE:
                for i in range(NF): v=posa(n,2*np.pi*i/NF)['testa']; teste.append(1 if n=='medita' else v)
            J['sprite']=dict(size=list(CORPO),anchor=list(CA),frames=NF,fps=5,poses=POSE,roles=RUOLI,body='base/personale/corpi.png',head_size=list(TESTA),head_anchor=list(TA),heads='base/personale/volti.png',head_variants=NT,names=list(VOLTI),builds=[tipo_di(n) for n in VOLTI],head_of=teste,head_at=[[list(x) for x in o] for _,o in c],bare=['dorme','a_letto','medita'],portraits='base/personale/ritratti.png',portrait_size=[80,80])
            J['icons']=dict(image='base/personale/fumetti.png',size=[15,17],names=list(segni.FUM)); J['signs']=dict(image='base/segnali.png',size=[15,15],names=list(segni.SEGNI)); print('personale',round(time.time()-t0),flush=True)
    json.dump(J,open('out/base.json','w'),ensure_ascii=False,indent=1); print('fatto',round(time.time()-t0))
