"""seconda.py - La seconda forma dell'Imperatore: chiuso in una corazza d'ossidiana e oro che non tocca
terra. Al posto delle zampe ha un mantello di piastre, al posto delle mani due lame, e dietro la testa
la corona è diventata una ruota di punte. Quando la macchina lo colpisce (ap = 1) la corazza si spalanca
e si vede il nucleo che brucia. La posa è quella degli altri mostri (kaiju.POSE), interpretata a modo suo.
    python3 seconda.py      # anteprima: chiusa e aperta, in ogni posa"""
import numpy as np
from kit import *

def petals(n,w=0.10,d=-0.42,off=0.0):
    """piastre affiancate attorno all'asse: una riga scura tra l'una e l'altra"""
    def f(p,nn): a=((np.degrees(np.arctan2(p[:,0],p[:,2]))+off)/(360/n))%1.0; return np.where((a<w)|(a>1-w),d,np.where((a>0.5)&(a<0.62),0.10,0)).astype(np.float32)
    return f
def trim(y0,w,mat='gold',more=None):
    """bordo d'oro in fondo a una piastra (coordinata y del pezzo)"""
    def f(p,n):
        d=more(p,n) if more else np.zeros(len(p),np.float32); return d,[(mat,p[:,1]<y0+w)]
    return f

