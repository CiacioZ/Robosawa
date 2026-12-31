"""navi.py - Le navicelle della Sortita: le cinque terrestri, le aliene (una per famiglia e per
nemesi, i droni di Kurogane, il disco generico) e la nave madre. Viste dall'alto a tre quarti:
le terrestri puntano in su, le aliene in giù. Le aliene si ricolorano con le tinte del Boss."""
import numpy as np
from kit import *
import bestie
HULL=['#12161e','#262e3c','#434f62','#6b7a8c','#9dacb8','#dbe4e6']; HULL2=['#0d1017','#1b212c','#303a49','#4d5a6b','#74828f','#a9b5bb']
ACC=['#3a0b12','#74161c','#b52a22','#e6502c','#ff8a4e','#ffc899']; GLOW=['#ff6b1b','#ff8b2b','#ffb13b','#ffd75b','#fff1a1','#fffffe']
ALIEN=dict(hull=ramp(*HULL,rim='#8fd0ff',spec=2.0,gain=0.92),hull2=ramp(*HULL2,rim='#6aa8e0',spec=1.0,gain=0.92),acc=ramp(*ACC,rim='#ffd0c0',spec=1.5,gain=0.95),glow=ramp(*GLOW,glow=True),dark=ramp('#05060a','#0b0d14','#141823','#212837','#343e50','#4d596b',rim='#a08070'))
def lines(*l,w=0.28,d=-0.34): return grooves(list(l),w,d)
def lamps(n,mat='glow',w=0.16,lo=-9,hi=9):
    def f(p,nn): a=np.arctan2(p[:,2],p[:,0])/(2*np.pi)*n; return np.zeros(len(p),np.float32),[(mat,(np.abs(a-np.round(a))<w)&(p[:,1]>lo)&(p[:,1]<hi))]
    return f
# ---- aliene. Davanti = +z (giù sullo schermo), y = in alto. a = fase dell'animazione (0..2π)
def B0(a,roll=7,bob=0.0): return rz(roll*np.sin(a))@rx(3*np.sin(a+1))
def corazzati(a):
    m=Model(); B=B0(a,4); m.group().cyl(B,13,3.4,'hull',b=1.4,pat=lines((0,0),(2,0))); m.box(B@ry(45),11.5,3.0,11.5,'hull',r=1.2,k=1.0)
    for i in range(6):
        X=B@ry(i*60+30)@tr(0,0,12.6)@rx(16); m.group().box(X@tr(0,1.0,2.0),6.2,1.7,4.4,'hull2',r=0.8,tx=0.8,pat=lines((0,0))); m.group().box(X@tr(0,2.6,3.4),2.2,0.6,1.6,'acc',r=0.3)
    m.group().cyl(B@tr(0,4.2,0),7.4,2.2,'hull2',b=0.8,pat=lamps(8)); m.group().ell(B@tr(0,6.4,0),5.0,3.6,5.0,'acc')
    for s in(-1,1): m.group().cyl(B@tr(s*4.6,1.4,17)@rx(90),1.8,6,'hull',b=0.3); m.group().ell(B@tr(s*4.6,1.4,23.4),1.6+0.5*np.sin(a*2),1.6+0.5*np.sin(a*2),1.2,'glow')
    return m
def veloci(a):
    m=Model(); B=B0(a,16); m.group().limb(at(B,0,0,20),at(B,0,0.6,-4),0.7,4.0,'hull'); m.limb(at(B,0,0.6,-4),at(B,0,0.4,-15),4.0,2.4,'hull',k=1)
    for s in(-1,1):
        m.group().fin(B@tr(s*2,0,-1)@rz(-s*90)@ry(0)@rx(-34),7.0,21,0.8,'hull2',t=0.12); m.group(); chain(m,[at(B,s*3,0,2),at(B,s*12,-0.4,8),at(B,s*15,-1,18)],[1.8,1.6,0.3],'acc',k=0.8); m.group().fin(B@tr(s*1.6,2.4,-9)@rz(-s*24)@rx(-40),2.6,9,0.7,'acc',t=0.2)
        m.group().ell(B@tr(s*3.2,0.2,-15.6),1.7,1.7,2.4+0.8*np.sin(a*3+s),'glow')
    m.group().ell(B@tr(0,3.0,3.4),1.9,1.5,4.4,'glow'); return m
def rigeneranti(a):
    m=Model(); B=B0(a,5); p=1+0.05*np.sin(a); m.group().ell(B@tr(0,1,2),10.5*p,7.4*p,12*p,'hull',pat=folds(5,-0.26)); m.ell(B@tr(0,0,11),6.4,5,6,'hull',k=4); m.group().ell(B@tr(0,5.4,-0.6),6.4*p,4.2*p,7.4*p,'glow'); 
    for i in range(5): an=(i-2)*36; m.group(); chain(m,[at(B@ry(an),0,3.6,8),at(B@ry(an),0,7.6*p,1),at(B@ry(an),0,4.6,-8)],[1.0,1.3,1.0],'acc',k=0.8)
    for i in range(5):
        x=(i-2)*4.4; w=3.4*np.sin(a+i*1.3); m.group(); chain(m,[at(B,x,0,-7),at(B,x*1.25+w*0.5,-1,-14),at(B,x*1.4+w,-1,-21),at(B,x*1.3-w*0.6,-1,-27+abs(i-2)*2)],[2.4,1.9,1.4,0.4],'hull2',k=1)
    for s in(-1,1): m.group(); chain(m,[at(B,s*6,0,10),at(B,s*11,0,15),at(B,s*(7+1.4*np.sin(a*2)),-0.4,21)],[2.2,1.7,0.3],'acc',k=0.8)
    return m
