"""kaiju.py - I Boss: uno scheletro comune (busto, collo, coda, zampe) e undici corpi diversi.
Il davanti è +z; nella scena guardano a sinistra."""
import numpy as np
from engine import *
from robot import grooves, scale

def scales(sz=3.2,d=0.16,seed=0):
    """squame: celle irregolari sulla superficie, col bordo più scuro"""
    def f(p,n):
        q=np.stack([p[:,0]*0.9+p[:,2]*0.75,p[:,1]+0.35*p[:,2]],1)/sz
        c=np.floor(q); best=np.full(len(p),9.0); sec=np.full(len(p),9.0); val=np.zeros(len(p))
        for i in (-1,0,1):
            for j in (-1,0,1):
                cc=c+(i,j); h=np.sin(cc[:,0]*127.1+cc[:,1]*311.7+seed)*43758.5; h-=np.floor(h); h2=np.sin(cc[:,0]*269.5+cc[:,1]*183.3+seed)*43758.5; h2-=np.floor(h2)
                dd=np.hypot(cc[:,0]+.2+.6*h-q[:,0],cc[:,1]+.2+.6*h2-q[:,1]); m=dd<best
                sec=np.where(m,best,np.minimum(sec,dd)); val=np.where(m,h,val); best=np.where(m,dd,best)
        return ((val-0.5)*d-np.where(sec-best<0.16,d*0.9,0)).astype(np.float32)
    return f
def ribs(ax=1,step=4.2,d=-0.3,ph=0.0):
    def f(p,n): return np.where(((p[:,ax]+ph)%step)<step*0.24,d,0).astype(np.float32)
    return f

def bands(p,n):
    q=((p[:,1]+0.4*np.abs(p[:,0]))%9.0)<3.6
    return np.zeros(len(p),np.float32),[('skin2',q)]

def ramp(*c,**k): return Mat(list(c),**k)
COMMON=dict(
 tooth=ramp('#4a3540','#8a7468','#c4ad90','#ecdcbd','#fff6de','#ffffff'),
 mouth=ramp('#1c0410','#380818','#5e1022','#8c1c2a','#b83a38','#d86a54'),
 eye=ramp('#ffd02a','#ffd02a','#ffe04a','#ffee80','#fff8c8','#ffffff',glow=True),
 fire=ramp('#ff6a1a','#ff8a2a','#ffb03a','#ffd65a','#fff0a0','#ffffff',glow=True),
)
def pal(skin,skin2,belly,spine,claw=None,eye=None,**extra):
    d=dict(COMMON); d.update(skin=skin,skin2=skin2,belly=belly,spine=spine)
    d['claw']=claw or COMMON['tooth']
    if eye: d['eye']=ramp(*([eye]*4+['#fff0c0','#ffffff']),glow=True)
    d.update(extra); return d

