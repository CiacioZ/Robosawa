"""persone.py - Il personale sulla mappa, nello stile dei cartoni di robot degli anni '70 e '80: figure slanciate, colletti
ampi, stivali e guanti coi risvolti, pantaloni a zampa, ombra netta. I corpi sono modelli 3D (6 ruoli × 3 corporature ×
19 pose × 4 fotogrammi); le teste sono gli stessi disegni dei ritratti (volti.py), in piccolo."""
import numpy as np, sys, json, os
from PIL import Image
from engine import *
from stanze import COM,G
from kit import at,unit
from rodovetro import Tav
import volti
from volti import VOLTI,VESTI,PELLE,CAP,RUOLI,tono,hx,INK as CHINA
POSE=['attesa','cammina','chiave','pc','martello','ampolla','cartella','rilassa','sciopero','dorme','a_letto','seduto','folle','medita','guardia','brinda','mira','mangia','vassoio','afferra']
NF=4; CORPO=(52,52); CA=(22,47); TESTA=(34,32); TA=(16,23); KT=0.235
SG=dict(sun=(0.8,0.4,-0.2),key=(0.45,0.80,0.50)); VISTA=40
def CEL(base,ombra,luce,scuro=None):
    """materiale da rodovetro: tinta piatta, un'ombra e un filo di luce"""
    return Mat([scuro or tono(ombra,0.62),ombra,ombra,base,base,luce],rim=luce,spec=0.0)