def divoratori(a):
    m=Model(); B=B0(a,4); m.group().torus(B,11.4,3.6,'hull',pat=lamps(10,'hull2',0.10)); m.group().ell(B,8.6,3.4,8.6,'dark'); m.group().ell(B@tr(0,0.6,0),5.4+0.7*np.sin(a*2),4,5.4+0.7*np.sin(a*2),'glow')
    for i in range(8): an=i*45+np.degrees(a)*0.125; X=B@ry(an); m.group().limb(at(X,0,1.4,10.4),at(X,0,2.6,3.6),1.7,0.3,'acc')
    for i in range(3): X=B@ry(i*120+180); m.group().box(X@tr(0,0,14.6),4.4,2.6,3.6,'hull2',r=1,tx=0.8); m.group(); chain(m,[at(X,0,0,17),at(X,3.4,0,21),at(X,1,-0.6,26)],[2.2,1.8,0.3],'hull',k=0.8); m.group(); chain(m,[at(X,0,0,17),at(X,-3.4,0,21),at(X,-1,-0.6,26)],[2.2,1.8,0.3],'hull',k=0.8)
    return m
def spettri(a):
    m=Model(); B=B0(a,8)@rx(-6); m.group().ell(B@tr(0,0,-1),17,3.4,9.4,'hull'); m.ell(B@tr(0,0,8.6),14,6,8,'hull',op=1,k=1.5)            # mezzaluna
    m.group().ell(B@tr(0,3.4,-2),7,5.6,6.4,'hull2',pat=folds(3.6,-0.4)); m.group().ell(B@tr(0,2.0,3.6)@rx(30),4.2,1.6,3.4,'glow')
    for s in(-1,1): m.group().limb(at(B,s*15,0,1),at(B,s*13.4,-0.4,15),2.1,0.3,'hull'); m.group().ell(B@tr(s*11,2.0,-1.4),1.7,1.3,1.7,'glow')
    X=B@tr(0,8+0.8*np.sin(a),-2); m.group().torus(X@rx(6*np.sin(a)),9.4,0.8,'acc'); 
    for i in range(4): w=2*np.sin(a+i); m.group(); chain(m,[at(B,(i-1.5)*6,0,-8),at(B,(i-1.5)*6.6+w,-1,-14),at(B,(i-1.5)*6.4-w,-1,-20)],[1.7,1.2,0.3],'acc',k=0.8)
    return m
def sciame(a):
    m=Model(); B=B0(a,10); m.group().ell(B@tr(0,0,3),4.6,3.8,5.4,'hull'); m.group()
    for i in range(4): m.ell(B@tr(0,0.4-i*0.2,-4-i*3.6),4.6-i*0.9,3.8-i*0.7,2.9,'acc' if i%2==0 else 'hull2',k=0.6)
    m.group().limb(at(B,0,0,-16),at(B,0,-0.4,-22),1.0,0.2,'dark')
    for s in(-1,1):
        f=16*np.sin(a*4); m.group().ell(B@tr(s*2.4,2.8,1)@ry(s*(18+f*0.4))@rz(s*(8+f*0.8))@tr(s*8,0,-2.4),8.4,0.6,3.2,'glass'); m.group().ell(B@tr(s*2,2.4,-2)@ry(s*(40+f*0.4))@rz(s*(6+f*0.6))@tr(s*6,0,-1.6),6.2,0.6,2.5,'glass')
        m.group().ell(B@tr(s*3.0,1.6,7),2.0,2.0,2.4,'glow'); m.group().limb(at(B,s*2,-1,8),at(B,s*3.6,-1.4,13),1.2,0.3,'dark')
    return m
def vampiri(a):
    m=Model(); B=B0(a,8); f=5*np.sin(a*2); m.group().limb(at(B,0,0.4,10),at(B,0,0.6,-9),2.8,3.6,'hull'); m.group().ell(B@tr(0,3.2,3),2.0,1.6,4,'glow')
    for s in(-1,1):
        P=[(s*3,0,5),(s*13,1+f*0.3,9),(s*24,-1+f,3)]; m.group(); chain(m,[at(B,*p) for p in P],[1.9,1.5,0.4],'hull2',k=0.8); m.group(); root=np.array([s*3,0,-1.0])
        tips=[(s*24,-1+f,3),(s*20,0+f*0.7,-9),(s*13,0.4+f*0.4,-13),(s*6,0.4,-14)]
        for u0,u1 in zip(tips[:-1],tips[1:]):
            for t in np.linspace(0,1,7): e=np.array(u0)*(1-t)+np.array(u1)*t; hub=np.array([s*11,0.8+f*0.3,7.4]); e=hub+(e-hub)*(1-0.26*np.sin(np.pi*t)); m.limb(at(B,*hub),at(B,*e),0.9,0.7,'acc',k=0.8)
        for t in(0.0,0.5,1.0): e=np.array(tips[1])*(1-t)+np.array(tips[2])*t; m.group().limb(at(B,s*11,1.4+f*0.3,7.4),at(B,*(e+[0,0.6,0])),0.8,0.4,'hull2')
        m.group().limb(at(B,s*1.8,1.4,9),at(B,s*3.4,3,14),1.2,0.2,'hull'); m.group().ell(B@tr(s*1.8,0.4,-11),1.4,1.4,1.8+0.5*np.sin(a*3),'glow')
    return m