PAL=dict(
 invasori=pal(ramp('#14101f','#2a2440','#453f63','#665f86','#8f89aa','#c2bdd0',rim='#ffab62'),ramp('#0f0c18','#1f1a30','#342e4c','#4d466a','#6d6689','#9a94b0',rim='#e88a50'),
   ramp('#2c1f30','#584258','#87697a','#b4949a','#d8bdb4','#f0ddcc',rim='#ffd0a0'),ramp('#3a0a1c','#7a1426','#b8241f','#e8452a','#ff7a3c','#ffc07a',rim='#ffd08a')),
 corazzati=pal(ramp('#1c1210','#3a241c','#5e3d2a','#87593a','#b07e52','#d8ae7c',rim='#ffc070'),ramp('#140c0c','#2a1a16','#452c20','#65432e','#8a6042','#b28a60',rim='#e89a58'),
   ramp('#2e1d18','#5c3e2c','#8c6440','#bd9058','#e0bc80','#f6e2b4',rim='#ffe0a8'),ramp('#1a1c28','#343a4a','#565f70','#808a98','#b0b8be','#e0e6e2',rim='#ffd0a0',spec=1.0),eye='#ff5a2a',
   plate=ramp('#1a1c28','#343a4a','#565f70','#808a98','#b0b8be','#e0e6e2',rim='#ffd0a0',spec=1.0)),
 veloci=pal(ramp('#07181f','#0e3238','#16554f','#249079','#52c49c','#a6ecc4',rim='#ffd070'),ramp('#061218','#0b252c','#103f40','#1a6a5e','#349880','#74c8a4',rim='#e8aa58'),
   ramp('#1a3a3a','#3c6e62','#6fa88a','#a8d4aa','#d6f0cc','#f6ffe8',rim='#ffe8a8'),ramp('#3a0a30','#701450','#b0246a','#ec4a7a','#ff8a9a','#ffd0c4',rim='#ffe0b0'),eye='#ffe23a'),
 rigeneranti=pal(ramp('#0c1a12','#183420','#2c5a2a','#4c8c34','#86bc4a','#ccea84',rim='#ffd468'),ramp('#0a140f','#12281a','#204624','#386c2c','#60963c','#9cc460',rim='#e8b050'),
   ramp('#3a1430','#702850','#a84a6e','#d87a88','#f4b0a4','#ffe0cc',rim='#ffe0b0'),ramp('#4a1236','#8a1e52','#c83a66','#f26a7c','#ffa498','#ffdcc4',rim='#ffe8c0'),eye='#ff4a5a'),
 divoratori=pal(ramp('#1a0a1e','#38143a','#5e2256','#8c3670','#bc5c88','#e49aa8',rim='#ffba74'),ramp('#130718','#280e2c','#441842','#682858','#90446e','#bc7490',rim='#e89458'),
   ramp('#3a1020','#6e1e2e','#a8383a','#dc6248','#ff9a66','#ffd49a',rim='#ffe4b0'),ramp('#2a1a10','#5a3c1c','#92682c','#c89a44','#f0c86c','#fff0b4',rim='#fff0c0'),eye='#a4ff4a'),
 spettri=pal(ramp('#0a1a34','#12325a','#1f588a','#3a8cb8','#7ac8dc','#d4fbf6',rim='#fff0d0'),ramp('#08142a','#0e2648','#184270','#2a6c98','#5aa4c0','#a4dce4',rim='#ffd8a8'),
   ramp('#1f588a','#3a8cb8','#7ac8dc','#b4eef0','#e4fffa','#ffffff',rim='#ffffff'),ramp('#3a1a6a','#5c2ea0','#8a54d4','#b68af4','#dcc0ff','#ffffff',rim='#ffffff'),eye='#ffffff'),
 sciame=pal(ramp('#17100a','#33240c','#5e4310','#94700f','#d0a51e','#f8dc62',rim='#ffe890'),ramp('#100b0a','#1e1512','#30231c','#483629','#665040','#8c7460',rim='#f0b060',spec=1.0),
   ramp('#1e1512','#3e2c20','#6a4a2c','#9c743c','#ccA458','#f0d48c',rim='#ffe8a8'),ramp('#2a0c10','#5c1614','#982a16','#d44c1c','#fc8a34','#ffd074',rim='#ffe0a0'),eye='#ff3a2a',
   wing=ramp('#4a4060','#7a6a88','#a898a8','#d0c4c0','#ecE4d4','#ffffff',rim='#ffe0b0'),compound=ramp('#2c0610','#5e0c18','#981a1c','#d43422','#f86a3a','#ffb484',rim='#ffd0a0',spec=2.0)),
 vampiri=pal(ramp('#0a0610','#1a0e20','#301a34','#4c2a48','#70465e','#a07a84',rim='#ff9a5a'),ramp('#070409','#130a17','#231326','#381f36','#543348','#7a5464',rim='#e07a48'),
   ramp('#2a0c18','#541626','#842434','#b43c42','#dc6a5a','#f8a884',rim='#ffc890'),ramp('#2c0612','#5c0c1c','#941626','#cc2a2e','#f45a42','#ffa47c',rim='#ffd0a0'),eye='#ff2a2a',
   wing=ramp('#1c0410','#420a1a','#701426','#a02430','#cc4a3e','#f08a60',rim='#ffc070')),
 viaggiatori=pal(ramp('#0c0c26','#1a1c4c','#2c3480','#4a5cb8','#8094e0','#c4d0fa',rim='#ffd890'),ramp('#09091c','#131438','#20265e','#36448a','#5e70b4','#94a4d8',rim='#ecb468'),
   ramp('#3a2410','#6e4814','#a8761c','#dca82e','#fcd860','#fff4b8',rim='#ffffff',spec=2.0),ramp('#3a2410','#6e4814','#a8761c','#dca82e','#fcd860','#fff4b8',rim='#ffffff',spec=2.0),eye='#7affea'),
 ferrofagi=pal(ramp('#180c0c','#381a14','#64301c','#985028','#cc7c3c','#f2b468',rim='#ffd484',spec=1.0),ramp('#110a0c','#241414','#402218','#643820','#8e5830','#ba8450',rim='#eca85c'),
   ramp('#16181f','#2c303c','#4a505e','#707884','#a0a8ac','#d8dcd4',rim='#ffd4a4',spec=2.0),ramp('#4a0a12','#861220','#c2222a','#ec4640','#ff8468','#ffc8a8',rim='#ffe0b0',spec=1.5),eye='#6af0ff',
   iron=ramp('#16181f','#2c303c','#4a505e','#707884','#a0a8ac','#d8dcd4',rim='#ffd4a4',spec=2.0)),
)
# forma: misure relative al mostro di base
SHAPE=dict(
 invasori=dict(), corazzati=dict(bulk=1.16,arm=1.2,horns='nasal',spines='plates',plates=1),
 veloci=dict(bulk=0.80,lean=16,neck=1.25,arm=0.9,blades=1,horns='crest',spines='small',leg=1.06,tail=1.15),
 rigeneranti=dict(bulk=1.06,horns='petals',spines='buds',tent=1), divoratori=dict(bulk=1.18,horns='side',spines='small',maw=1,arm=0.85,head=0.92),
 spettri=dict(bulk=0.98,horns='long',spines='wisps',ghost=1,arm=1.15), sciame=dict(bulk=0.92,horns='antennae',spines='none',insect=1),
 vampiri=dict(bulk=0.86,horns='ears',spines='none',wings=1,arm=1.05,neck=1.05), viaggiatori=dict(bulk=0.84,horns='halo',spines='none',eye1=1,arm=1.1,neck=1.2,tail=0.8),
 ferrofagi=dict(bulk=1.1,horns='magnet',spines='nails',iron=1,arm=1.15),
)
POSE=dict(crouch=0,lean=0,head=0,jaw=8,yaw=13,armL=(26,20,62),armR=(34,20,70),legL=(6,0),legR=(-12,0),tail=0,dx=0,fall=0,glow=0,breath=0,wing=0,lift=0)