def corpo(q,ap=0.0):
    m=Model(); L=q['lean']; ph=q['tail']*0.1; fall=q['fall']; g=q['glow']; w=q['wing']
    co=np.clip((q['crouch']-10)/10,0,1)         # battuto: il mantello si affloscia
    B=tr(0,3+q['lift']+(1-co)*(2.0*np.sin(ph)-q['crouch']*0.6),q['dx']*1.5)@rx(L*(0.30+0.16*co))
    # --- il mantello: tre ordini di piastre, e sotto la brace che lo tiene sospeso
    m.group().ell(B@tr(0,5,0),24,4.5,22,'fire'); sw=2.0*np.sin(ph+0.7)
    for i,(y,h,r1,r2,n) in enumerate(((7,25,36,26,12),(24,21,30,20.5,10),(39,18,23.5,15.0,8))):
        y=(y-7)*(1-0.42*co)+7+(-1,5,10)[i]*ap; h*=(1-0.30*ap)*(1-0.36*co)
        if ap>0.02: m.group().spike(B@tr(0,y+h-9,0),r2*0.90,(24.5,17.5,12)[i],16,'fire',b=1.0)
        X=B@tr(0,y,0)@rx(-L*0.05*(2-i))@rz(sw*0.5*(1-i)); m.group().spike(X,r1,r2,h,'plate',b=0.8,pat=trim(-h/2,2.6,more=petals(n,off=i*13)))
        for k in range(n):                       # le punte in fondo a ogni piastra
            a=np.radians((k+0.5)*360/n-i*13); P=at(X,(r1-0.6)*np.sin(a),2.0,(r1-0.6)*np.cos(a)); m.group().limb(P,at(X,(r1+1.0)*np.sin(a),-6.0+i*0.8,(r1+1.0)*np.cos(a)),2.7,0.4,'gold')
    # --- il busto: il nucleo, e le due metà della corazza che gli si chiudono sopra
    T=B@tr(0,60+7*ap-22*co,0)@rx(L*0.5); C=T@tr(0,17,1); m.group().ell(T@tr(0,3,0),12,9,11,'skin'); m.group().ell(C,15,17,12.5,'skin'); m.ell(C@tr(0,13,-1),17,8,11,'skin',k=5)
    if ap>0.02:
        m.group().ell(C@tr(0,0,8.5),9.5,13.0,6.5,'fire'); m.group().ell(C@tr(0,0,13.6),4.6+g*1.4,7.6+g*1.4,3.0,'cuore')
        for k in range(4):
            for s in(-1,1): m.group(); chain(m,[at(C,s*x,9-k*5.6-dy,z) for x,dy,z in((15,-1,6),(10,0.4,12.4),(3.4,2.0,15.0))],[1.9,1.6,1.0],'gold',k=0.6)      # costole d'oro
    for s in(-1,1):
        D=C@tr(s*(1+13*ap),1,4)@ry(s*62*ap)@rz(-s*12*ap)@tr(s*8.2,0,3.0); m.group().ell(D,10.4,17.0,10.4,'plate',pat=grooves([(1,6.2),(1,-6.4)],0.45,-0.40)); m.box(D@tr(-s*10.6,0,0),2.2,20,14,'plate',r=0.2,op=1)      # taglio netto al centro
        m.group().box(D@tr(-s*7.7,0,5.4)@rx(2),0.9,15.0,4.6,'gold',r=0.6)
        m.group().limb(at(D,s*2,12,6.5),at(D,s*7,-13,5.0),1.5,0.8,'gold')
    if ap<0.5:                                  # il sigillo che la tiene chiusa
        S=C@tr(0,3,15.6); m.group().cyl(S@rx(90),6.6,2.2,'gold',b=0.7); m.group().ell(S@tr(0,0,1.6),3.8+g*1.2,3.8+g*1.2,2.0,'fire' if g>0.05 else 'eye'); m.group().ell(S@tr(0,0,3.0),0.9,2.9,1.0,'mouth')
    # --- la ruota di punte dietro la testa: la corona
    N=T@tr(0,38,0); H=N@tr(0,5,-12)@ry(34)@rx(-6); R=27.0; m.group().torus(H@rx(90),R-5,1.8,'gold'); turn=q['tail']*0.9
    for k in range(10):
        a=k*36+turn; big=k%2==0; ln=(24 if big else 13)+max(w,-20)*0.18; m.group().fin(H@rz(a)@tr(0,R-6+ln*0.5+ap*3,0),5.0 if big else 3.6,ln*1.1,1.6,'gold' if big else 'spine',t=0.08)
    # --- le ali: la pelle è bruciata, sono rimaste le lame
    for s in(-1,1):
        R0=T@tr(s*13,26,-13)@ry(s*(34 if s>0 else -6)); sp=np.clip(w/30,-1.2,1.0)
        for k,(an,ln) in enumerate(((40,58),(68,62),(96,54),(124,42))):
            X=R0@rz(-s*(an-12*sp+4*np.sin(ph+k*0.6)*0.5)); m.group().fin(X@tr(0,ln*0.60+4+6*ap,-k*0.8),4.8,ln*0.92,1.4,'lama',t=0.05); m.group().ell(X@tr(0,ln*0.16+5+6*ap,-k*0.8),2.2,2.6,2.0,'gold')
    # --- l'elmo: nessuna bocca, solo una fessura
    m.group().limb(at(N,0,-4,0),at(N,0,7,2),7.0,5.4,'skin',pat=ribs(1,2.6,-0.4)); E=N@tr(0,16,4)@rx(-L*0.45-q['head']*0.8)@ry(q['yaw']*0.9)@scale(1.36); j=q['jaw']
    m.group().ell(E,8.6,10.0,9.6,'plate'); m.box(E@tr(0,-3.0,7.0)@rx(8),4.6,7.4,5.4,'plate',r=1.6,tx=0.62,tz=0.8,k=2.4); m.group().box(E@tr(0,-9.0,8.4)@rx(20),3.2,3.6,3.0,'gold',r=0.6,tx=0.5)
    for s in(-1,1):
        m.group().ell(E@tr(s*4.6,1.6,8.6)@rz(s*-16)@ry(s*34),4.0,1.05+j*0.03,1.6,'fire' if g>0.4 else 'eye')
        m.group().fin(E@tr(s*7.8,3,-1)@rz(-s*40)@rx(10)@tr(0,5,0),2.4,9.0,1.6,'gold',t=0.1)
        m.group(); chain(m,[at(E,*v) for v in bez((s*7.4,5,0),(s*17,8,4),(s*15,21,9),5)],lambda t:2.9*(1-t)+0.35,'spine',k=0.8)      # corna
    m.group().fin(E@tr(0,12.5,1)@rx(-12),2.0,9.5,3.0,'gold',t=0.1); m.group().box(E@tr(0,1.0,12.0)@rx(8),0.8,6.4,1.6,'gold',r=0.4)
    # --- spalle e lame
    for s in(-1,1):
        ar=q['armL'] if s<0 else q['armR']; f=np.clip((ar[0]-26)/92,-0.5,1.0); Q=T@tr(s*28,27,0); X=Q@rz(-s*(20+7*ap))
        if ap>0.02: m.group().ell(X@tr(0,-3,0),13,9,12,'fire'); X=X@tr(0,5,0)
        m.group().ell(X,17.0,11.4,15.6,'plate',pat=trim(-11.4,7.2)); m.group().ell(X@tr(0,6.4,0),12.4,8.8,12.0,'plate',pat=trim(-8.8,6.0))
        for k,(x,ln) in enumerate(((-6,15),(2,24),(10,16))): m.group().spike(X@tr(s*x*0.9,10-abs(x-2)*0.25,-1)@rz(-s*(x*3.2+6)),3.2,0.4,ln,'gold')
        S=at(Q,s*3,-5,1); hand=S+V(s*(11-10*f),-31+50*f,18+16*np.sin(np.clip(f,0,1)*2.7)+max(L,0)*0.45); hand[1]=max(hand[1],44); el=ik(S,hand,23,23,(s*1.0,-0.35,-0.5)); m.group().limb(S,el,6.6,5.4,'skin'); m.limb(el,hand,5.6,4.6,'skin',k=1.6)
        d=unit(hand-el); F=np.eye(4); y=d; z=unit(np.cross(V(1,0,0),y)); x=np.cross(y,z); F[:3,0]=x; F[:3,1]=y; F[:3,2]=z; F[:3,3]=el+d*11
        m.group().spike(F@tr(0,-8,0),6.2,9.0,17,'plate',b=1.0); m.group().cyl(F@tr(0,9.4,0),9.2,3.0,'gold',b=0.7); m.group().ell(tr(*hand),5.8,5.8,5.8,'skin2')
        e=ar[2]; up=unit(d*0.35+V(s*0.12,-0.34+1.0*np.clip(f,0,1),0.80)); G=np.eye(4); y=up; z=unit(np.cross(V(1,0,0.0),y)); x=np.cross(y,z); G[:3,0]=x; G[:3,1]=y; G[:3,2]=z; G[:3,3]=hand+up*3
        m.group().fin(G@ry(90)@tr(0,23,0),7.6,54,1.8,'lama',t=0.05); m.group().fin(G@ry(90)@tr(0,8,0),4.4,25,2.6,'gold',t=0.1); m.group().limb(hand-up*6,hand+up*1,2.0,2.4,'gold')
    m.mouth=at(C,0,3,18); return m