def viaggiatori(a):
    m=Model(); B=B0(a,3); d=np.degrees(a); m.group().ell(B@tr(0,1,0),6,6,6,'hull'); m.group().ell(B@tr(0,3.4,3.6),3.4,3.2,2.8,'glow')
    for R,r,rx_,rz_,sp in((14,1.3,10,0,0.25),(18.4,1.0,0,18,-0.25)):
        X=B@rz(rz_*np.sin(a))@rx(rx_*np.sin(a+1)); m.group().torus(X,R,r,'acc')
        for i in range(8 if R<16 else 4): an=i*(45 if R<16 else 90)+d*sp*(1 if R<16 else 1); m.group().box(X@ry(an)@tr(0,0,R),0.9,1.0,2.4 if R<16 else 4.2,'hull2' if R<16 else 'hull',r=0.3,tx=0.6)
    for i in range(3): X=B@ry(i*120+d/3+60); m.group().spike(X@tr(0,0,7)@rx(90),1.8,0.2,6.4,'hull2')
    return m
def ferrofagi(a):
    m=Model(); B=B0(a,5); m.group(); chain(m,[at(B,*p) for p in((-9.5,0,11),(-9.5,0,0),(-6.6,0,-7),(0,0,-10),(6.6,0,-7),(9.5,0,0),(9.5,0,11))],[4.4]*7,'acc',k=1.5)
    for s in(-1,1): m.group().limb(at(B,s*9.5,0,11.6),at(B,s*9.5,0,18),4.7,4.7,'hull'); m.group().ell(B@tr(s*4.6,0.4,19+1.2*np.sin(a*2+s)),1.3,1.3,1.3,'glow')
    m.group().box(B@tr(0,1.4,-9),7.4,4.4,6.4,'hull2',r=1.2,tx=0.84,pat=lines((0,-3),(0,3))); m.group().ell(B@tr(0,5.4,-8),3.4,2.6,3.4,'glow'); 
    for s in(-1,1): m.group().cyl(B@tr(s*5.4,1.6,-17)@rx(90),2.3,3.4,'hull',b=0.4); m.group().ell(B@tr(s*5.4,1.6,-20.8),1.9,1.9,1.4+0.6*np.sin(a*3),'glow')
    m.group().ell(B@tr(0,0.6,7+1.5*np.sin(a)),3.8,3.2,3.6,'dark',pat=rock(2,0.3)); return m
def invasori(a):
    m=Model(); B=B0(a,8); m.group().ell(B,17,4.0,17,'hull',pat=lamps(12,'glow',0.13,-1.6,1.2)); m.group().ell(B@tr(0,2.6,0),10.5,3.4,10.5,'hull2',pat=lines((0,0),(2,0))); m.group().ell(B@tr(0,5.0,0),6.4,5.4,6.4,'glass2'); m.group().ell(B@tr(0,5,0.6),3,3.4,3,'acc'); m.group().torus(B@tr(0,3.6,0),7.0,1.0,'acc'); return m
def kurogane(a):
    m=Model(); B=B0(a,10); m.group().limb(at(B,0,0,19),at(B,0,0.6,-6),0.8,4.4,'hull'); m.limb(at(B,0,0.6,-6),at(B,0,0.4,-13),4.4,3.4,'hull',k=1)
    for s in(-1,1): m.group().fin(B@tr(s*2,0,1)@rz(-s*90)@rx(-44),10,23,1.0,'hull2',t=0.30,pat=lines((1,8),(1,15))); m.group().limb(at(B,s*18,0.4,-20),at(B,s*18,0.4,-4),1.0,1.0,'acc'); m.group().ell(B@tr(s*3.4,0.6,-14),1.8,1.6,1.6+0.7*np.sin(a*3+s),'glow'); m.group().fin(B@tr(s*3,2,-6)@rz(-s*30)@rx(-40),3,8,0.7,'acc',t=0.2)
    m.group().box(B@tr(0,3.4,4)@rx(10),2.6,0.8,1.6,'glow',r=0.3); return m
def guardia(a):          # la guardia dell'Imperatore: una corona con in mezzo l'occhio, e due lame davanti
    m=Model(); B=B0(a,5); m.group().ell(B,11,3.8,10,'hull',pat=lines((0,0))); m.group().torus(B@tr(0,2.2,0),8.4,1.5,'acc'); m.group().ell(B@tr(0,3.6,0.6),5.2+0.3*np.sin(a*2),3.6,5.2+0.3*np.sin(a*2),'glow'); m.group().ell(B@tr(0,6.4,1.4),1.3,1.4,3.0,'dark')
    for i in range(5): an=180+(i-2)*30; ln=(13,16,20,16,13)[i]; m.group().spike(B@ry(an)@tr(0,0.6,7.6)@rx(76)@tr(0,0,0),2.5,0.3,ln,'acc')
    for s in(-1,1):
        m.group(); chain(m,[at(B,s*8,0.4,-3),at(B,s*16,0.2,2),at(B,s*18.4,-0.4,12),at(B,s*13,-1,24)],[3.4,3.0,2.2,0.3],'hull2',k=1.0); m.group(); chain(m,[at(B,s*9,1.8,-2),at(B,s*15.6,1.8,3),at(B,s*17.4,1.0,11)],[1.2,1.0,0.3],'acc',k=0.5); m.group().ell(B@tr(s*4.4,0.4,-9.8),1.5,1.5,1.8+0.6*np.sin(a*3+s),'glow')
    return m