D=dict(COM)
for _r in RUOLI: a_=VESTI[_r]; D[_r+'a']=CEL(*a_[:3]); D[_r+'b']=CEL(*a_[3:])
D.update(bianco=CEL('#f6f6f0','#a8b4cc','#ffffff','#5c6484'),oro_=CEL('#f4c43c','#a86c1c','#fff0a0'),nero_=CEL('#343446','#1c1a2a','#646c90','#100e18'),blu_=CEL('#34508c','#1c2850','#6484c0'),cuoio=CEL('#8c5430','#4c2a1c','#c4885c'),mano=CEL('#e8ae7e','#b06c48','#ffd8b0'),ferro=CEL('#b8c4d0','#647488','#f4f8ff'),lampo_=Mat(['#ff9c20','#ffd850','#fff6b0','#ffffff'],glow=True),rosso_=CEL('#dc3424','#8c1828','#ff7c50'),vetro=CEL('#a8f0e0','#48b0a0','#ffffff'))
# (busto, braccia, gambe, scarpe, guanti, colletto)
VEST=dict(PILOTA=('PILOTAa','PILOTAa','PILOTAa','PILOTAb','PILOTAb','PILOTAb'),TECNICO_HANGAR=('TECNICO_HANGARa','TECNICO_HANGARa','TECNICO_HANGARa','nero_','TECNICO_HANGARb','TECNICO_HANGARb'),MANUTENTORE_BASE=('MANUTENTORE_BASEa','bianco','MANUTENTORE_BASEa','cuoio','cuoio','bianco'),ADDETTO_SICUREZZA=('ADDETTO_SICUREZZAa','ADDETTO_SICUREZZAa','ADDETTO_SICUREZZAa','nero_','bianco','ADDETTO_SICUREZZAb'),TECNICO_LABORATORIO=('TECNICO_LABORATORIOa','TECNICO_LABORATORIOa','blu_','nero_','mano','TECNICO_LABORATORIOb'),MEDICO=('MEDICOa','MEDICOa','bianco','MEDICOa','mano','bianco'))
Q0=dict(lean=0,twist=0,legL=(0,0),legR=(0,0),armL=(0,10,10),armR=(0,10,10),lift=0,sit=0,view=VISTA,roll=0,spl=7)
def posa(n,a):
    s,c=np.sin(a),np.cos(a); q=dict(Q0); q['testa']=0; q['prop']=None
    if n=='attesa': q.update(armL=(4+3*s,12,14),armR=(-4+3*s,12,16),lean=1.0*s,legL=(3,2),legR=(-3,2))
    elif n=='guardia': q.update(armL=(-28,14,58),armR=(-28,14,58),lean=-2+0.6*s,spl=9,testa=0)
    elif n=='cammina': q.update(legL=(30*s,18+26*max(0,c)),legR=(-30*s,18+26*max(0,-c)),armL=(-30*s,8,24),armR=(30*s,8,24),lean=5,lift=0.4*abs(c))
    elif n=='chiave': q.update(armR=(84+10*s,6,18+14*s),armL=(70+6*s,4,34),lean=6,testa=0,prop='chiave',legL=(10,8),legR=(-8,6))
    elif n=='pc': q.update(armL=(62+5*s,4,26-6*s),armR=(62-5*s,4,26+6*s),lean=5,testa=2,legL=(2,2),legR=(-4,2))
    elif n=='martello': k=[150,110,58,96][int(round(a/(2*np.pi)*NF))%NF]; q.update(armR=(k,8,26 if k>100 else 6),armL=(52,6,40),lean=[-4,4,14,6][int(round(a/(2*np.pi)*NF))%NF],testa=2,prop='martello',legL=(14,10),legR=(-12,8))
    elif n=='ampolla': q.update(armR=(76+6*s,8,40),armL=(48-6*s,8,60),testa=2 if s<0 else 0,prop='ampolla',lean=3)
    elif n=='cartella': q.update(armL=(48,2,66+2*s),armR=(48+2*s,2,62),testa=2,prop='cartella',lean=3)
    elif n=='rilassa': k=max(0,s); q.update(sit=1,armR=(46+50*k,8,46+50*k),armL=(22,14,40),testa=3 if k>0.6 else 0,prop='tazza',lean=-2)
    elif n=='brinda': k=max(0,s); q.update(armR=(50+50*k,8,50+46*k),armL=(-6+3*s,14,20),testa=3 if k>0.6 else 0,prop='tazza',lean=-1,legL=(4,3),legR=(-5,4))
    elif n=='sciopero': q.update(armR=(118+8*s,6,40),armL=(150+26*s,12,14+20*max(0,s)),testa=5,prop='cartello',lift=0.8*max(0,s),legL=(6,4),legR=(-8,4))
    elif n in('dorme','a_letto'): q.update(giu=1,view=0,resp=s,testa=4 if n=='dorme' else 6)
    elif n=='mira': k=int(round(a/(2*np.pi)*NF))%NF==1; q.update(armR=(88+9*k,-3,3+10*k),armL=(74+8*k,-20,22),legL=(17,7),legR=(-17,5),lean=4-3*k,prop='lampo' if k else 'pistola',view=52)
    elif n=='mangia': k=max(0,s); q.update(sit=1,armR=(40+58*k,2,72+22*k),armL=(44+6*k,4,74),testa=1 if k>0.6 else 2,prop='ciotola',lean=6-3*k)
    elif n=='vassoio': k=max(0,s); q.update(armL=(34+2*c,4,58),armR=(44+50*k,4,50+44*k),testa=1 if k>0.6 else 2,prop='vassoio',lean=1,legL=(3,2),legR=(-4,3))
    elif n=='afferra': q.update(armL=(86+7*s,-8,10+6*c),armR=(74-7*s,-6,20-6*c),legL=(28+3*s,16),legR=(-24+3*s,12),lean=11+3*s,testa=5,view=50)      # tiene fermo un intruso
    elif n=='seduto': q.update(sit=2,armL=(62,-6,34),armR=(62,-6,34),lean=16+1.5*s,testa=2)
    elif n=='folle': q.update(armL=(140+30*s,34,30+20*c),armR=(140-30*s,34,30-20*c),lean=8*c,lift=1.2*max(0,s),testa=5,legL=(16*s,14),legR=(-16*s,14))
    elif n=='medita': q.update(sit=3,armL=(26,30,36),armR=(26,30,36),lift=0.6*s,testa=4 if True else 0,view=26)
    return q