def build(kind,pose={}):
    q=dict(POSE); q.update(pose); h=dict(bulk=1.0,lean=0,neck=1.0,arm=1.0,leg=1.0,tail=1.0,head=1.0,horns='horns',spines='spikes'); h.update(SHAPE[kind])
    b=h['bulk']; m=Model(); sk=bands if h.get('insect') else scales(3.0 if kind!='spettri' else 6,0.17 if kind!='spettri' else 0.06,seed=len(kind))
    hip=40*h['leg']-q['crouch']; base=tr(0,0,q['dx'])
    G=base@tr(0,hip+q['lift'],-4)@rx(q['fall'])
    lean=h['lean']+q['lean']
    br=1+0.02*q['breath']
    # --- coda: una catena che si assottiglia e si incurva a terra
    B=G@tr(0,-2,-9*b); m.group(); pts=[]; a=0; P=B; n=9; L=8.6*h['tail']
    if not h.get('ghost'):
        ry0=q['tail']
        for i in range(n+1):
            pts.append(P[:3,3].copy()); t=i/n
            P=P@rx((-34 if i==0 else -12) if i<2 else (np.clip((9+i*1.2-pts[-1][1])*2.6+(34 if P[1,2]>0.35 else 0),-14,30) ))@ry(ry0*0.22+4)@tr(0,0,-L)
        rad=lambda t:(12.5*b*(1-t)**1.15+1.2)
        for i in range(n):
            m.limb(np.maximum(pts[i],[-99,rad(i/n)*0.9,-999]),np.maximum(pts[i+1],[-99,rad((i+1)/n)*0.9,-999]),rad(i/n),rad((i+1)/n),'skin',k=3.0,pat=sk)
    # --- gambe
    for s,lg in ((-1,q['legL']),(1,q['legR'])):
        if h.get('ghost'): break
        f,o=lg; H=G@tr(s*10.5*b,-1,0)@rz(s*(6+o))@rx(-f-16)
        kp=(H@[0,-17*h['leg'],0,1])[:3]; foot=np.array([H[0,3]+s*3.5,3.4,H[2,3]+f*0.62+2+q['dx']*0])
        if q['fall']: foot=np.array([H[0,3]+s*5,3.4,H[2,3]+14])
        ank=foot+[0,4.5,-4.5]
        m.group().limb(H[:3,3],kp,11.2*b,8.0*b,'skin',pat=sk); m.limb(kp,ank,7.6*b,5.4*b,'skin',k=3,pat=sk)
        m.limb(ank,foot+[0,-0.2,5],5.6*b,4.2*b,'skin2',k=3,pat=sk)
        for t in (-1,0,1):
            A=foot+[t*4.2*b,-0.4,7]; m.limb(foot+[t*2.4,0,2],A,4.0,3.0,'skin2',k=1.5)
            m.group().limb(A+[0,0.1,1.2],A+[t*1.0,-1.6,6.4],2.0,0.4,'claw')
        if h.get('plates') or h.get('iron'):
            mt='plate' if h.get('plates') else 'iron'
            m.group().box(tr(*(kp+[s*1.5,3,4.5]))@rx(-14),6.2*b,6.4,3.4,mt,r=1.8,tx=0.75,pat=grooves([(1,-2.4)],0.35))
    # --- busto
    W=G@rx(lean); m.group()
    if h.get('ghost'):
        for i in range(7):
            t=i/7; m.limb((G@[0,6-i*6.2,-2-6*np.sin(i*0.9+q['tail']*0.1),1])[:3],(G@[0,0-i*6.2,-2-6*np.sin((i+1)*0.9+q['tail']*0.1),1])[:3],15*b*(1-t)+1.5,15*b*(1-t-0.13)+1.0,'skin' if i<4 else 'skin2',k=4,pat=sk)
    m.ell(W@tr(0,3,-1),16.5*b,15*b,14.5*b*br,'skin',k=6,pat=sk)
    m.ell(W@tr(0,20,-1.5)@rx(8),17.0*b,17*b,14.0*b*br,'skin',k=9,pat=sk)
    m.ell(W@tr(0,34,-1)@rx(16),15.0*b,11.5*b,12.0*b,'skin',k=8,pat=sk)
    m.group().ell(W@tr(0,4,4.2*b),12.0*b,14.5*b,12.4*b*br,'belly',k=0,pat=ribs(1,4.6,-0.34)); m.ell(W@tr(0,20,3.6*b)@rx(8),12.0*b,15*b,12.2*b*br,'belly',k=4,pat=ribs(1,4.6,-0.34))
    T=W@tr(0,38,0)
    if h.get('maw'):   # bocca sul ventre
        X=W@tr(0,13,14.0*b)
        m.group().ell(X,10.5,9.5+q['glow']*1.5,4.8,'mouth'); 
        if q['glow']>0.05: m.group().ell(X@tr(0,0,2.2),7,6,3.4,'fire')
        for i in range(9):
            an=i/9*2*np.pi+0.2; m.group().limb((X@[10.2*np.cos(an),9.2*np.sin(an),1.5,1])[:3],(X@[5.2*np.cos(an),4.4*np.sin(an),4.8,1])[:3],1.9,0.35,'tooth')
    if q['glow']>0.05 and not h.get('maw'):
        m.group().ell(T@tr(0,-8,10.5*b),5.5*q['glow']+1,6.5*q['glow']+1,3.0,'fire')
    # --- collo e testa
    nk=15*h['neck']; Nb=T@tr(0,-1,1)@rx(18-lean*0.6); Ne=Nb@tr(0,nk,2)
    m.group().limb(Nb[:3,3],Ne[:3,3],11.0*b,7.8,'skin',pat=sk); 
    m.group().limb((Nb@[0,1,5.0,1])[:3],(Ne@[0,-2,3.4,1])[:3],8.4*b,5.4,'belly',pat=ribs(1,3.8,-0.34))
    Hd=Ne@rx(-18-lean*0.4-q['head'])@ry(q['yaw'])@scale(1.12*h['head']); j=q['jaw']
    m.group()
    if h.get('eye1'):  # testa allungata con un occhio solo
        m.ell(Hd@tr(0,6,-3)@rx(-24),8.2,12.5,9.6,'skin',pat=sk); m.ell(Hd@tr(0,-1,4),6.4,6.0,7.0,'skin',k=5,pat=sk)
        m.group().torus(Hd@tr(0,4.6,7.4)@rx(74),5.6,1.4,'belly'); m.group().ell(Hd@tr(0,4.6,6.6)@rx(-16),5.0,4.8,3.6,'eye'); m.group().ell(Hd@tr(0,4.4,10.0),1.3,3.0,0.9,'mouth')
        for i in range(4): m.group().limb((Hd@[(-3+i*2),-3.5,8.5,1])[:3],(Hd@[(-3.6+i*2.4),-11-(i%2)*2,8+np.sin(q['tail']*0.1+i),1])[:3],1.6,0.6,'skin2')
    elif h.get('insect'):
        m.ell(Hd@tr(0,2,1),8.6,7.2,9.4,'skin2'); m.group()
        for s in (-1,1):
            m.group().ell(Hd@tr(s*6.0,4.0,4.4)@rz(-s*24),3.2,4.6,4.4,'compound',pat=scales(1.6,0.3)); m.group().ell(Hd@tr(s*8.6,6.0,6.2),0.8,1.1,1.0,'eye')
            A=(Hd@[s*4.2,-3.4,7.5,1])[:3];Bq=(Hd@[s*(7.6+j*0.10),-5.8,14.5,1])[:3];Cq=(Hd@[s*(1.6+j*0.12),-6.8,19.0,1])[:3]
            m.group().limb(A,Bq,2.7,2.1,'spine'); m.limb(Bq,Cq,2.1,0.4,'spine',k=1)
        m.group().box(Hd@tr(0,-2.4,9.0),3.0,2.4,2.0,'mouth',r=0.8)
    else:
        m.ell(Hd@tr(0,3.2,-1.5),8.6,7.8,9.8,'skin',pat=sk)
        m.box(Hd@tr(0,1.6,9.4)@rx(5),6.2,4.0,8.6,'skin',r=2.8,tx=0.74,k=4.5,pat=sk)            # muso
        m.ell(Hd@tr(0,5.6,16.0),3.2,2.0,2.2,'skin',k=2.5)
        for s in (-1,1): m.ell(Hd@tr(s*5.4,7.4,4.6)@rz(s*-16)@rx(6),3.6,2.0,5.4,'skin2',k=1.6)      # arcate
        J=Hd@tr(0,-1.4,1.5)@rx(j)
        m.group().box(Hd@tr(0,-2.4,7.6)@rx(j*0.45),5.4,1.8+j*0.06,8.0,'mouth',r=1.0)
        if q['glow']>0.05 and not h.get('maw'): m.group().ell(Hd@tr(0,-3.0-j*0.04,9.0),4.6,1.6+j*0.07,7.6,'fire')
        m.group().box(J@tr(0,-3.9,7.4),5.6,2.3,8.6,'skin2',r=1.9,tx=1.05,pat=sk); m.ell(J@tr(0,-2.2,-1.0),7.4,4.6,5.4,'skin2',k=3,pat=sk)
        for s in (-1,1):
            m.group().ell(Hd@tr(s*6.0,4.9,6.4)@ry(s*24)@rz(s*-20),2.6,1.25,2.6,'eye')
            for i in range(5):
                z=3.6+i*3.0; m.group().limb((Hd@[s*(5.3-i*0.22),-1.6,z,1])[:3],(Hd@[s*(5.2-i*0.25),-4.6-(i==4)*1.6,z+0.5,1])[:3],1.25,0.3,'tooth')
                if i<4: m.group().limb((J@[s*(4.9-i*0.2),-1.9,z+1.6,1])[:3],(J@[s*(5.0-i*0.2),0.8+(i==3)*1.2,z+1.7,1])[:3],1.1,0.3,'tooth')
            m.group().ell(Hd@tr(s*2.2,5.2,17.4),0.9,0.7,0.8,'mouth')
    # --- corna e creste
    hr=h['horns']
    def curve(P0,P1,P2,r0,mat,kk=1.0):
        P0,P1,P2=[(Hd@[*p,1])[:3] for p in (P0,P1,P2)]; N=4; pr=P0; m.group()
        for i in range(1,N+1):
            t=i/N; c=(1-t)**2*P0+2*t*(1-t)*P1+t*t*P2; m.limb(pr,c,r0*(1-(i-1)/N)+0.3,r0*(1-t)+0.3,mat,k=kk); pr=c
    for s in (-1,1):
        if hr=='horns': curve((s*5,8,-3),(s*9,15,-6),(s*7,24,-2),2.9,'spine')
        elif hr=='nasal': curve((s*6.4,7,-2),(s*13,9,-2),(s*13,18,3),3.0,'plate')
        elif hr=='crest': curve((s*2.4,9,-2),(s*4,17,-10),(s*3,20,-25),2.7,'spine')
        elif hr=='side': curve((s*7,4,-2),(s*17,4,0),(s*17,16,4),3.0,'spine')
        elif hr=='long': curve((s*5,8,-3),(s*10,20,-10),(s*16,34,-8),2.6,'spine')
        elif hr=='antennae': curve((s*3,8,3),(s*8,20,4),(s*14,22,14),1.2,'spine')
        elif hr=='ears': m.group().fin(Hd@tr(s*5.5,7,-4)@rz(-s*22)@rx(-8),4.4,17,1.0,'skin',t=0.12); m.group().fin(Hd@tr(s*5.4,8,-2.6)@rz(-s*22)@rx(-8),2.6,12,0.7,'belly',t=0.12)
        elif hr=='magnet':
            m.group(); P0=(s*5,8,-2);curve(P0,(s*12,9,-4),(s*12,15,-3),2.2,'iron'); A=Hd@tr(s*11.4,14,-3.2); m.group().box(A@tr(0,2.5,0),3.4,3.6,3.4,'spine',r=0.8); m.group().box(A@tr(0,8.6,0),3.5,2.6,3.5,'iron',r=0.6)
    if hr=='nasal': curve((0,7,14),(0,13,17),(0,18,23),2.9,'plate')
    if hr=='petals':
        for i in range(7):
            an=(i-3)*30; m.group().fin(Hd@tr(0,3,-5)@rz(-an)@tr(0,6,0)@rx(-24),4.6,12,1.2,'spine',t=0.4)
    if hr=='halo':
        m.group().torus(Hd@tr(0,7,-6)@rx(64),17,1.3,'belly')
        for i in range(8):
            an=i*45+q['tail']*2; m.group().spike(Hd@tr(0,7,-6)@rx(64)@ry(an)@tr(0,0,17)@rx(90),1.8,0.4,6,'belly')
    # --- dorso
    sp=h['spines']
    spine=[(W@[0,2+i*7.6,-13.5*b-1+3.2*np.sin(i*0.7)*0.4,1])[:3] for i in range(6)]+[(Nb@[0,5+i*5.5,-8.2*b+i*1.8,1])[:3] for i in range(2)]
    size=[7,10,13,15,14,11,8,6]
    def orient(i):
        a=W if i<6 else Nb; M=a.copy(); M[:3,3]=spine[i]; return M@rx(-62+ (i*3.2 if i<6 else 14))
    for i,s0 in enumerate(size):
        if sp=='spikes': m.group().fin(orient(i)@ry(90),s0*0.42,s0*1.25,1.2,'spine',t=0.10)
        elif sp=='small': m.group().fin(orient(i)@ry(90),s0*0.26,s0*0.8,1.0,'spine',t=0.1)
        elif sp=='plates': m.group().box(orient(i)@tr(0,1.4,0)@rx(0),s0*0.72,3.0,s0*0.5,'spine',r=1.4,tx=0.6,tz=0.5,pat=grooves([(1,0.4)],0.35))
        elif sp=='nails': m.group().cone(orient(i)@tr(0,-1,0),2.4,1.9,s0*0.75,'iron'); m.group().cyl(orient(i)@tr(0,s0*0.75,0),3.4,1.0,'spine')
        elif sp=='buds': m.group().ell(orient(i)@tr((i%2*2-1)*4,2,0),s0*0.34,s0*0.38,s0*0.34,'spine' if i%2 else 'skin2')
        elif sp=='wisps': m.group().limb(spine[i],spine[i]+(orient(i)[:3,1])*s0*1.5+np.array([0,3,0]),s0*0.24,0.4,'spine')
    for i in range(1,6):
        if sp in('spikes','small','plates') and not h.get('ghost'):
            z=7*(1-i/7); c=pts[i]+np.array([0,rad(i/n)*0.86,0]); M=tr(*c)@rx(-26); (m.group().fin(M@ry(90),z*0.42,z*1.2,1.0,'spine',t=0.1) if sp!='plates' else m.group().box(M,z*0.7,2.4,z*0.55,'spine',r=1.0,tx=0.6))
    # --- braccia
    m.hands={}
    for s,ar in ((-1,q['armL']),(1,q['armR'])):
        f,o,e=ar; S=T@tr(s*15.0*b,-3.5,2)@rx(-f-lean*-1*0.6)@rz(s*o); A=h['arm']
        el=(S@[0,-15*A,0,1])[:3]; Fm=S@tr(0,-15*A,0)@rx(-e); ha=(Fm@[0,-13.5*A,0,1])[:3]
        m.group().limb(S[:3,3],el,7.4*b,5.6*b,'skin',pat=sk); m.limb(el,ha,5.8*b,4.4*b,'skin',k=2.5,pat=sk); Hn=Fm@tr(0,-15.5*A,0)
        if h.get('blades'):
            m.group().fin(Hn@rx(168)@tr(0,-3,0)@ry(90),3.8,27,1.0,'spine',t=0.08); m.group().ell(Hn,4.2,4.4,4.2,'skin2')
        else:
            m.ell(Hn,4.8,4.4,5.0,'skin2',k=1.5)
            for t in (-1,0,1): m.group().limb((Hn@[t*3.0,-2.5,1.5,1])[:3],(Hn@[t*4.2,-10.5,4.6,1])[:3],1.9,0.35,'claw')
        if h.get('plates') or h.get('iron'):
            mt='plate' if h.get('plates') else 'iron'; m.group().ell(T@tr(s*16.6*b,1.0,1)@rz(-s*22),8.4*b,6.4*b,9.0*b,mt,pat=grooves([(1,-1.0)],0.4)); m.group().box(Fm@tr(s*1.0,-6.5*A,-2),5.8*b,5.0,5.2*b,mt,r=1.6,tx=0.9)
        if h.get('insect'):   # secondo paio di zampe
            S2=T@tr(s*13*b,-15,3)@rx(-f*0.7-12)@rz(s*(o+12)); e2=(S2@[0,-13,0,1])[:3]; h2=((S2@tr(0,-13,0)@rx(-e*0.9))@[0,-14,0,1])[:3]; m.group().limb(S2[:3,3],e2,4.2,3.0,'skin2'); m.limb(e2,h2,3.0,0.7,'skin2',k=1)
        m.hands[s]=Hn[:3,3]
        if h.get('wings') or h.get('insect'):
            wa=q['wing']; R0=T@tr(s*7*b,-1,-10*b)@ry(s*(46 if s>0 else -8))
            if h.get('wings'):
                tip=np.array([s*50,38+wa*0.6,-8]);el2=np.array([s*18,34+wa*0.4,-4]); fing=[tip,np.array([s*60,10+wa*0.5,-10]),np.array([s*47,-13+wa*0.35,-10]),np.array([s*22,-24,-8])]
                rp=lambda v:(R0@[*v,1])[:3]
                m.group().limb(rp((0,0,0)),rp(el2),3.0,2.2,'skin')
                for v in fing: m.group().limb(rp(el2),rp(v),1.7,0.5,'skin')
                m.group()
                ring=fing
                for a0,a1 in zip(ring[:-1],ring[1:]):   # membrana: triangoli di capsule sottili
                    for u in np.linspace(0,1,9):
                        v=a0*(1-u)+a1*u; sag=1-0.24*np.sin(np.pi*u); v=el2+(v-el2)*sag; m.limb(rp(el2),rp(v),1.0,0.8,'wing',k=1.6)
            else:
                for u,(ln,an) in enumerate(((44,40),(32,72))):
                    m.group().ell(T@tr(s*5,0,-11*b)@ry(s*(52 if s>0 else -20))@rz(-s*(an+14-wa))@tr(0,4+(ln+10)/2,0),9.0-u*2,(ln+10)/2,0.7,'wing',pat=ribs(1,6.5,-0.25,u*2))
    if h.get('tent'):
        for i in range(6):
            s=-1 if i%2 else 1; A=(W@[s*(9+i),6+i*4.5,-7,1])[:3]; m.group(); pr=A
            for u in range(1,5):
                t=u/4; c=A+np.array([s*(8+i*2.2)*t*1.4, (-10+20*np.sin(i*1.7))*t*t+4*np.sin(t*4+i+q['tail']*0.12), -12*t+4*np.sin(i+t*5)]); m.limb(pr,c,3.0*(1-t)+1.3,3.0*(1-t-0.05)+1.0,'skin2',k=1.5); pr=c
            m.ell(tr(*pr),2.3,2.3,2.3,'spine',k=0.5)
    m.mouth=(Hd@[0,-2,17,1])[:3]; m.headM=Hd; m.chestM=T
    return m