def volanti(a):          # un rapace: becco, ali di tre penne d'acciaio per parte che battono, coda a ventaglio
    m=Model(); B=B0(a,7); f=np.sin(a*2); m.group().limb(at(B,0,0.2,12),at(B,0,0.6,-9),3.1,2.6,'hull'); m.group().ell(B@tr(0,1.0,13.4),3.4,2.9,3.8,'hull',k=0); m.group(); chain(m,[at(B,0,0.8,16),at(B,0,0.6,20),at(B,0,-0.8,22.6)],[1.9,1.2,0.3],'acc',k=0.6)
    for s in(-1,1):
        m.group().ell(B@tr(s*2.4,2.3,14.6),1.2,0.9,1.3,'glow'); el=(s*11,2.0+f*2.2,5.5); tip=[(s*28,-1+f*4.6,-1.5),(s*25,-0.6+f*3.8,-9.5),(s*18,0.2+f*2.6,-14.5)]
        m.group(); chain(m,[at(B,s*2.4,0.8,5),at(B,*el)],[2.5,2.0],'hull2',k=0.8)
        for i,t in enumerate(tip):
            m.group(); c=[el[0]+(t[0]-el[0])*0.55+s*1.8,el[1]+(t[1]-el[1])*0.4+0.5,el[2]+(t[2]-el[2])*0.42]; chain(m,[at(B,el[0]-s*i*2.6,el[1]-0.3*i,el[2]-i*0.8),at(B,*c),at(B,*t)],[3.0-0.2*i,3.5-0.3*i,0.5],('hull','acc','hull2')[i],k=0.8)
        m.group().limb(at(B,s*1.2,0.5,-8),at(B,s*5.6,0.2,-18.6),1.7,0.4,'hull2'); m.group().ell(B@tr(s*3.6,-0.4,-7.6),1.3,1.3,1.8+0.7*np.sin(a*3+s),'glow')
    m.group().limb(at(B,0,0.9,-7),at(B,0,0.6,-20.4),1.8,0.4,'acc'); return m
def covata(a):           # una chioccia corazzata: fra le zampe tiene il grappolo d'uova che va a sganciare
    m=Model(); B=B0(a,4); p=1+0.05*np.sin(a*2); m.group().ell(B@tr(0,3.4,-8),11.6,7.4,10.4,'hull',pat=folds(4.4,-0.34)); m.group().ell(B@tr(0,6.0,3.2),5.6,4.2,5.4,'hull2'); 
    for s in(-1,1): m.group().ell(B@tr(s*2.5,8.0,6.0),1.7,1.3,1.6,'glow')
    for i,(x,y,z,r) in enumerate(((0,-1.6,16.4,4.9),(-7.4,-0.8,12.6,4.5),(7.4,-0.8,12.6,4.5),(-3.8,0.8,9.0,4.2),(3.8,0.8,9.0,4.2))): m.group().ell(B@tr(x,y,z),r*p,r*p*0.92,r*1.18*p,'acc'); m.group().ell(B@tr(x-0.3,y+r*0.78,z+0.5),r*0.42,r*0.3,r*0.52,'glow')
    for s in(-1,1):
        for k,(z0,x1,z1,x2,z2) in enumerate(((2,16,9,9.5,21.5),(-6,19.5,-1,19,11),(-13,18,-13,21,-4))): w=0.9*np.sin(a+k*1.4+s); m.group(); chain(m,[at(B,s*8.4,3.2,z0),at(B,s*(x1+w*0.5),3.4,z1),at(B,s*(x2+w),-1.4,z2+w)],[2.0,1.6,0.35],'hull2',k=0.8)
        m.group().ell(B@tr(s*5.4,2.4,-18.0),2.0,1.9,1.5+0.6*np.sin(a*3),'glow')
    return m
def colossi(a):          # una fortezza volante a gradoni, con un occhio solo: i quattro cannoni sono disegni a parte (cannone)
    m=Model(); B=B0(a,1.4); g=np.sin(a); m.group().box(B@tr(0,0,-2),46,7,15,'hull',r=3,tx=0.92,pat=grooves([(0,x) for x in(-34,-17,17,34)],0.7,-0.5)); m.group().box(B@tr(0,6.5,-4),34,4.6,11.5,'hull2',r=2.4,tx=0.9,pat=lines((2,-8),(2,0))); m.group().box(B@tr(0,12,-6),18,4,8.5,'hull',r=2,tx=0.86)
    for s in(-1,1):
        m.group().box(B@tr(s*48,0.4,2)@ry(s*16),12.5,8.2,18,'hull2',r=3,tx=0.9,pat=lines((2,-8),(2,6))); m.group().box(B@tr(s*48.5,7.6,2)@ry(s*16),8.4,2.4,13,'acc',r=1.6); m.group(); chain(m,[at(B,s*42,3,14),at(B,s*50,1,26),at(B,s*45,-3,37)],[5.4,4.0,0.6],'hull',k=1.4)
        for k,x in enumerate((13,27)): m.group().spike(B@tr(s*x,14-k*4.4,-12)@rx(-38)@rz(-s*(9+k*9)),3.0-k*0.4,0.4,15-k*3,'acc')
        for x in(12,30): m.group().cyl(B@tr(s*x,1,-18.6)@rx(90),4.6,3.2,'dark',b=0.6); m.group().ell(B@tr(s*x,1,-22.4),3.8,3.8,2.6+1.0*np.sin(a*3+x),'glow')
        for k in range(4): m.group().box(B@tr(s*(22+k*4.4),10.8,1.2),1.1,0.7,0.8,'glow',r=0.2)
    m.group().ell(B@tr(0,6.2,12),13.5,9.5,11,'hull2',pat=folds(5,-0.25)); m.group().torus(B@tr(0,8.6,18.6)@rx(58),7.0,1.9,'acc'); m.group().ell(B@tr(0,8.4,18.4),5.4+0.3*g,4.6,5.0,'glow'); m.group().ell(B@tr(0.9*g,11.0,21.8),1.4,2.4,1.6,'dark')
    for s in(-1,1): m.group().limb(at(B,s*8,0,18),at(B,s*5,-3,30),3.4,0.6,'acc')
    return m