MODELS=dict(imperatore_2=lambda q:corpo(q,0.0),imperatore_2a=lambda q:corpo(q,1.0))      # chiusa e aperta
VISTA=dict(size=(330,216),an=(170,202),view=-52,zoom=1.16)

OSS=('#0a0812','#171326','#28223e','#403859','#61567e','#94889e')
PAL=dict(COMMON,skin=ramp('#0a0710','#160f1e','#261a30','#3a2a46','#56425f','#8a7490',rim='#ff8a50'),skin2=ramp('#180610','#340a1a','#5c1226','#8c2030','#c03c40','#f07a60',rim='#ffb070'),
 plate=ramp(*OSS,rim='#ffb45a',spec=0.6),gold=ramp('#3c1c06','#7a4208','#bc7612','#eeae2c','#ffde74','#fffbd0',rim='#fff0c0',spec=2.0),spine=ramp('#3a0614','#7a0c20','#c01a28','#f2403a','#ff8460','#ffcca0',rim='#ffd0a0'),
 lama=ramp('#2a0a1a','#6a1226','#c02a34','#f86a4a','#ffc07a','#fffbe0',rim='#ffd0a0',spec=0.8),eye=ramp('#ff1a2a','#ff1a2a','#ff2a2a','#ff4a3a','#ffb090','#ffffff',glow=True),fire=ramp('#d8102c','#f0302a','#ff5a30','#ff9040','#ffd070','#fff6c8',glow=True),
 cuore=ramp('#ffb03a','#ffd05a','#ffe88a','#fff8c8','#ffffff','#ffffff',glow=True),mouth=ramp('#1c0410','#380818','#5e1022','#8c1c2a','#b83a38','#d86a54'))

if __name__=='__main__':
    import sys; from PIL import Image; from anims import BOSS,K; from export import SUNL,KEYL
    size,an=VISTA['size'],VISTA['an']; pick=[(n,BOSS[n][0][-1 if not BOSS[n][2] else 0]) for n in('idle','carica_carica','carica','raffica','guardia','colpito','sconfitto','accumulo')]
    if len(sys.argv)>1: pick=[p for p in pick if p[0] in sys.argv[1:]]
    rows=[]
    for ap in(0,1):
        ims=[]
        for n,p in pick: q=dict(K); q.update(p); ims.append(render(corpo(q,ap),PAL,*size,an,VISTA['view'],pitch=3,zoom=VISTA['zoom'],rim=0.42,sun=SUNL,key=KEYL,ss=3))
        rows.append(np.concatenate(ims,1))
    a=np.concatenate(rows,0); bg=np.zeros_like(a); bg[...]=(58,56,84,255); al=a[...,3:]/255.0; o=(a[...,:3]*al+bg[...,:3]*(1-al)).astype(np.uint8); Image.fromarray(o).resize((o.shape[1]*2,o.shape[0]*2),0).save('/tmp/seconda.png'); print(o.shape)
