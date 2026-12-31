"""export.py - Disegna tutti i fotogrammi dei lottatori e li impacchetta in griglie, con i punti
utili al gioco (bocca, petto, pugno) in pixel dall'ancora."""
import sys,json,os,numpy as np
from PIL import Image
import bestie,seconda,nuove,colossi; from anims import *; from engine import render,rx,ry
COLS=12
SUNR,KEYR=(0.95,0.25,-0.15),(0.30,0.85,0.42); SUNL,KEYL=(-0.95,0.25,-0.15),(-0.25,0.85,0.45)
def project(p,view,zoom,pitch=3):
    C=(rx(-pitch)@ry(view))[:3,:3]; v=C@np.asarray(p,float); return [round(float(v[0]*zoom),1),round(float(-v[1]*zoom),1)]
def pack(ims,path):
    h,w=ims[0].shape[:2]; r=(len(ims)+COLS-1)//COLS; s=np.zeros((h*r,w*COLS,4),np.uint8)
    for i,im in enumerate(ims): s[(i//COLS)*h:(i//COLS+1)*h,(i%COLS)*w:(i%COLS+1)*w]=im
    im=Image.fromarray(s); q=im.quantize(255,method=Image.Quantize.FASTOCTREE) if False else im
    cols={tuple(c) for c in s.reshape(-1,4)[s.reshape(-1,4)[:,3]>0]}; q.save(path,optimize=False); return len(cols)
def measures(ims,an_,an,suf=''):
    """altezza, centro, punto dove arrivano i colpi, larghezza a terra, sporgenza nell'attacco (pixel dai piedi).
    suf: '_terra' per i Volanti tirati giù, '_1' e '_2' per i Colossi piegati e crollati"""
    if suf: an_={k[:-len(suf)]:v for k,v in an_.items() if k.endswith(suf)}
    A=ims[an_['idle']['start']][...,3]>0; ys,xs=np.nonzero(A); top=max(int(an[1]-np.nonzero((ims[an_[n]['start']+an_[n]['count']-1][...,3]>0).any(1))[0].min()) for n in('idle','carica_carica') if n in an_); m=A.sum(); cx,cy=xs.sum()/m-an[0],ys.sum()/m-an[1]
    row=np.nonzero(A[int(round(cy+an[1]))])[0]-an[0]; low=xs[ys>=an[1]-12]; side=-1 if 'carica' in an_ else 1; edge=row.min() if side<0 else row.max()
    r=dict(alto=top,centro=[round(float(cx)),round(float(cy))],bersaglio=[round(float(edge*0.55+cx*0.45)),round(float(cy))],ombra=int((low.max()-low.min())/2) if len(low)>8 else 0)
    if 'idle_terra' in an_ or suf=='_terra':      # i Volanti colpiti in aria: quanto manca a terra
        for n in('colpito','sconfitto'):
            if n in an_: f=ims[an_[n]['start']+an_[n]['count']-1][...,3]>0; r['altezza_'+n]=max(int(an[1]-np.nonzero(f.any(1))[0].max()),0)
    if 'carica' in an_: c=ims[an_['carica']['start']+an_['carica']['count']-1][...,3]>0; r['slancio']=int(-(np.nonzero(c.any(0))[0].min()-an[0]))
    return r
# i Volanti a terra: le stesse pose con terra = 1
GIU=lambda p: dict(p,terra=1)
TERRA={'idle_terra':([GIU(p) for p in loop(kidle,6)],6,1),'carica_carica_terra':(frames([GIU(kidle(0)),(3,GIU(KROAR),'out')],nuove.POSE),10,0),
 'carica_terra':(frames([GIU(KROAR),(3,GIU(KCLAW),'in')],nuove.POSE),14,0),'colpito_terra':(frames([GIU(kidle(0)),(2,GIU(KHIT),'out')],nuove.POSE),12,0)}
VOLANTI=('cometar','aquilonix','albatrax','quetzalor','nekrovolt'); COVATA=('istrikora','oktopandra','tarantessa','gelatrix','kobrana')
SUFFISSI=lambda kind: ('_terra',) if kind in VOLANTI else ('_1','_2') if kind in colossi.MODELS else ()
def piccoli(kind,out='out/'):
    """i piccoli della Covata: la madre al 40%, con la corsa, il morso e il colpo che li fa volare via"""
    A=dict(corsa=(loop(kidle,6),9,1),morso=(frames([KROAR,(2,KCLAW,'in')],kaiju.POSE),12,0),via=(frames([kidle(0),(1,KHIT,'out')],kaiju.POSE),12,0)); an_={}; ims=[]; size,an=(100,80),(50,72)
    for n,(fr,fps,lp) in A.items(): an_[n]=dict(start=len(ims),count=len(fr),fps=fps,loop=bool(lp)); ims+=[render(nuove.build(kind,p),nuove.PAL[kind],*size,(an[0]+int(nuove.SHIFT.get(kind,0)*0.4),an[1]),nuove.VIEW[kind],pitch=3,zoom=nuove.ZOOM[kind]*0.40,rim=0.42,sun=SUNL,key=KEYL,ss=3) for p in fr]
    pack(ims,f'{out}piccoli_{kind}.png'); return dict(size=size,anchor=an,cols=COLS,anims=an_)
def nidi(kind,out='out/'):
    size,an=(130,100),(65,86); ims=[render(nuove.nido(kind,st),nuove.NIDI[kind],*size,an,-38,pitch=12,zoom=1.15,rim=0.42,sun=SUNL,key=KEYL,ss=3) for st in(0,1)]
    for im in ims: im[an[1]+7:]=0        # il fondo è a terra
    pack(ims,f'{out}nido_{kind}.png'); return dict(size=size,anchor=an,cols=COLS)
def run(kind,out='out/'):
    info={}; ims=[]
    if kind in('robot','robot_squadra','robot_modulare'):
        A=ROBOT; size,an,view,zoom=(190,165),(88,156),48,1.08; tipo=kind[6:] or 'titano'
        mk=lambda p:robot.build(p,tipo=tipo); mats=robot.MATS; L=dict(sun=SUNR,key=KEYR)
    elif kind=='robot_nero':
        m={'idle':'idle','carica_carica':'maglio_carica','carica':'maglio','raffica_carica':'raggio_carica','raffica':'raggio','accumulo':'finale','guardia':'scudo','colpito':'colpito','sconfitto':'ko'}
        A={k:ROBOT[v] for k,v in m.items()}; A['carica']=([dict(p,nofist=0) for p in A['carica'][0]],16,0)
        size,an,view,zoom=(250,200),(122,190),-48,1.18; mk=lambda p:robot.build(p,True); mats=robot.BLACK; L=dict(sun=SUNL,key=KEYL)
    elif kind in bestie.MODELS:
        A=dict(BOSS,**TERRA) if kind in VOLANTI else BOSS; size,an=((320,236),(160+bestie.SHIFT.get(kind,0),222)) if kind in VOLANTI else ((270,200),(134+bestie.SHIFT.get(kind,0),190)); view=bestie.VIEW.get(kind,-55); zoom=bestie.ZOOM[kind]; mk=lambda p:bestie.build(kind,p); mats=bestie.PAL[kind]; L=dict(sun=SUNL,key=KEYL,ss=3)
    elif kind in nuove.MODELS:
        A=dict(BOSS,**TERRA) if kind in VOLANTI else BOSS; (w,h),(ax,ay)=nuove.GRANDE if kind in VOLANTI else ((270,200),(134,190)); size,an=(w,h),(ax+nuove.SHIFT.get(kind,0),ay)
        view,zoom=nuove.VIEW[kind],nuove.ZOOM[kind]; mk=lambda p:nuove.build(kind,p); mats=nuove.PAL[kind]; L=dict(sun=SUNL,key=KEYL,ss=3)
    elif kind in colossi.MODELS:
        A=colossi.anims(kind); size,an,view,zoom=(540,270),(290,246),colossi.VIEW[kind],colossi.ZOOM[kind]; mk=lambda p:colossi.build(kind,p); mats=colossi.PAL[kind]; L=dict(sun=SUNL,key=KEYL,ss=3)
    elif kind in seconda.MODELS:
        A=BOSS; size,an,view,zoom=[seconda.VISTA[k] for k in('size','an','view','zoom')]; mk=lambda p:seconda.MODELS[kind](dict(kaiju.POSE,**p)); mats=seconda.PAL; L=dict(sun=SUNL,key=KEYL,ss=3)
    else:
        A=BOSS; size,an,view,zoom=(250,200),(122,190),-55,1.18; mk=lambda p:kaiju.build(kind,p); mats=kaiju.PAL[kind]; L=dict(sun=SUNL,key=KEYL)
    an_={}
    for name,(fr,fps,lp) in A.items():
        an_[name]=dict(start=len(ims),count=len(fr),fps=fps,loop=bool(lp))
        for i,p in enumerate(fr):
            m=mk(p); ims.append(render(m,mats,*size,an,view,pitch=3,zoom=zoom,rim=colossi.LUCE.get(kind,0.42),**L))
            if i==len(fr)-1 or lp and i==0:
                pt={}
                if hasattr(m,'core'): pt['petto']=project(m.core,view,zoom); pt['pugno']=project(m.fists[-1],view,zoom)
                if hasattr(m,'mouth'): pt['bocca']=project(m.mouth,view,zoom)
                an_[name]['punti']=pt
            if i==0 and name.startswith('idle') and hasattr(m,'parti'): info[name[4:]]={k:[round(v) for v in project(x,view,zoom)] for k,x in m.parti.items()}      # dove si colpisce
            if i==0 and name in('idle','idle_terra') and kind in nuove.ALI: info[name[4:]]['braccia']=list(nuove.ALI[kind][name!='idle'])
    n=pack(ims,f'{out}{kind}.png'); json.dump(dict(size=size,anchor=an,cols=COLS,misure=measures(ims,an_,an),**{'misure'+x:measures(ims,an_,an,x) for x in SUFFISSI(kind)},**({'parti':info} if info else {}),anims=an_),open(f'{out}{kind}.json','w')); print(kind,len(ims),'fotogrammi',n,'colori',flush=True)
if __name__=='__main__':
    os.makedirs('out',exist_ok=True)
    if sys.argv[1:]==['covata']:
        json.dump({k:piccoli(k) for k in COVATA},open('out/piccoli.json','w')); json.dump({k:nidi(k) for k in COVATA},open('out/nidi.json','w')); sys.exit()
    for k in sys.argv[1:] or ['robot','robot_squadra','robot_modulare','robot_nero','invasori']+list(bestie.MODELS)+list(nuove.MODELS)+list(colossi.MODELS)+list(seconda.MODELS): run(k)