def cannone(a,rotto=False):
    m=Model(); B=np.eye(4)
    if rotto: m.group().cyl(B,7.6,2.4,'dark',b=0.8); m.group().ell(B@tr(1,2,0),4.6,1.6,4.2,'hull2',pat=rock(3,0.8)); m.group().limb(at(B,-2,2,3),at(B,-5,1,9.4),1.8,1.0,'dark'); return m
    m.group().cyl(B,8.0,2.6,'hull2',b=0.9,pat=lamps(6,'acc',0.12)); m.group().ell(B@tr(0,3.4,-0.6),5.8,4.4,5.8,'hull'); 
    for s in(-1,1): m.group().limb(at(B,s*2.3,3.0,3),at(B,s*2.3,2.4,14.5),1.9,1.7,'hull2'); m.group().ell(B@tr(s*2.3,2.4,15.4),1.5+0.4*np.sin(a*2),1.5,1.3,'glow')
    m.group().ell(B@tr(0,7.2,-0.4),2.0,1.4,2.0,'acc'); return m
def uovo(a):
    m=Model(); B=rz(7*np.sin(a))@rx(-14); p=1+0.04*np.sin(a*2); m.group().ell(B,7.4*p,7.4*p,9.6,'acc'); m.group().ell(B@tr(0,4.6,2.4),4.2,3.6*p,4.6,'glow'); m.group().ell(B@tr(1.6*np.sin(a),7.6,3.6),1.5,1.0,2.0,'dark')
    for i in range(5): an=i*72+18; m.group().limb(at(B@ry(an),0,-1,6.6),at(B@ry(an),0,4.6,5.0),1.5,0.4,'hull2')
    return m
def piccolo(a):
    m=Model(); B=rz(8*np.sin(a)); m.group().ell(B@tr(0,0.6,5),5.6,4.4,5.4,'hull'); w=[2.6*np.sin(a*2-i*0.9) for i in range(4)]; m.group(); chain(m,[at(B,0,0.4,2)]+[at(B,w[i]*(0.4+0.3*i),0.2,-3.4-i*4.0) for i in range(4)],[4.4,3.8,3.0,2.0,0.5],'hull2',k=1)
    for s in(-1,1):
        m.group().ell(B@tr(s*2.6,3.4,7.2),1.9,1.5,2.0,'glow'); m.group(); chain(m,[at(B,s*3.4,0,8.6),at(B,s*(5.6+0.8*np.sin(a*3)),0,12.4),at(B,s*(1.8+0.8*np.sin(a*3)),-0.4,15.4)],[1.5,1.2,0.3],'acc',k=0.6)
        m.group(); chain(m,[at(B,s*4.6,0.4,2),at(B,s*(9.4+np.sin(a*2)),0.6,-0.6),at(B,s*(12+np.sin(a*2)),-0.4,-5)],[1.4,1.1,0.3],'acc',k=0.6)
    return m