def corpo(r,q,tipo=0):
    """origine = i piedi; tipo 0 slanciato, 1 donna, 2 massiccio. Ritorna il modello e la matrice del collo"""
    m=Model(); bu,br,ga,sc,gu,co=VEST[r]; TH,SH=5.3,5.3; f1,f2=tipo==1,tipo==2; larg=(3.0,2.45,4.0)[tipo]; sp=(4.0,3.3,5.0)[tipo]; kg=(1.0,0.90,1.22)[tipo]; oro='oro_'
    if q.get('giu'):                                # sdraiato sotto la coperta, testa a sinistra
        c=VEST[r][0] if r not in('TECNICO_LABORATORIO','PILOTA') else r+'b'; h=0.35*q['resp']; g=0.5 if f2 else 0
        m.group().box(tr(12.0,1.3,0),8.4,1.4,5.0,c,r=1.0); m.ell(tr(7.6,2.2+h*0.5,0),4.6,3.0+h+g,4.4,c,k=1.6); m.ell(tr(13.2,2.0,0),6.2,2.2+h*0.4+g,4.0,c,k=1.6); m.ell(tr(18.6,2.4,0),2.0,2.6,3.2,c,k=1.2); m.group().box(tr(4.6,2.7+h*0.4,0.2),1.5,2.5,4.8,'bianco',r=0.9); return m,tr(1.2,2.7,0.5)@rz(90)
    def legs(root):
        out=[]
        for s,(f,k) in((-1,q['legL']),(1,q['legR'])): H=root@tr(s*1.7*kg,0,0)@rz(s*q['spl']*0.6)@rx(-f); K=H@tr(0,-TH,0)@rx(k); out.append((s,H,K,K@tr(0,-SH,0),f,k))
        return out
    if q['sit']==1: q=dict(q,legL=(78,70),legR=(70,76))
    if q['sit']==2: q=dict(q,legL=(122,128),legR=(116,124))
    if q['sit']==3: q=dict(q,legL=(82,20),legR=(82,20))
    base=tr(0,20,0); L=legs(base); low=min(l[3][1,3] for l in L)-1.1; root=tr(0,20-low+q['lift'],0)
    if q['sit']==1: root=tr(0,9.0,0)
    if q['sit']==2: root=tr(0,2.4,-1)
    if q['sit']==3: root=tr(0,3.6+q['lift'],0)
    alti=r in('PILOTA','ADDETTO_SICUREZZA')          # stivali alti; gli altri hanno i pantaloni a zampa
    for s,H,K,A,f,k in legs(root):
        if q['sit']==3:                             # gambe incrociate
            m.group().limb((s*2.2,root[1,3]-0.6,1),(s*6.0,1.8+q['lift'],3.4),2.0*kg,1.7,ga); m.limb((s*6.0,1.8+q['lift'],3.4),(-s*1.0,1.4+q['lift'],5.0),1.7,1.3,sc if alti else ga,k=0.5); m.group().ell(tr(-s*1.6,1.5+q['lift'],5.4),1.8,1.2,1.3,sc); continue
        m.group().limb(at(H,0,0,0),at(K,0,0,0),1.95*kg,1.5*kg,ga); F=A@rx(-(k-f))
        if alti: m.limb(at(K,0,0,0),at(K,0,-1.2,0),1.5*kg,1.4*kg,ga,k=0.5); m.group().limb(at(K,0,-1.6,0),at(A,0,0.4,0),1.55*kg,1.35,sc); m.group().spike(K@tr(0,-2.3,0),1.45*kg,2.1*kg,1.5,sc)
        else: m.limb(at(K,0,0,0),at(K,0,-2.4,0),1.5*kg,1.4*kg,ga,k=0.5); m.spike(K@tr(0,-SH+0.1,0.1),2.45*kg,1.35*kg,3.8,ga,k=0.6)
        m.group().box(F@tr(0,-0.15,0.95),1.35,1.05,2.6,sc,r=0.8)
    W=root@tr(0,0.6,0)@ry(q['twist'])@rx(q['lean'])@rz(q['roll'])
    m.group().ell(W@tr(0,0.2,0),larg*(1.12 if f1 else 0.98),2.1,2.3*kg,ga if r!='TECNICO_LABORATORIO' else bu); 
    m.group().box(W@tr(0,5.0,0),larg*0.88,3.9,1.95*kg,bu,r=1.4,tx=1.30 if not f1 else 1.22,tz=1.08)
    if f1: m.ell(W@tr(0,5.5,1.5),larg*0.92,1.5,1.5,bu,k=0.8)
    if f2: m.ell(W@tr(0,2.9,1.0),larg*0.98,2.9,2.7,bu,k=1.2)
    zf=2.1*kg+(0.7 if f1 else 0)
    def cintura(c,fib=oro): m.group().box(W@tr(0,1.3,0),larg*0.98,0.75,2.25*kg+(0.7 if f2 else 0),c,r=0.4); m.group().box(W@tr(0,1.3,2.3*kg+(0.7 if f2 else 0)),1.0,0.9,0.4,fib,r=0.3)
    if r=='PILOTA':
        [m.group().limb(at(W,s*(sp-0.4),7.4,1.3*kg),at(W,0,3.6,zf+0.1),0.62,0.62,oro) for s in(-1,1)]; cintura(co)
    elif r=='TECNICO_HANGAR': cintura(co); m.group().box(W@tr(larg*0.95,0.2,0.8),1.0,1.6,1.3,'cuoio',r=0.5); m.group().box(W@tr(1.3,5.6,zf),0.9,0.8,0.3,'TECNICO_HANGARb',r=0.2)
    elif r=='MANUTENTORE_BASE':
        m.group().box(W@tr(0,7.2,0),larg*1.12,1.6,2.05*kg,'bianco',r=1.1); [m.group().box(W@tr(s*larg*0.58,6.6,0),0.62,2.5,2.35*kg,bu,r=0.3) for s in(-1,1)]; [m.group().ell(W@tr(s*larg*0.58,5.6,zf+0.3),0.6,0.6,0.4,'MANUTENTORE_BASEb') for s in(-1,1)]; m.group().box(W@tr(larg,0.4,0.6),0.9,1.5,1.2,'cuoio',r=0.4)
    elif r=='ADDETTO_SICUREZZA':
        cintura('bianco'); m.group().limb(at(W,-sp*0.8,7.8,1.4*kg),at(W,larg*0.8,2.0,1.9*kg),0.75,0.75,'bianco'); m.limb(at(W,-sp*0.2,5.2,zf),at(W,larg*0.3,3.4,zf),0.75,0.75,'bianco',k=0.3); [m.group().ell(W@tr(s*(sp+0.4),8.2,0),1.7*kg,0.9,1.8,oro) for s in(-1,1)]
    elif r=='TECNICO_LABORATORIO':                   # il camice lungo, aperto davanti, coi risvolti
        m.group().spike(W@tr(0,-6.0,0),4.3*kg,larg*0.95,7.6,bu); m.box(W@tr(0.2,-2.4,4.0),0.75,5.2,2.2,'nero_',r=0.1,op=1); m.group().box(W@tr(0,6.8,zf-0.3),1.15,2.0,0.7,'TECNICO_LABORATORIOb',r=0.4)
    else:                                            # la casacca lunga
        m.group().spike(W@tr(0,-3.0,0),3.4*kg,larg*0.95,4.4,bu); m.group().box(W@tr(0,1.3,0),larg*0.98,0.6,2.2*kg,'bianco',r=0.3); m.group().box(W@tr(1.4,5.6,zf),1.15,0.42,0.35,'rosso_',r=0.1); m.group().box(W@tr(1.4,5.6,zf),0.42,1.15,0.35,'rosso_',r=0.1)
    # il colletto: due ali larghe, o alto e chiuso
    if r in('ADDETTO_SICUREZZA','MANUTENTORE_BASE'): m.group().spike(W@tr(0,7.9,0.1),2.5*kg,2.1,1.7,co)
    else:
        for s in(-1,1): m.group().box(W@tr(s*1.9*kg,8.1,1.25*kg)@rz(-s*24)@ry(s*26)@rx(38),1.75*kg,0.45,1.75,co if r!='TECNICO_LABORATORIO' else bu,r=0.35)
        m.group().spike(W@tr(0,7.9,-0.6),2.3*kg,1.9,1.3,co if r!='TECNICO_LABORATORIO' else 'TECNICO_LABORATORIOb')
    hands={}
    for s,(f,o,e) in((-1,q['armL']),(1,q['armR'])):
        S=W@tr(s*sp,7.7,0)@rx(-f)@rz(s*o); E=S@tr(0,-3.9,0)@rx(-e); h=at(E,0,-3.6,0)
        m.group().limb(at(S,0,0,0),at(E,0,0,0),1.45*kg,1.2*kg,br); m.limb(at(E,0,0,0),h,1.2*kg,1.05*kg,br,k=0.5); m.group().ell(E@tr(0,-4.5,0),1.2*kg,1.3,1.2*kg,gu if gu!='mano' else 'mano'); hands[s]=E@tr(0,-4.6,0)
        if gu in('PILOTAb','bianco','TECNICO_HANGARb','cuoio') and r!='MEDICO': m.group().spike(E@tr(0,-3.9,0),1.15*kg,1.65*kg,1.7,gu)
    p=q['prop']; R=hands[1]; M_=(hands[1][:3,3]+hands[-1][:3,3])/2
    if p=='chiave': m.group().limb(at(R,0,1.2,0),at(R,0,-0.4,5.6),0.7,0.7,'ferro'); m.group().ell(tr(*at(R,0,-0.5,6.4)),1.6,1.6,1.3,'ferro')
    elif p in('pistola','lampo'): m.group().limb(at(R,0,0.6,0.9),at(R,0,-4.4,1.3),0.95,0.8,'ferro'); m.group().limb(at(R,0,0.2,0.4),at(R,0,0.9,-1.6),0.7,0.6,'nero_'); p=='lampo' and m.group().ell(R@tr(0,-6.4,1.4),1.9,2.3,1.9,'lampo_')
    elif p=='martello': m.group().limb(at(R,0,1.4,0),at(R,0,-0.6,6.0),0.65,0.65,'cuoio'); m.group().box(R@tr(0,-0.6,6.6)@rx(8),1.2,2.4,1.2,'ferro',r=0.4)
    elif p=='ampolla': P=tr(*(R[:3,3]+[0,0.8,1.0])); m.group().spike(P,2.0,0.8,3.8,'vetro'); m.group().spike(P@tr(0,0,0.6),1.8,1.2,1.8,'gG')
    elif p=='cartella': m.group().box(tr(*(M_+[0,1.4,1.0]))@rx(-34),3.4,2.6,0.4,'bianco',r=0.2,pat=lambda p_,n:np.where((np.abs(p_[:,1])%1.4)<0.5,-0.3,0).astype(np.float32)); m.box(tr(*(M_+[0,1.2,0.5]))@rx(-34),3.7,2.9,0.4,'cuoio',r=0.2)
    elif p in('ciotola','vassoio'):               # la ciotola del riso nella sinistra (o sul vassoio) e le bacchette nella destra
        b=hands[-1][:3,3]+([0.9,1.2,1.3] if p=='ciotola' else [2.0,2.2,1.9]); m.group().spike(tr(*b),1.3,2.3,1.3,'bianco' if p=='ciotola' else 'rosso_'); m.group().ell(tr(*(b+[0,1.4,0])),1.9,0.9,1.9,'bianco' if p!='ciotola' else 'oro_')
        if p=='vassoio': m.group().box(tr(*(hands[-1][:3,3]+[2.4,0.5,1.8])),4.6,0.5,3.0,'cuoio',r=0.3); m.group().cyl(tr(*(hands[-1][:3,3]+[5.4,2.0,1.4])),0.9,1.2,'vetro',b=0.2)
        h=R[:3,3]; [m.group().limb(h+[0.2+j*0.7,0.2,0.4],h+[-1.6+j*0.5,2.6,2.6],0.34,0.26,'rosso_') for j in(0,1)]
    elif p=='tazza': m.group().cyl(tr(*(R[:3,3]+[0.2,0.9,1.4])),1.1,1.3,'oro_',b=0.3); m.group().ell(tr(*(R[:3,3]+[0.2,2.2,1.4])),1.1,0.5,1.1,'bianco')
    elif p=='cartello': b=R[:3,3]; m.group().limb(b+[0,-3,0],b+[0,7.4,0],0.5,0.5,'cuoio'); m.group().box(tr(*(b+[0,9.2,0.4]))@ry(20),5.6,3.2,0.5,'bianco',r=0.3,pat=lambda p_,n:(np.zeros(len(p_),np.float32),[('rosso_',(np.abs(p_[:,0])<0.7)&(p_[:,1]>-0.9)|((np.abs(p_[:,0])<0.7)&(p_[:,1]<-1.6)))]))
    return m,W@tr(0,8.9,0.3)
