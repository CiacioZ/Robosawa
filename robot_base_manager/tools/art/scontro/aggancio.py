"""aggancio.py - I pezzi dell'Aggancio, uno per tipo di Robot: il busto del Titano nella vasca e la
navicella che ripiega le ali; le navicelle della Squadra viste da dietro; il Modulare a pezzi, le
braccia e le gambe in volo, la catapulta magnetica."""
import numpy as np, robot, anims
from kit import *; from robot import MATS,build
import navi
FRONT=dict(sun=(0.72,0.50,-0.10),key=(-0.42,0.72,0.55)); NIGHT=dict(sun=(0.80,0.35,-0.25),key=(-0.40,0.80,0.45))
# ---- Titano: dal petto in su, di fronte; la testa ha l'attracco aperto finché la navicella non arriva
BZ=(240,190); BA=(120,278); BK=2.2
def bust(k):
    """k 0..1: da spento ad acceso, coi pugni che si alzano"""
    q=dict(head=(0,4-8*k),lean=0,armL=(8+30*k,14+30*k,20+96*k,0),armR=(8+30*k,14+30*k,20+96*k,0),legL=(0,8,0),legR=(0,8,0),eyes=1 if k>0.25 else 0,glow=max(0,k*1.6-0.5))
    m=build(q,parts=('busto','braccioL','braccioR')); return m
def bust_port():
    """l'attracco sulla testa: due sportelli e la guida luminosa"""
    m=Model(); Hd=tr(0,0,0)
    for s in(-1,1): m.group().box(tr(s*8.4,1.6,0)@rz(s*-34),1.1,5.4,6.0,'steel',r=0.5,pat=grooves([(1,0)],0.3)); m.group().box(tr(s*6.6,-1.6,3.2),1.6,1.2,3.4,'gold',r=0.4)
    m.group().box(tr(0,-2.6,0),7.4,1.2,6.4,'dark',r=0.5); return m
def pilder(f,a=0.0,fire=True):
    """la navicella rossa della Sortita, di fronte e in discesa: f 0..1 = ali ripiegate"""
    m=Model(); B=rx(-14)
    m.group().ell(B@tr(0,0,2),4.8,3.9,11,'body'); m.group().ell(B@tr(0,2.4,5.6),2.9,2.7,5.6,'glass'); m.group().limb(at(B,0,-0.4,12),at(B,0,-0.8,16),2.5,0.8,'col'); m.group().box(B@tr(0,-3.2,0),4.2,1.6,7,'col2',r=0.8)
    for s in(-1,1):
        W=B@tr(s*4.0,0.6,-1)@rz(-s*(84-150*f)*1.0); m.group().fin(W,7.0,18-3*f,1.1,'col',t=0.45,pat=grooves([(1,8.0)],0.7,-0.5)); t=at(W,0,18-3*f,0); m.group().limb(t+np.array([0,0,-4.0]),t+np.array([0,0,5.0]),1.3,0.7,'body')
        m.group().cyl(B@tr(s*5.8,-2.4,-1),2.3,2.4,'col2',b=0.6); m.group().fin(B@tr(s*3.2,3,-7)@rz(s*-18),3.4,7.4,0.9,'col',t=0.5)
        if not fire: continue
        L=7+3*np.sin(a+s); m.group().limb(at(B,s*5.8,-5,-1),at(B,s*5.8,-5-L,-1),2.0,0.4,'fire')
    return m
# ---- Squadra: le stesse navicelle, viste da dietro
def behind(i,pitch,a):
    """pitch in gradi (muso su > 0); a = fase del motore"""
    return navi.terran(i,a,flame=1.5,flat=True,B=rx(-pitch))
# ---- Modulare: pose per i pezzi montati e in volo
FLOAT=dict(armL=(4,24,14,0),armR=(4,24,14,0),legL=(-4,11,10),legR=(4,11,14),head=(0,0),lean=0,twist=0)
MZ=(150,160); MA=(75,150); MK=1.08; MV=22; PEZZI=('braccioR','gambaR','gambaL','busto','braccioL')       # dal più lontano al più vicino
def limb_only(kind):
    """il pezzo da solo, centrato, dritto: poi lo si ruota"""
    part='braccioL' if kind=='braccio' else 'gambaL'; m=build(dict(FLOAT,armL=(0,0,6,0),legL=(0,0,4)),tipo='modulare',parts=(part,))
    P=np.stack([p[0] for p in m.p]); c=P[:,25:28]; return m,(c.max(0)+c.min(0))/2