ALIENS=dict(invasori=invasori,corazzati=corazzati,veloci=veloci,rigeneranti=rigeneranti,divoratori=divoratori,spettri=spettri,sciame=sciame,vampiri=vampiri,viaggiatori=viaggiatori,ferrofagi=ferrofagi,kurogane=kurogane,volanti=volanti,covata=covata,colossi=colossi,uovo=uovo,piccolo=piccolo,guardia=guardia)
AZ=dict(corazzati=0.80,veloci=0.86,rigeneranti=0.76,divoratori=0.74,spettri=0.86,sciame=0.80,vampiri=0.78,viaggiatori=0.82,ferrofagi=0.80,invasori=0.94,kurogane=0.88,guardia=0.86,volanti=0.92,covata=0.92,colossi=0.47,uovo=0.86,piccolo=0.74)
ALIEN.update(glass=ramp('#4a6070','#7a96a4','#a8c4cc','#d0e4e6','#eef8f6','#ffffff',rim='#ffffff'),glass2=ramp('#0e2a3a','#164a5e','#247c8e','#46b4ba','#8ee4d8','#e8fff6',rim='#ffffff',spec=3))
# ---- terrestri: davanti = +z, ma guardate da dietro puntano in su
def TER(c1,c2): return dict(body=ramp('#39303c','#6c5c62','#a4918a','#d4c4ac','#f0e4c8','#fffaf0',rim='#ffffff',spec=2),col=ramp(*c1,rim='#ffffff',spec=2),col2=ramp(*c2,rim='#ffffff',spec=1),dark=ramp('#07070d','#10121c','#1e222e','#343a48','#525a68','#7c8692'),glass=ramp('#0a2a44','#10527a','#1c8ab4','#46c0de','#98ecf6','#f0ffff',spec=3),fire=ramp('#2a8aff','#4ab0ff','#7ad4ff','#b4f0ff','#eaffff','#ffffff',glow=True),burn=ramp('#0c0a0e','#1c181c','#302a2c','#4a4240','#6c625c','#948a80'))
TEAM=[TER(('#3a0a16','#741420','#b02020','#e03a24','#ff6e42','#ffb890'),('#0b1424','#152a44','#22466a','#3a6c94','#6498ba','#a4c8d8')),TER(('#0a1838','#123068','#1e54a4','#347ed4','#6eb0f4','#c4e2ff'),('#3a2408','#74480e','#b8781a','#eca82a','#ffd05e','#fff0b0')),TER(('#4a2806','#8a500a','#d08a12','#f8b828','#ffdc66','#fff8c0'),('#3a0a16','#741420','#b02020','#e03a24','#ff6e42','#ffb890')),TER(('#08281c','#0e5236','#1a8854','#3cbc72','#80e49c','#d4ffd8'),('#0b1424','#152a44','#22466a','#3a6c94','#6498ba','#a4c8d8')),TER(('#220c3c','#441a70','#6c30a8','#9a54dc','#c890fa','#f0d8ff'),('#3a2408','#74480e','#b8781a','#eca82a','#ffd05e','#fff0b0'))]
SHAPES=[dict(sweep=-30,span=19,chord=7.6,cf=5,tail=2,eng=2),dict(sweep=-52,span=22,chord=10,cf=0,tail=1,eng=1),dict(sweep=20,span=17,chord=6.4,cf=7,tail=2,eng=2),dict(sweep=-14,span=20,chord=6.2,cf=0,tail=2,eng=3),dict(sweep=-42,span=16,chord=8.6,cf=8,tail=1,eng=2)]
def terran(i,a,wreck=False,flame=1.0,flat=False,B=None):
    s0=SHAPES[i]; m=Model(); B=rz(0 if wreck else 9*np.sin(a))@rx(2*np.sin(a+1)) if B is None else B
    if wreck: B=rz(34)@ry(28)@rx(12)
    c=(lambda x:'burn' if wreck and x!='dark' else x)
    m.group().limb(at(B,0,0,20),at(B,0,0.4,4),0.9,3.6,c('body')); m.limb(at(B,0,0.4,4),at(B,0,0.8,-13),3.6,4.0,c('body'),k=1.2); m.group().limb(at(B,0,0,20.4),at(B,0,0,15),0.8,2.0,c('col'))
    m.group().ell(B@tr(0,3.6,5.4),2.1,2.0,5.4,c('glass')); m.group().box(B@tr(0,3.4,-6),2.0,2.4,6.4,c('col2'),r=1.0,tx=0.7)
    for s in(-1,1):
        if wreck and s>0: continue
        W=B@tr(s*2.6,-0.2,-2)@rz(-s*90)@rx(s0['sweep']) if not flat else B@tr(s*2.6,-0.2,-2)@rz(s*5)@ry(-s*s0['sweep'])@rz(-s*90)@ry(90); m.group().fin(W,s0['chord'],s0['span'],1.0,c('col'),t=0.34,pat=grooves([(1,s0['span']*0.5)],0.8,-0.5)); tip=at(W,0,s0['span'],0); m.group().limb(tip+unit(B[:3,2])*-4,tip+unit(B[:3,2])*7,1.2,0.6,c('body'))
        if s0['cf']: m.group().fin(B@tr(s*2,0.4,10)@rz(-s*90)@rx(-26) if not flat else B@tr(s*2,0.4,10)@ry(s*26)@rz(-s*90)@ry(90),2.6,s0['cf']+2,0.7,c('col2'),t=0.4)
        if s0['tail']==2: m.group().fin(B@tr(s*3.4,2.6,-9)@rz(-s*26)@rx(-36) if not flat else B@tr(s*3.4,2.6,-9)@rz(-s*24)@rx(-36)@ry(90),3.6,9.4,0.8,c('col'),t=0.45)
        m.group().limb(at(B,s*4.0,-0.6,2),at(B,s*4.2,-0.6,-9),2.0,2.6,c('col2'))
    if s0['tail']==1: m.group().fin(B@tr(0,4,-8)@rx(-40),0.9,11,3.8,c('col'),t=0.5)
    ex=[0] if s0['eng']==1 else ([-4.2,4.2] if s0['eng']==2 else [-5,0,5])
    for x in ex:
        m.group().cyl(B@tr(x,0.2,-14)@rx(90),2.7,2.2,'dark',b=0.5)
        if not wreck and flame>0: L=(8+4*np.sin(a*3+x))*flame; m.group().limb(at(B,x,0.2,-15.4),at(B,x,0.2,-15.4-L),2.1,0.4,'fire')
    return m