def rcorpo(r,q,tipo=0,Z=1.0): 
    m,N=corpo(r,q,tipo); im=render(m,D,*CORPO,CA,q['view'],pitch=-6,zoom=Z,rim=9,ss=5,ink=hx(CHINA),**SG); C=(rx(6)@ry(q['view']))[:3,:3]; v=C@N[:3,3]; return im,(int(round(v[0])),int(round(-v[1])))
# ---- le teste
NT=7      # 0 normale, 1 occhi chiusi, 2 guarda in basso, 3 beve, 4 dorme (sdraiato o in meditazione), 5 grida, 6 sdraiato sveglio
GIRO={2:13,3:-13,4:-90,5:-5,6:-90}
def rtesta(nome,v,ruolo='PILOTA',capp=True):
    """la testa del ritratto ridotta a una dozzina di pixel: si rifanno a mano solo occhi e bocca"""
    p=(43.0,66.0); rot=np.radians(GIRO.get(v,0)); T=Tav(*TESTA,24,scala=KT,ox=TA[0]-p[0]*KT+0.0,oy=TA[1]-p[1]*KT,rot=rot,perno=p); T.piccolo=True
    volti.disegna(T,nome,ruolo,'',corpo=False,capp=capp and v not in(4,6)); V=VOLTI[nome]; pal=volti.tavolozza(V,ruolo); im,_=T.pixel(pal,soglia=0.62)
    on=im[...,3]>0; a=np.pad(on,1); e=(a[:-2,1:-1]|a[2:,1:-1]|a[1:-1,:-2]|a[1:-1,2:])&~on; im[e]=(*hx(CHINA),255)
    def dove(x,y): c,s=np.cos(rot),np.sin(rot); dx,dy=(x-p[0])*KT,(y-p[1])*KT; return TA[0]+dx*c-dy*s,TA[1]+dx*s+dy*c
    n=volti.N; K=lambda k:(*hx(pal[n[k]]),255); ch=(*hx(CHINA),255); W_=(255,255,255,255); iri=K('iri2') if V.get('iride')!='castano' else ch
    def px(x,y,c): 
        if 0<=y<TESTA[1] and 0<=x<TESTA[0]: im[y,x]=c
    ex,ey=dove(40.6,43.6); fx,fy=dove(53.0,43.6); mx,my=dove(49.2,56.6); ex,ey,fx,fy,mx,my=[int(np.floor(q)) for q in(ex,ey,fx,fy,mx,my)]
    if v in(4,6):                  # sdraiato: il viso guarda in su, l'asse degli occhi è verticale
        if v==4: [px(ex+d,ey,ch) for d in(0,)]; px(ex,ey+1,ch); px(fx,fy,ch)
        else: px(ex-1,ey,ch); px(ex,ey,ch); px(ex-1,ey+1,ch); px(ex,ey+1,W_); px(fx-1,fy,ch); px(fx,fy,ch)
        px(mx,my,K('pe2')); return im
    ch2=v in(1,3); c=V.get('tratti',())
    if 'goccia' in c: [px(x,y,K('lente2')) for x in(ex-1,ex) for y in(ey,ey+1)]; [px(x,ey-1,ch) for x in range(ex-2,fx+1)]; [px(fx,y,K('lente2')) for y in(ey,ey+1)]; px(ex-2,ey,ch); px(ex+1,ey,ch); px(ex-1,ey,W_)
    elif ch2: [px(x,ey+1,ch) for x in(ex-1,ex,fx)]
    elif v==2: [px(x,ey,ch) for x in(ex-1,ex,fx)]; px(ex,ey+1,iri); px(fx,ey+1,iri)
    else:
        px(ex-1,ey-1,ch); px(ex,ey-1,ch); px(ex-1,ey,W_); px(ex,ey,iri); px(ex-1,ey+1,W_ if V.get('donna') or v==5 else K('pe')); px(ex,ey+1,ch); px(fx,ey-1,ch); px(fx,ey,iri); px(fx,ey+1,ch)
        if V.get('donna'): px(ex-2,ey-1,ch)
    if 'tondi' in c or 'gatto' in c: px(ex-2,ey,ch); px(ex+1,ey,ch); (not ch2) and px(ex-1,ey+1,K('lente')); px(ex-2,ey-1,ch); px(ex-3,ey-1,ch)
    if v==5: px(mx,my,K('boc')); px(mx-1,my,K('boc')); px(mx,my+1,K('boc'))
    elif v!=3 and not any(q in c for q in('barbone','baffoni','manubrio','pizzo','barba')): px(mx,my,K('lab') if V.get('donna') else K('pe2')); px(mx-1,my,K('pe2'))
    return im