def turned(m,c,a):
    R=rz(a)@tr(*(-c)); out=Model()
    for r,mat,pat in m.p:
        r=r.copy(); I=np.eye(4); I[:3]=r[12:24].reshape(3,4); M=R@np.linalg.inv(I); r[12:24]=np.linalg.inv(M)[:3].reshape(-1); q=R@np.array([*r[25:28],1.0]); r[25:28]=q[:3]; out.p.append((r,mat,pat))
    return out
def catapult(a):
    """rotaia magnetica: a = alzo in gradi"""
    m=Model(); m.group().box(tr(0,-9,0),15,3.0,9,'graph',r=1,tx=0.86); m.group().box(tr(0,-12.4,0),18,1.6,10,'orange',r=0.6); m.group().cyl(rx(90),7.4,9.4,'graph',b=1); m.group().cyl(tr(0,0,9.8)@rx(90),4.4,0.8,'orange',b=0.3); R=rz(a)
    for s in(-1,1): m.group().box(R@tr(15,s*5.6,0),22,1.5,5.4,'white',r=0.6,pat=grooves([(0,-14),(0,-7),(0,0),(0,7),(0,14)],0.4))
    for i in range(4): m.group().torus(R@tr(2+i*10,0,0)@rz(90),7.8,1.5,'orange' if i%2 else 'steel'); 
    for i in range(3): m.group().torus(R@tr(7+i*10,0,0)@rz(90),6.4,0.7,'plasma')
    m.group().box(R@tr(-9,0,0),4,4.6,5.4,'graph',r=1); return m
def sheet(rows,name):
    s=np.concatenate([np.concatenate(r,1) for r in rows],0); Image.fromarray(s).save(f'out/agg/{name}.png'); return dict(image=f'combat/aggancio/{name}.png',size=[rows[0][0].shape[1],rows[0][0].shape[0]],frames=len(rows[0]))
if __name__=='__main__':
    import json,os; from PIL import Image
    os.makedirs('out/agg',exist_ok=True); J={}; T=navi.TEAM; R=lambda m,mat,z,an,v,p,k,L,ss=4:render(m,mat,*z,an,v,pitch=p,zoom=k,rim=0.5,ss=ss,**L)
    J['busto']=sheet([[R(bust(k),MATS,BZ,BA,0,2,BK,FRONT,3) for k in np.linspace(0,1,8)]],'busto')
    J['pilder']=sheet([[R(pilder(f,a),T[0],(72,64),(36,32),0,-6,1.25,FRONT) for f in np.linspace(0,1,6)]+[R(pilder(1,0,False),T[0],(72,64),(36,32),0,-6,1.25,FRONT)] for a in(0.0,2.6)],'pilder')
    J['squadra']=dict(sheet([[R(behind(i,p,a),T[i],(96,72),(48,38),180,-20,1.7,FRONT) for p in(-20,-10,0,10,20) for a in(0.4,2.5)] for i in range(5)],'squadra'),note='una riga per navicella; colonne: muso da in giù a in su, due fiamme ciascuna')
    J['modulare']=dict(sheet([[R(build(FLOAT,tipo='modulare',parts=(p,)),MATS,MZ,MA,MV,2,MK,NIGHT) for p in PEZZI]],'modulare'),names=list(PEZZI),ancora=list(MA))
    fly=[]
    for k in('braccio','gamba'): m,c=limb_only(k); fly.append([R(turned(m,c,i*22.5),MATS,(76,76),(38,38),MV,2,MK,NIGHT) for i in range(16)])
    J['pezzi']=dict(sheet(fly,'pezzi'),rows=['braccio','gamba'],note='16 rotazioni antiorarie di 22,5 gradi')
    J['catapulta']=dict(sheet([[R(catapult(i*7.5),MATS,(96,96),(34,66),0,-8,1.0,NIGHT) for i in range(13)]],'catapulta'),perno=[34,66],note='alzo da 0 a 90 gradi')
    json.dump(J,open('out/aggancio.json','w')); print({k:v['size'] for k,v in J.items()})