# ---- le navi mandate dalle regioni nell'assalto finale: tutte uguali, piccole, ognuna coi suoi colori
def REG(c1,c2): d=TER(c1,c2); d['body']=ramp('#2c3440','#525e6c','#8494a0','#b8c6cc','#e2ecec','#ffffff',rim='#ffffff',spec=2); return d
REGIONI=dict(nord_america=REG(('#101a4a','#1c2f84','#2f50c4','#4f7cf0','#8cb0ff','#d8e6ff'),('#4a0a16','#8a1622','#c82a30','#f04a40','#ff8a70','#ffd0c0')),
 europa=REG(('#0a2050','#12388c','#1e5ac8','#3a86f0','#7ab8ff','#d0e8ff'),('#5a3a06','#9a6a0c','#dca01c','#ffd040','#ffe88a','#fffbd8')),
 asia=REG(('#4a0c0c','#8a1a14','#c8341c','#f0602c','#ff9a5c','#ffdcb8'),('#5a3a06','#9a6a0c','#dca01c','#ffd040','#ffe88a','#fffbd8')),
 giappone=REG(('#5a5a68','#8a8a98','#bcbcc8','#e4e4ec','#fafaff','#ffffff'),('#5a0a18','#a01428','#e02838','#ff5050','#ff9088','#ffd4cc')),
 sud_america=REG(('#083a1a','#0e6a2c','#1c9c40','#44cc5c','#8cf08c','#dcffd0'),('#5a4a06','#a08a0c','#e0c81c','#fff040','#fff88a','#ffffd8')),
 africa=REG(('#5a2a06','#94480a','#d07214','#f89c30','#ffc874','#fff0cc'),('#083a1a','#0e6a2c','#1c9c40','#44cc5c','#8cf08c','#dcffd0')),
 medio_oriente=REG(('#4a3a20','#7c6438','#b49858','#dcc484','#f6e6b8','#fffbe8'),('#064a44','#0c7c70','#18b4a0','#4ce0c8','#98fae4','#e0fffa')),
 oceania=REG(('#064a54','#0c7c8c','#18b0c0','#4cdce4','#98f8f8','#e0ffff'),('#2c3440','#525e6c','#8494a0','#b8c6cc','#e2ecec','#ffffff')))
def regione(a,wreck=False):
    m=Model(); B=rz(8*np.sin(a))@rx(2*np.sin(a+1)) if not wreck else rz(30)@ry(-24)@rx(10); c=(lambda x:'burn' if wreck and x!='dark' else x)
    m.group().limb(at(B,0,0,19),at(B,0,0.4,3),0.8,3.4,c('body')); m.limb(at(B,0,0.4,3),at(B,0,0.6,-11),3.4,3.0,c('body'),k=1); m.group().ell(B@tr(0,3.0,4.4),1.9,1.8,4.6,c('glass')); m.group().limb(at(B,0,0,19.4),at(B,0,0,14.6),0.7,1.8,c('col2'))
    for s in(-1,1):
        if wreck and s<0: continue
        W=B@tr(s*1.6,-0.4,-1)@rz(-s*90)@rx(-44); m.group().fin(W,9.4,20,1.0,c('col'),t=0.12,pat=grooves([(1,11.5)],0.9,-0.4)); tip=at(W,0,18.4,0); m.group().limb(tip-unit(B[:3,2])*5,tip+unit(B[:3,2])*5,1.1,0.5,c('col2')); m.group().fin(B@tr(s*3,2.0,-8)@rz(-s*22)@rx(-38),2.6,8,0.7,c('col2'),t=0.3)
    m.group().cyl(B@tr(0,0.4,-12)@rx(90),2.6,2.0,'dark',b=0.5)
    if not wreck: m.group().limb(at(B,0,0.4,-13.4),at(B,0,0.4,-20-3.4*np.sin(a*3)),2.0,0.4,'fire')
    return m
def mothership():
    """una mezzaluna corazzata a segmenti, con le corna in avanti; fra le corna, sospesa nei tentacoli, la capsula col Boss"""
    m=Model(); B=np.eye(4); r=np.random.default_rng(5); m.group()
    arc=np.array([(0,0,-22),(46,1,-20),(92,1,-6),(130,0,20),(150,-3,56),(146,-5,92)],float); R=np.array([26,25,22,17,10,1.2])
    def P(t): t=np.clip(t,0,4.999); i=int(t); u=t-i; u2=u*u*(3-2*u)*0.4+u*0.6; return arc[i]*(1-u2)+arc[i+1]*u2,R[i]*(1-u)+R[i+1]*u
    ts=np.linspace(0,5,21)
    for s in(-1,1): S=np.array([s,1,1.0]); chain(m,[P(t)[0]*S for t in ts],[P(t)[1] for t in ts],'hull2',k=5)
    for s in(-1,1):
        S=np.array([s,1,1.0])
        for i,t in enumerate(np.arange(0.42,4.2,0.42)):                      # le piastre della corazza, una sull'altra
            a,ra=P(t-0.17); b,rb=P(t+0.17); m.group().limb(a*S+[0,1.8,0],b*S+[0,1.8,0],ra*1.03,rb*1.10,'hull')
            for q in(-0.62,-0.38,0.30,0.55):                                  # gli oblò, a file
                for w in(-0.10,0.0,0.10):
                    if r.random()<0.34: continue
                    c,rc=P(t+w); y=rc*1.09*np.sqrt(1-q*q); m.box(tr(*(c*S+[0,y+1.4,q*rc*1.09])),1.1,1.0,0.7,'glow',r=0.2)
    m.group().ell(B@tr(0,14,-22),40,20,24,'hull2',pat=folds(7,-0.25)); m.group().ell(B@tr(0,30,-26),25,11,14,'hull'); m.group().ell(B@tr(0,33,-15),13,4,5,'glow')
    for s in(-1,1):
        for k,(x,z,h) in enumerate(((30,-34,16),(62,-30,13),(94,-16,10))): m.group(); chain(m,[at(B,s*x,18,z),at(B,s*(x+4),26+h*0.4,z-6),at(B,s*(x+11),28+h,z-15)],[7-k,4.4-k*0.6,0.5],'acc',k=2)
        for k,t in enumerate((1.05,2.2,3.1)): c,rc=P(t); X=tr(s*c[0]-s*rc*0.3,rc*0.62,c[2]+rc*0.78); m.group().ell(X,9-k*1.4,6,9-k*1.4,'hull2'); m.group().ell(X@tr(0,3,1.6),5.6-k,3.6,5.6-k,'glow')
        for k in range(3): m.group(); x=26+k*13; chain(m,[at(B,s*x,-4,4),at(B,s*(x+6),-8,24+k*3),at(B,s*(x*0.55+4),-9,44+k*5),at(B,s*(9+k*3),-6,50+k*5)],[5,3.8,2.6,0.8],'acc',k=1.5)
    m.group().ell(B@tr(0,-4,46),17,13,19,'glow'); m.group().torus(B@tr(0,-4,46)@rx(90),18.4,2.4,'hull2'); m.group().torus(B@tr(0,-4,46)@rz(90)@ry(0),17.6,1.6,'hull2'); m.group().limb(at(B,0,0,8),at(B,0,-4,30),7,10,'hull2',pat=folds(4))
    return m