def componi(r,nome,n,a,cap=True):
    q=posa(n,a); im,(x,y)=rcorpo(r,q,tipo_di(nome)); o=Image.new('RGBA',CORPO); v=q['testa']; nuda=n=='medita'
    h=rtesta(nome,1 if nuda else v,r,capp=not nuda); pad=Image.new('RGBA',(CORPO[0]+60,CORPO[1]+60)); pad.alpha_composite(Image.fromarray(im),(30,30)); pad.alpha_composite(Image.fromarray(h),(30+CA[0]+x-TA[0],30+CA[1]+y-TA[1])); return pad.crop((30,30,30+CORPO[0],30+CORPO[1]))
def tipo_di(nome): v=VOLTI[nome]; return 1 if v.get('donna') else v.get('corpo',0)
if __name__=='__main__':
    N=list(VOLTI); o=Image.new('RGBA',(46*16,48*6+34*2),(84,92,110,255))
    for i,r in enumerate(RUOLI):
        for j,p in enumerate(POSE): o.alpha_composite(componi(r,N[(i*5+j)%24],p,2*np.pi*0.25).crop((3,2,49,50)),(j*46,i*48))
    for i,n in enumerate(N): o.alpha_composite(Image.fromarray(rtesta(n,0,'PILOTA')),((i%12)*36+4,290+(i//12)*32))
    o.resize((o.width*3,o.height*3),0).save('anteprima_persone.png')