KEY=(-0.78,0.52,0.30); VIEWA=dict(view=0,pitch=-52,sun=(0.72,-0.55,0.10),key=KEY); VIEWT=dict(view=180,pitch=-52,sun=(0.72,-0.55,0.10),key=KEY)       # luce da in alto a sinistra, riflesso della Terra da sotto
# ---- le tinte: lo scafo prende i colori della pelle del Boss (un po' metallici), i dettagli quelli delle corna, le luci quelli del suo fuoco
def lab(c): import varianti as v; return v.M2@np.cbrt(v.M1@v.lin(c))
def unlab(x): import varianti as v; return v.srgb(np.linalg.inv(v.M1)@((np.linalg.inv(v.M2)@x)**3))
ACCENT=dict(aquilonix='becco',albatrax='penna',quetzalor='penna3',nekrovolt='osso',istrikora='punta',granitor='pine',balenorr='belly',sfingor='blu',rocciodonte='spine',gelartiglio='ice',muskorr='pine',squalarion='belly',talpadon='crystal',micelion='cap2',cristallon='crystal',kaktoro='spine',divoratori='pustule',spettri='skin',vampiri='wing',viaggiatori='belly',ferrofagi='spine',imperatore='belly')
def dye(kind,coat=0):
    import varianti
    import kaiju, robot, nuove, colossi; P=bestie.PAL.get(kind) or nuove.PAL.get(kind) or colossi.PAL.get(kind) or (kaiju.PAL['invasori'] if kind=='invasori' else None)
    if kind=='robot_nero': P=dict(skin=robot.BLACK['navy'],skin2=robot.BLACK['navy2'],spine=robot.BLACK['red'],fire=robot.BLACK['core'])
    hx1=lambda c:'#%02x%02x%02x'%tuple(int(v) for v in c); tb=varianti.table(kind)[coat-1] if coat and kind in varianti.T else dict(da=[],a=[]); tb=dict(zip(tb['da'],tb['a'])); un=lambda h:[int(h[i:i+2],16) for i in(1,3,5)]
    hexs=lambda r:[tb.get(hx1(c),hx1(c)) for c in r]; out=[]
    main='skin2' if kind=='spettri' else 'skin'
    for src,dst,steel in((HULL,hexs(P[main].ramp),0.28),(HULL2,hexs(P['skin2' if kind!='spettri' else 'spine'].ramp),0.42)):
        for c0,c1 in zip(src,dst):
            a,b=lab(bestie.np.array([int(c0[i:i+2],16) for i in(1,3,5)])),lab(bestie.np.array(un(c1))); x=b*(1-steel)+a*steel; out.append((c0,'#%02x%02x%02x'%tuple(int(v) for v in unlab(x))))
    out+=list(zip(ACC,hexs(P[ACCENT.get(kind,'spine')].ramp))); out+=list(zip(GLOW,hexs(P['fire'].ramp)))
    return dict(da=[a for a,_ in out],a=[b for _,b in out])
def recolor(im,t):
    b=im.copy(); key=(im[...,0].astype(int)<<16)|(im[...,1].astype(int)<<8)|im[...,2]
    for f,g in zip(t['da'],t['a']): b[key==int(f[1:],16),:3]=[int(g[i:i+2],16) for i in(1,3,5)]
    return b
SHIP=dict(rim=0.5,ss=4); SZ=(64,56); AN=(32,28)
if __name__=='__main__':
    from sheet import show; import sys
    R={k:render(f(0.7),ALIEN,*SZ,AN,zoom=AZ[k],**SHIP,**VIEWA) for k,f in ALIENS.items()}
    fam=dict(corazzati=['rocciodonte','karapax','talpadon','cristallon','scorpiakon'],veloci=['gelartiglio','squalarion','centurix','cometar','dunaraptor'],rigeneranti=['muskorr','idrakon','micelion','nebulon','kaktoro'])
    ims=[recolor(R[f],dye(k)) for f in fam for k in fam[f]]+[recolor(R[k],dye(k)) for k in('divoratori','spettri','sciame','vampiri','viaggiatori','ferrofagi','invasori')]+[recolor(R['kurogane'],dye('robot_nero')),recolor(R['corazzati'],dye('imperatore')),recolor(R['veloci'],dye('imperatore'))]
    ims+=[render(terran(i,0.6),TEAM[i],*SZ,AN,zoom=0.9,**SHIP,**VIEWT) for i in range(5)]
    show(ims,'/tmp/n.png',z=5,cols=5,bg=(12,16,34))
