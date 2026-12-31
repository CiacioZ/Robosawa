"""bestie.py - I ventidue mostri: tre per ognuno dei 5 biomi (le famiglie comuni si adattano al
posto in cui sorge la base), uno per ognuna delle 6 Tesi (la nemesi) e l'Imperatore dell'assalto
finale. Il davanti è +z; nella scena guardano a sinistra. Ogni funzione riceve la posa e mette i
solidi; la posa ha gli stessi campi per tutti (kaiju.POSE) e ognuno la interpreta a modo suo."""
import numpy as np
from kit import *
import kaiju
POSE=kaiju.POSE
def pal(skin,skin2,belly,spine,eye='#ffd02a',fire=('#ff6a1a','#ff8a2a','#ffb03a','#ffd65a','#fff0a0','#ffffff'),claw=None,**extra):
    d=dict(COMMON); d.update(skin=ramp(*skin),skin2=ramp(*skin2),belly=ramp(*belly),spine=ramp(*spine))
    d['eye']=ramp(*([eye]*4+['#fff4d8','#ffffff']),glow=True); d['fire']=ramp(*fire,glow=True); d['claw']=ramp(*claw) if claw else COMMON['tooth']
    for k,v in extra.items(): d[k]=v if isinstance(v,Mat) else ramp(*v)
    return d
STEEL=ramp('#16181f','#2c303c','#4a505e','#707884','#a0a8ac','#d8dcd4',rim='#ffd4a4',spec=2.0)
SNOW=ramp('#4a5478','#6e7ea6','#98acca','#c4d6e6','#e6f2f6','#ffffff',rim='#ffe6c0')
def gem(*c): return ramp(*c,rim='#ffffff',spec=3.0)
ICEFIRE=('#2a8ad8','#4ab0ee','#7ad0fa','#a8e8ff','#dcfaff','#ffffff'); GREENFIRE=('#3ad02a','#6ae83a','#a0f85a','#ccff8a','#f0ffd0','#ffffff'); PINKFIRE=('#e02a9a','#f454b4','#ff86c8','#ffb4de','#ffe0f2','#ffffff'); CYANFIRE=('#1ab8c8','#3ad8dc','#74f0e8','#a8fff0','#e0fffa','#ffffff'); VIOLETFIRE=('#7a3af0','#9a60ff','#bc8cff','#d8b6ff','#f2e2ff','#ffffff')

# ------------------------------------------------------------------ quadrupedi
def quad(m,q,H,Lb,rump,chest,sk,stance=11,up=0.55,legr=(8.5,6.2,5.2),l=(0.55,0.62),claw='claw',mat2='skin2',toe=5.0,arch=0.0,legpat=None,k=9,rear=1.5,mid=None):
    """corpo su quattro zampe. Torna le matrici di petto e bacino. Con lean<0 si impenna"""
    L=q['lean']; pitch=np.clip(L*0.5,-1,13) if L>=0 else max(L*rear,-25); base=tr(0,0,q['dx']*1.4); Hh=H-q['crouch']*0.7+q['lift']
    G=base@tr(0,Hh,-Lb*0.72)@rx(pitch); C=G@tr(0,0,Lb*1.62)
    m.group().ell(G,rump[0],rump[1],rump[2],'skin',pat=sk); mr=mid or [(a+b)/2 for a,b in zip(rump,chest)]
    m.ell(G@tr(0,arch,Lb*0.8),mr[0],mr[1],mr[2]*1.15,'skin',k=k,pat=sk); m.ell(C,chest[0],chest[1],chest[2]*(1+0.02*q['breath']),'skin',k=k,pat=sk)
    lh=(H*l[0],H*l[1]); st=[q['legL'][0],q['legR'][0]]
    for s,a in((-1,st[0]),(1,st[1])):
        hip=at(G,s*rump[0]*0.74,-rump[1]*0.1,0); f=np.array([base[0,3]+s*(stance+1),legr[2]*0.9,base[2,3]-Lb*0.86+a*0.30]); leg(m,hip,f,lh[0],lh[1],(0,0.2,1),legr,'skin',mat2,claw,toe=toe,pat=legpat or sk)
        hip=at(C,s*chest[0]*0.78,-chest[1]*0.15,2)
        if pitch<-9: f=hip+V(s*1.5,-H*0.62+(3 if s>0 else 0),H*0.42+(4 if s<0 else -2))
        else: f=np.array([base[0,3]+s*stance,legr[2]*0.9,base[2,3]+Lb*0.98-a*0.30+q['armL'][0]*0.05])
        leg(m,hip,f,lh[0],lh[1],(0,0.1,-1),legr,'skin',mat2,claw,toe=toe,pat=legpat or sk)
    return G,C
def neckhead(C,q,up,fwd,ang=0,sc=1.0):
    N=C@tr(0,up,fwd)@rx(-q['head']*0.8+ang-np.clip(q['lean']*0.25,-14,8)); return N@ry(q['yaw'])@scale(sc)
def tail(m,G,q,z0,r,n=8,L=8.0,drop=-10,curl=6,mat='skin',pat=None,floor=True,y0=0):
    P=G@tr(0,y0,z0)@rx(-drop); pts=[]
    for i in range(n+1):
        pts.append(P[:3,3].copy()); P=P@rx(curl if i>1 else 0)@ry(q['tail']*0.20+3)@tr(0,0,-L)
    if floor:
        for i in range(n+1): pts[i][1]=max(pts[i][1],r*(1-i/n)+1.4)
    m.group(); chain(m,pts,lambda t:r*(1-t)**1.1+1.0,mat,k=2.5,pat=pat); return pts

def rocciodonte(q):
    m=Model(); sk=rock(6,0.28); G,C=quad(m,q,33,23,(17,14.5,16),(16.5,14,14),sk,stance=14,legr=(9.5,8.0,6.8),toe=4.5,arch=3)
    r=np.random.default_rng(4)
    for i in range(7):       # il guscio: lastroni di roccia innevati, più alti in mezzo
        z=-13+i*8.0; hgt=[7,11,15,17,14,11,7][i]
        for s in(-1,0,1):
            X=G@tr(s*9.5,11.5-abs(s)*3.4,z+(3 if s else 0))@rz(-s*30)@rx(-12+i*3+r.uniform(-6,6)); m.group().box(X@tr(0,hgt*0.36,0),5.4-abs(s)*0.8,hgt*0.55*(1 if s==0 else 0.66),4.6,'plate',r=1.4,tx=0.42,tz=0.5,pat=snowcap(rock(4,0.24),lim=0.42))
    pts=tail(m,G,q,-14,9.5,n=6,L=8.6,drop=4,curl=2,pat=sk); T=tr(*pts[-1]); m.group().ell(T,8.4,7.4,8.0,'plate',pat=snowcap(rock(4,0.3)))
    for a in range(6): an=a*60; m.group().spike(T@ry(an)@rx(62)@tr(0,6,0),2.8,0.5,6,'plate')
    Hd=neckhead(C,q,1.5,12.5,10,1.18); head(m,Hd,q,W=6.8,H=4.6,L=6.6,skull=9.0,teeth=4,sk=sk,es=0.9)
    m.group().box(Hd@tr(0,8.6,1)@rx(-12),8.2,2.6,8.4,'plate',r=1.4,tx=0.7,tz=0.7,pat=snowcap(rock(4,0.24)))
    horn(m,Hd,(0,5,12),(0,12,15),(0,18,20),3.4,'spine')
    for s in(-1,1): horn(m,Hd,(s*7,6,-2),(s*15,8,0),(s*17,15,7),2.9,'spine')
    m.mouth=at(Hd,0,-2,14); return m
def gelartiglio(q):
    m=Model(); sk=fur(0.24); G,C=quad(m,q,40,25,(9.5,10,14),(12.5,14,13.5),sk,stance=9,legr=(8.0,4.6,3.6),l=(0.56,0.60),mid=(8.4,8.6,14),toe=5.5,rear=1.8)
    m.group(); pts=tail(m,G,q,-11,6.0,n=8,L=7.4,drop=-34,curl=-10,pat=sk,floor=False)
    for i in range(2,8): M=tr(*pts[i])@rx(-60); m.group().spike(M,2.4,0.3,11-i*0.6,'ice')
    N=C@tr(0,6,7)@rx(24-q['lean']*0.4); m.group().limb(at(C,0,4,4),at(N,0,13,4),11,7.6,'skin',pat=sk)
    Hd=N@tr(0,16,6)@rx(-24-q['head']*0.9)@ry(q['yaw'])@scale(1.12); head(m,Hd,q,W=5.0,H=3.4,L=8.6,skull=7.6,teeth=4,sk=sk,taper=0.66,eye=(5.2,4.8,5.6))
    for s in(-1,1):
        m.group().fin(Hd@tr(s*5,7,-3)@rz(-s*20)@rx(-14),3.4,11,1.2,'skin2',t=0.1); m.group().limb(at(Hd,s*3.8,-1.5,13.5),at(Hd,s*3.6,-11.5,15.5),1.9,0.3,'ice')
    r=np.random.default_rng(3)     # criniera di ghiaccio
    for i in range(17):
        a=r.uniform(-70,70); t=r.uniform(0,1); M=N@tr(0,13-t*17,2-t*9)@rz(a)@rx(-52-r.uniform(0,20)); m.group().spike(M@tr(0,6.5,0),2.7,0.25,13+7*r.random(),'ice')
    for i in range(6): m.group().spike(G@tr(0,8.6,-6+i*7)@rx(-46),2.3,0.25,9+3*np.sin(i),'ice')
    m.mouth=at(Hd,0,-2,17); return m
def muskorr(q):
    m=Model(); sk=fur(0.26,1.8); L=q['lean']; B=tr(0,0,q['dx']*1.4); G=B@tr(0,34-q['crouch'],-10); W=G@rx(16+L*0.7)
    m.group().ell(W@tr(0,4,0),17,16,15,'skin',pat=sk); m.ell(W@tr(0,26,5)@rx(20),25,20,18+0.5*q['breath'],'skin',k=11,pat=sk); m.ell(W@tr(0,44,3),19,12,15,'skin',k=9,pat=sk)
    m.group().ell(W@tr(0,15,13),13,16,7,'belly',pat=ribs(1,6,-0.2))
    for s,a in((-1,q['legL'][0]),(1,q['legR'][0])): leg(m,at(G,s*11,-2,0),V(s*15,5,-6+a*0.5+B[2,3]),19,18,(0,0,1),(11,8.6,6.6),'skin','skin2','claw',toe=5,pat=sk)
    T=W@tr(0,40,4)       # schiena coperta di muschio e abeti
    r=np.random.default_rng(8)
    for i in range(16):
        x,y,z=r.uniform(-18,18),r.uniform(-14,13),r.uniform(-14,-4); m.group() if i==0 else None; m.ell(T@tr(x,y,z),r.uniform(6,8.6),r.uniform(5,7),r.uniform(5,8),'moss',k=3,pat=rock(3.2,0.34))
    for x,y,z,h in((-13,14,-6,17),(9,17,-8,22),(-2,18,-12,14),(18,9,-7,13),(-19,6,-8,11)):
        M=T@tr(x,y,z)@rx(-W_ang(W)); m.group().cyl(M@tr(0,1,0),1.3,4,'wood')
        for k in range(3): m.group().spike(M@tr(0,3+k*h*0.24,0),h*0.30*(1-k*0.24),0.3,h*0.42,'pine',b=0.6)
    for s,ar in((-1,q['armL']),(1,q['armR'])):
        f=ar[0]; S=at(W,s*25,37,5); up=np.clip((f-46)/80,-0.4,1); 
        if f<46: hand=V(s*31,8+max(0,34-f)*0.2,20+B[2,3]+(f-30)*0.4)
        else: hand=S+V(s*(6+10*up),-34+f*0.62,30-10*up)
        el=ik(S,hand,24,27,(s*1.0,-0.2,-0.6)); m.group().limb(S,el,10.5,8.4,'skin',pat=sk); m.limb(el,hand,9.0,10.5,'skin',k=4,pat=sk); m.group().ell(tr(*hand),9.6,8.6,9.4,'skin2')
        for t in(-1.5,-.5,.5,1.5): m.group().limb(hand+V(t*4.0,-2,5),hand+V(t*4.6,-8 if f<46 else -6,11),3.2,2.0,'skin2')
    Hd=W@tr(0,43,19)@rx(-20-L*0.4-q['head']*0.7)@ry(q['yaw'])@scale(1.12); j=q['jaw']; m.group().ell(Hd,9.6,9.4,8.6,'skin2',pat=sk); m.group().ell(Hd@tr(0,-3.4,5.4),7.4,6.4+j*0.05,5.0,'belly'); m.group().ell(Hd@tr(0,-5.4,9.4),5.0,1.0+j*0.10,2.4,'mouth')
    if q['glow']>0.05: m.group().ell(Hd@tr(0,-5.4,9.9),4.2,1+j*0.09,2.4,'fire')
    m.group().box(Hd@tr(0,3.6,7.0)@rx(10),7.6,1.7,2.4,'skin',r=1.2)
    for s in(-1,1):
        m.group().ell(Hd@tr(s*3.4,1.2,8.2),1.8,1.4,1.2,'eye'); m.group().limb(at(Hd,s*4,-6.6-j*0.06,9.5),at(Hd,s*4.8,-0.6-j*0.03,12.6),1.7,0.3,'tooth'); horn(m,Hd,(s*6,7,0),(s*13,11,0),(s*13,19,5),2.6,'wood')
    m.mouth=at(Hd,0,-5,11); return m
def W_ang(M): return np.degrees(np.arctan2(M[2,1],M[1,1]))
# ------------------------------------------------------------------ mare
def karapax(q):
    m=Model(); sk=scales(5,0.2); up=np.clip(-q['lean'],0,14); B=tr(0,0,q['dx']*1.5)@tr(0,33-q['crouch']*0.9+up*0.7+q['lift'],0)@rx(q['lean']*0.55-4)
    m.group().ell(B@tr(0,3,-2),35,15,23,'skin',pat=spots(8,0.55)); m.ell(B@tr(0,-4,3),30,11,21,'belly',k=5,pat=ribs(0,7,-0.25))
    for i in range(9): an=-80+i*20; m.group().spike(B@tr(0,4,-3)@ry(an+180)@tr(0,0,31-abs(an)*0.02)@rx(64),4.2,0.4,9,'spine')
    for x,z,s in((-14,-6,5.4),(6,-10,6.6),(18,-3,4.6),(-3,-1,4.4)): m.group().spike(B@tr(x,15.5,z)@rz(-x*0.9)@tr(0,1,0),s,s*0.55,s*1.1,'barn',b=0.5); m.group().cyl(B@tr(x,15.5,z)@rz(-x*0.9)@tr(0,s*1.15,0),s*0.40,0.6,'mouth')
    for s in(-1,1):
        for i in range(3):      # zampe
            a=(q['legL'][0] if (i%2==0)==(s<0) else q['legR'][0])*0.35; hip=at(B,s*(27-i*2),-3,4-i*11); ft=V(s*(45+i*4-(6 if i==0 else 0)),1.5,14-i*19+a+q['dx']*1.5); kn=ik(hip,ft,24,33,(s*0.5,1,0)); m.group().limb(hip,kn,5.4,4.4,'skin',pat=sk); m.group().limb(kn,ft,4.4,0.8,'skin2')
        big=s>0; ar=q['armL'] if s<0 else q['armR']; f=np.clip((ar[0]-20)/106,-0.2,1); sc=1.32 if big else 1.0       # chele
        S=at(B,s*26,0,14); H=S+V(s*(14-8*f),2+26*f+(4 if big else 0),22+10*(1-abs(f-0.5)*2)); el=ik(S,H,19,20,(s*1,0.4,0)); m.group().limb(S,el,5.4,5.6,'skin2'); m.limb(el,H,5.6,6.4,'skin2',k=2)
        X=tr(*H)@ry(-s*18)@rx(-24-50*f); op=8+q['jaw']*0.55
        m.group().ell(X@tr(0,0,8*sc),8.4*sc,9.4*sc,12*sc,'skin',pat=spots(6,0.5)); 
        for u,a in((1,op),(-1,-op*0.7)):
            Y=X@tr(0,u*3.6*sc,16*sc)@rx(-a); p=[at(Y,0,0,0),at(Y,0,u*4.4*sc,9*sc),at(Y,0,u*1.0*sc,20*sc)]; m.group(); chain(m,p,[6.0*sc,4.6*sc,0.6],'skin' if u>0 else 'skin2',k=1.5)
            for i in range(3): m.group().ell(tr(*(p[1]*(1-i*0.3)+p[2]*i*0.3+V(0,-u*4.2*sc*(1-i*0.25),0))),1.5*sc,1.5*sc,1.5*sc,'tooth')
        E0=at(B,s*7,10,17); E1=E0+V(s*4,12+q['head']*0.2,5); m.group().limb(E0,E1,2.3,1.9,'skin2'); m.group().ell(tr(*E1)@tr(0,1.8,0.6),4.4,4.4,4.4,'eye'); m.group().ell(tr(*E1)@tr(-1.8,1.6,4.6),1.4,2.8,1.0,'mouth')
    F=B@tr(0,-1,20); m.group().ell(F,9,5.6+q['jaw']*0.05,5,'mouth'); 
    if q['glow']>0.05: m.group().ell(F@tr(0,0,2),6.4,4,4.4,'fire')
    for i in range(6): x=-7.5+i*3; m.group().limb(at(F,x,4.6,3),at(F,x*0.8,-5-q['jaw']*0.08+(i%2)*2,6.4),1.7,0.5,'belly')
    m.mouth=at(F,0,0,7); return m
def squalarion(q):
    m=Model(); sk=fur(0.06,3); L=q['lean']; B=tr(0,0,q['dx']); G=B@tr(0,42-q['crouch'],-8); W=G@rx(26+L*0.8)
    m.group().ell(W@tr(0,2,0),14,14,14,'skin',pat=sk); m.ell(W@tr(0,20,1),16.5,17,14.5+0.3*q['breath'],'skin',k=10,pat=sk); m.ell(W@tr(0,38,2),13.5,13,12.5,'skin',k=9,pat=sk)
    m.group().ell(W@tr(0,8,6),11,16,11.5,'belly'); m.ell(W@tr(0,27,5),12,16,11.5,'belly',k=5)
    m.group().fin(W@tr(0,24,-10)@rx(-66)@ry(90),12,30,1.6,'skin2',t=0.12)               # pinna dorsale
    m.group(); pts=tail(m,G,q,-9,11,n=7,L=8.4,drop=14,curl=3,pat=sk); T=tr(*pts[-1])
    m.group().fin(T@tr(0,0,2)@rx(-48)@ry(90),7,27,1.2,'skin2',t=0.15); m.group().fin(T@rx(-138)@ry(90)@tr(0,0,0),4.6,13,1.2,'skin2',t=0.15)
    for s,a in((-1,q['legL'][0]),(1,q['legR'][0])): leg(m,at(G,s*10,-1,0),V(s*14,4.6,-2+a*0.6+B[2,3]),22,22,(0,0,1),(10,7.4,5.4),'skin','skin2','claw',toe=6,spread=4,pat=sk)
    N=W@tr(0,47,4)@rx(-34-L*0.6-q['head'])@ry(q['yaw']*0.8); j=q['jaw']                      # testa da squalo
    m.group().ell(N@tr(0,2,2),11.5,11,15,'skin',pat=sk); m.box(N@tr(0,5.4,19)@rx(-6),7.0,5.2,14,'skin',r=4.2,tx=0.7,k=7); m.ell(N@tr(0,6.8,32)@rx(-6),4.0,3.2,5.0,'skin',k=5)
    m.group().ell(N@tr(0,-2.4,17)@rx(j*0.4),7.6,2.6+j*0.09,11,'mouth'); 
    if q['glow']>0.05: m.group().ell(N@tr(0,-3,17),6.0,2+j*0.08,9,'fire')
    J=N@tr(0,-3,5)@rx(j); m.group().ell(J@tr(0,-3.6,11),7.6,3.6,12.5,'belly')
    for s in(-1,1):
        for i in range(7): z=9+i*2.8; x=7.0-0.012*(z-8)**2; m.group().limb(at(N,s*x,0.4,z),at(N,s*x*0.96,-3.8,z+0.7),1.3,0.25,'tooth'); m.group().limb(at(J,s*x*0.92,-1.8,z-4),at(J,s*x*0.9,1.8,z-3.6),1.2,0.25,'tooth')
        m.group().ell(N@tr(s*8.4,6.4,11)@ry(s*20),1.6,1.9,2.4,'eye'); m.group().ell(N@tr(s*9.0,6.4,11.6)@ry(s*20),0.8,1.0,1.0,'mouth')
        for i in range(4): m.group().limb(at(N,s*(11.2-i*0.2),5.5-i*0.2,3-i*3.4),at(N,s*(11.4-i*0.2),-4.5,2-i*3.4),0.75,0.75,'mouth')
        ar=q['armL'] if s<0 else q['armR']; S=W@tr(s*16,33,2); hand=at(S@rx(-ar[0]-30)@rz(s*ar[1]),0,-27,0)+V(0,0,3); el=ik(S[:3,3],hand,15,15,(s*0.6,-1,-0.6)); m.group().limb(S[:3,3],el,7,5.4,'skin'); m.limb(el,hand,5.4,4.4,'skin',k=2); m.group().fin(tr(*el)@rx(150-ar[0]*0.4)@ry(90),5,16,1.0,'skin2',t=0.1)
        for t in(-1,0,1): m.group().limb(hand+V(t*2.8,0,2),hand+V(t*4,-7,7),2.0,0.35,'claw')
    m.mouth=at(N,0,-2,26); return m
def idrakon(q):
    m=Model(); sk=scales(3.4,0.2,2); G,C=quad(m,q,30,22,(18,15,17),(19,17,16),sk,stance=16,legr=(9.5,7.4,6.0),toe=5.5,rear=0.7)
    m.group().ell(C@tr(0,-3,5),14,15,13,'belly',pat=ribs(1,5,-0.3)); tail(m,G,q,-14,12,n=9,L=8.6,drop=2,curl=1,pat=sk)
    for i in range(6): m.group().fin(G@tr(0,13.5,-10+i*8)@rx(-38)@ry(90),5,12+3*np.sin(i*0.9),1.0,'spine',t=0.2,pat=ribs(0,2.6,-0.25))
    A=q['lean']; best=None
    for i,(sx,rise,out) in enumerate(((0,66,12),(-1,50,20),(1,46,18))):
        ph=q['tail']*0.05+i*1.9; sway=6*np.sin(ph+i); reach=np.clip(A,-14,44)*(0.95 if i==0 else 0.6); P0=at(C,sx*9,7,4); P3=P0+V(sx*out*1.25+sway*0.4,rise-abs(reach)*0.42+q['head']*0.2,14+reach*0.8+(0 if i==0 else 4)); P1=P0+V(sx*out*0.9,rise*0.55,18+4*np.sin(ph)); P2=P3+V(-sx*2,-6,-22+4*np.cos(ph))
        pts=[(1-t)**3*P0+3*t*(1-t)**2*P1+3*t*t*(1-t)*P2+t**3*P3 for t in np.linspace(0,1,9)]; m.group(); chain(m,pts,lambda t:10.5-4.6*t,'skin',k=2.5,pat=sk)
        for k in range(1,8): m.group().fin(tr(*(pts[k]+V(0,2,-6.6+k*0.3)))@rx(-50-k*4)@ry(90),2.6,6.4,0.8,'spine',t=0.2)
        for k in range(1,8): m.group().ell(tr(*(pts[k]+V(0,-1.0,3.4))),4.6,3.4,4.6,'belly')
        Hd=tr(*P3)@ry(sx*16+q['yaw'])@rx(4-q['head']*0.6-A*0.2)@scale(1.02 if i==0 else 0.86); head(m,Hd,dict(q,jaw=q['jaw']*(1 if i==0 else 0.8)),W=5.2,H=3.6,L=8.0,skull=7.2,teeth=4,sk=sk,eye=(5.0,4.6,5.6))
        for s in(-1,1): m.group().fin(Hd@tr(s*6.6,3.4,-3)@rz(-s*64)@rx(-24),4.6,13,0.8,'spine',t=0.5,pat=ribs(0,2.6,-0.3))
        horn(m,Hd,(0,8,-1),(0,15,-5),(0,19,-13),2.0,'claw')
        if i==0: best=Hd
    m.mouth=at(best,0,-2,16); return m
# ------------------------------------------------------------------ sottosuolo
def talpadon(q):
    m=Model(); sk=fur(0.24,1.7); L=q['lean']; B=tr(0,0,q['dx']*1.4); G=B@tr(0,31-q['crouch']*0.8,-10); W=G@rx(30+L*0.75)
    m.group().ell(W@tr(0,2,0),19,17,17,'skin',pat=sk); m.ell(W@tr(0,24,3),22,21,18+0.5*q['breath'],'skin',k=11,pat=sk); m.ell(W@tr(0,43,3),17,13,14.5,'skin',k=9,pat=sk); m.group().ell(W@tr(0,16,11),14,20,9,'belly',pat=fur(0.14))
    r=np.random.default_rng(6)
    for i in range(11): x=r.uniform(-13,13); y=r.uniform(6,42); M=W@tr(x,y,-13)@rx(-72+r.uniform(-16,16))@rz(x*1.6+r.uniform(-14,14)); m.group().spike(M@tr(0,7,0),4.0+1.4*r.random(),1.6,11+8*r.random(),'crystal',b=0.3)
    for s,a in((-1,q['legL'][0]),(1,q['legR'][0])): leg(m,at(G,s*13,-4,0),V(s*17,5,-4+a*0.5+B[2,3]),16,16,(0,0,1),(10,8,6.4),'skin','skin2','claw',toe=6,pat=sk)
    tail(m,G,q,-14,5,n=5,L=6,drop=2,mat='skin2',pat=ribs(2,3,-0.3))
    N=W@tr(0,51,8)@rx(-26-L*0.55-q['head']*0.8)@ry(q['yaw']); j=q['jaw']; m.group().ell(N,12,11.5,13,'skin',pat=sk); m.ell(N@tr(0,-1,11),8.4,7.4,8,'skin2',k=5)
    D=N@tr(0,0,17)@rx(90); m.group().cyl(D,9.0,2.6,'steel',b=0.8); m.group().spike(D@tr(0,1.8,0)@ry(q['tail']*22+q['armL'][0]*6),8.0,0.4,30,'steel',pat=spiral(6.0,1.0)); m.group().cyl(D@tr(0,-3.4,0),9.8,1.2,'spine',b=0.5)     # trivella
    m.group().ell(N@tr(0,-9.4,9)@rx(j*0.6),6.4,2.4+j*0.10,6.4,'mouth')
    if q['glow']>0.05: m.group().ell(N@tr(0,-9.6,10.4),5.4,2.2+j*0.09,6.0,'fire')
    for s in(-1,1):
        for i in range(3): m.group().limb(at(N,s*(1.4+i*2.0),-7.0,14-i*2.6),at(N,s*(1.4+i*2.0),-11,15-i*2.6),1.1,0.3,'tooth')
        m.group().cyl(N@tr(s*8.0,5.2,6.0)@ry(s*46)@rx(82),3.9,1.2,'steel',b=0.5); m.group().ell(N@tr(s*8.7,5.4,6.8)@ry(s*46),2.8,2.8,1.4,'eye')
        ar=q['armL'] if s<0 else q['armR']; f=np.clip((ar[0]-26)/92,-0.3,1); S=at(W,s*21,36,6); hand=S+V(s*(7+5*f),-17+33*f,20+4*np.sin(f*3)); el=ik(S,hand,15,17,(s*1,-0.4,-0.5)); m.group().limb(S,el,9,7.6,'skin',pat=sk); m.limb(el,hand,7.6,8.4,'skin',k=3,pat=sk)
        X=tr(*hand)@ry(-s*16)@rx(28-78*f); m.group().box(X@tr(0,0,3),9.4,4.0,6.4,'skin2',r=2.6)            # vanghe
        for i in range(5): t=i-2; pz=[at(X,t*4.0,0,8),at(X,t*5.0,1.6,18),at(X,t*5.4,-3,28-abs(t)*2)]; m.group(); chain(m,pz,[2.9,2.4,0.4],'claw',k=1)
    m.mouth=at(N,0,-9,16); return m
def centurix(q):
    m=Model(); L=q['lean']; dx=q['dx']*1.4; A=np.clip(L,-14,44); ph=q['tail']*0.10
    low=[V(12*np.sin(i*0.75+ph*0.6),9.5,-62+i*11.0+dx) for i in range(6)]; P0=low[-1]; P3=V(3*np.sin(ph),112-abs(A)*0.75+q['head']*0.3-q['crouch'],10+A*1.15+dx); P1=P0+V(0,10,26); P2=P3+V(0,-34,-30-A*0.4)
    up=[(1-t)**3*P0+3*t*(1-t)**2*P1+3*t*t*(1-t)*P2+t**3*P3 for t in np.linspace(0,1,12)]; pts=low+up[1:]; n=len(pts)
    for i,p in enumerate(pts[:-1]):
        d=unit(pts[i+1]-p); t=i/n; r=8.4+5.6*np.sin(np.pi*min(t*1.12,1))**0.8; x=unit(np.cross(V(0,1,0) if abs(d[1])<0.95 else V(0,0,-1),d)); 
        if x[0]<0: x=-x
        y=np.cross(d,x); M=np.eye(4); M[:3,0]=x;M[:3,1]=y;M[:3,2]=d;M[:3,3]=p
        m.group().ell(M,r*1.22,r*0.98,7.6,'skin' if i%2 else 'skin2',pat=scales(5,0.12)); m.ell(M@tr(0,-r*0.42,0),r*0.98,r*0.62,6.6,'belly',k=1.0)
        m.group().spike(M@tr(0,r*0.86,-1)@rx(-34),2.6,0.3,7.4,'spine')
        for s in(-1,1):
            w=np.sin(i*1.3+ph*3+(0 if s>0 else 1.4)); hip=at(M,s*r*1.05,-r*0.3,0)
            if i<6: ft=V(hip[0]+s*17,0.8,hip[2]+4*w); kn=hip+V(s*11,8,2*w)
            else: kn=at(M,s*(r+11),-r*0.2+3*w,4); ft=at(M,s*(r+15),-r*0.8-13+4*w,9+0.12*q['armL'][0])
            m.group().limb(hip,kn,2.9,2.1,'spine'); m.limb(kn,ft,2.1,0.4,'spine',k=0.8)
    Hd=tr(*pts[-1])@rx(22-q['head']-A*0.2)@ry(q['yaw']); j=q['jaw']; m.group().ell(Hd@tr(0,1,4),12.5,9.5,11.5,'skin',pat=scales(5,0.12)); m.group().box(Hd@tr(0,4.8,7)@rx(12),9.4,2.2,6.4,'skin2',r=1.8)
    m.group().ell(Hd@tr(0,-4.4,11),6.4,3.4+j*0.06,4.4,'mouth')
    if q['glow']>0.05: m.group().ell(Hd@tr(0,-4.4,12.6),5.2,2.8+j*0.05,4.2,'fire')
    for s in(-1,1):
        for u in range(2): m.group().ell(Hd@tr(s*(6.6+u*2.6),3.2-u*2.6,11.5-u*3.4),2.5-u*0.7,2.3-u*0.6,2.0,'eye')
        p=[at(Hd,s*9,-3,8),at(Hd,s*(15+j*0.14),-6,17),at(Hd,s*(5+j*0.24),-9,27)]; m.group(); chain(m,p,[4.4,3.4,0.5],'claw',k=1.5)
        m.group(); chain(m,[at(Hd,*v) for v in bez((s*5,8,6),(s*14,30,8),(s*26,24+4*np.sin(ph*2),26),7)],lambda t:1.7*(1-t)+0.5,'spine',k=0.6)
    m.mouth=at(Hd,0,-4,16); return m
def micelion(q):
    m=Model(); L=q['lean']; B=tr(0,0,q['dx']*1.3); G=B@tr(0,33-q['crouch']*0.5,-2)@rx(L*0.45); sk=fur(0.12,2.6)
    m.group().cone(G@tr(0,-14,0),19,14,20,'skin',pat=sk); m.ell(G@tr(0,14,0),17,18,16+0.5*q['breath'],'skin',k=8,pat=sk); m.cone(G@tr(0,28,1),14,12,20,'skin',k=6,pat=sk)
    r=np.random.default_rng(2)
    for i in range(9): a=i*40+10; ft=V(20*np.sin(np.radians(a))*1.25+B[0,3],2,20*np.cos(np.radians(a))*1.25+B[2,3]-2); m.group().limb(at(G,12*np.sin(np.radians(a)),-13,12*np.cos(np.radians(a))),ft,6.4,2.6,'skin2')
    C=G@tr(0,53+0.6*q['breath'],1)@rx(L*0.25-q['head']*0.5)@rz(3*np.sin(q['tail']*0.1)); j=q['jaw']
    m.group().ell(C@tr(0,2,0),45,30,43,'spine',pat=spots(13,0.42,'cap2')); m.box(C@tr(0,-27,0),60,26,60,'spine',r=0.2,op=1)     # cappello
    m.group().ell(C@tr(0,1.4,0),42.5,4.6,40.5,'gill',pat=gills()); m.group().torus(C@tr(0,-9,0),13.5,3.2,'belly')
    for x,z,h in((-30,14,6),(26,20,7),(-10,34,6.4),(12,-26,8),(33,-6,5.4)): y=30*np.sqrt(max(0,1-(x/45)**2-(z/43)**2)); m.group().ell(C@tr(x,y+1.4,z),h,h*0.6,h,'cap2',pat=rock(2.4,0.2))
    F=G@tr(0,28,13.0)@rx(-4)@ry(q['yaw']*0.4); m.group().ell(F@tr(0,-6,1),7.6,2.2+j*0.13,4,'mouth')
    if q['glow']>0.05: m.group().ell(F@tr(0,-6,2.4),6.2,1.8+j*0.11,3.6,'fire')
    for s in(-1,1): m.group().ell(F@tr(s*5.4,4.2,1.4)@rz(s*22),3.2,2.2,1.6,'eye'); m.group().box(F@tr(s*5.6,7.4,1.6)@rz(s*20),4.4,1.2,1.8,'skin2',r=0.9)
    for i in range(5): m.group().limb(at(F,-5+i*2.5,-4.2+j*0.03,3.6),at(F,-5+i*2.5,-7.4+j*0.03,4.6),1.1,0.3,'tooth')
    for s in(-1,1):
        ar=q['armL'] if s<0 else q['armR']; f=np.clip((ar[0]-26)/92,-0.3,1); S=at(G,s*15,19,2); hand=S+V(s*(14-2*f),-18+30*f,16+10*np.sin(max(f,0)*3)); el=ik(S,hand,17,18,(s,-0.6,-0.3)); m.group().limb(S,el,6.2,5.2,'skin',pat=sk); m.limb(el,hand,5.2,7.4,'skin',k=2,pat=sk)
        X=tr(*hand)@rx(-ar[0]*0.5+40); m.group().ell(X@tr(0,5,0),8.6,5.4,8.6,'spine',pat=spots(5,0.4,'cap2'))
        for t in(-1,0,1): m.group().limb(hand+V(t*3.4,-2,3),hand+V(t*4.6,-9+6*f,9),2.6,1.2,'skin2')
    for x,z,h in((-27,-9,20),(28,-14,25),(20,16,13)): X=tr(x,0,z+B[2,3]); m.group().cone(X,2.6,2.0,h,'skin'); m.group().ell(X@tr(0,h,0),7.6*h/20+1,5*h/20+1,7.6*h/20+1,'spine',pat=spots(5,0.4,'cap2'))
    m.mouth=at(F,0,-6,5); return m
def gills():
    def f(p,n): a=np.arctan2(p[:,2],p[:,0]); return np.where(np.sin(a*46)>0.25,-0.34,0.0).astype(np.float32)
    return f
# ------------------------------------------------------------------ spazio
def cristallon(q):
    m=Model(); L=q['lean']; ph=q['tail']*0.1; B=tr(0,q['lift']+3*np.sin(ph),q['dx']*1.3); G=B@tr(0,44-q['crouch']*0.8,0)@rx(L*0.8); rk=rock(6,0.3); r=np.random.default_rng(11)
    def boulder(M,a,b,c,seed=0): 
        rr=np.random.default_rng(seed); m.group().box(M@ry(rr.uniform(-25,25))@rz(rr.uniform(-14,14)),a,b,c,'skin',r=min(a,b,c)*0.34,tx=rr.uniform(0.62,0.95),tz=rr.uniform(0.66,0.95),pat=rk)
    def crys(M,h,w=3.6,mat='crystal'): m.group().spike(M,w,w*0.82,h*0.62,mat,b=0.2); m.group().spike(M@tr(0,h*0.62,0),w*0.84,0.2,h*0.38,mat,b=0.2)
    m.group().ell(G@tr(0,22,3),9+3*q['glow'],10+3*q['glow'],9+3*q['glow'],'fire')      # nucleo
    boulder(G@tr(0,38,-1),25,12,17,1); boulder(G@tr(-15,20,-2),9,12,13,2); boulder(G@tr(15,20,-3),9,12,13,3); boulder(G@tr(0,5,-1),14,8,12,4); boulder(G@tr(0,22,-11),13,12,6,12)
    for x,y,z,h,a,b in((-18,46,-6,24,34,-20),(-7,49,-8,32,12,-16),(8,49,-7,26,-14,-22),(19,46,-5,20,-38,-14),(-24,40,-4,15,58,0),(1,46,-14,20,0,-52)): crys(G@tr(x,y,z)@rz(a)@rx(b),h,4.2)
    for s,(lg) in((-1,q['legL']),(1,q['legR'])): f=lg[0]*0.6; boulder(B@tr(s*13,27-q['crouch']*0.5,f*0.4),7,8,8,20+s); boulder(B@tr(s*15,9,f+2),9,8.4,11,30+s); crys(B@tr(s*20,13,f-3)@rz(-s*50),11,2.6)
    Hd=G@tr(0,55,9)@rx(-L*0.4-q['head'])@ry(q['yaw']); boulder(Hd,9,8,9,41); m.group().box(Hd@tr(0,0.6,8.2),6.6,1.7,2,'eye',r=0.7); j=q['jaw']; boulder(Hd@tr(0,-9-j*0.10,2),7.4,3.2,7,42)
    if q['glow']>0.05: m.group().ell(Hd@tr(0,-6-j*0.05,5),5,1.6+j*0.05,4,'fire')
    crys(Hd@tr(0,7,0)@rx(-14),15,3.2)
    for s in(-1,1): crys(Hd@tr(s*7,5,-1)@rz(-s*34),11,2.6)
    for s in(-1,1):
        ar=q['armL'] if s<0 else q['armR']; f=np.clip((ar[0]-26)/92,-0.3,1); S=at(G,s*32,36,2); hand=S+V(s*(6-6*f),-30+52*f,10+20*np.sin(np.clip(f,0,1)*2.6)); mid=(S+hand)/2+V(s*5,0,-4); boulder(tr(*S),9.4,9,9.4,50+s); boulder(tr(*mid),7,8,7,60+s); X=tr(*hand)@rx(-ar[0]*0.6); boulder(X,11,11,11,70+s)
        for t in(-1,0,1): crys(X@tr(t*6,-6,7)@rx(118),13,2.7)
    for i in range(5): a=i*72+q['tail']*3; crys(G@tr(44*np.cos(np.radians(a)),24+7*np.sin(ph+i*2),34*np.sin(np.radians(a)))@rz(20*i)@rx(30),8,2.2)
    m.mouth=at(Hd,0,-6,10); return m
def cometar(q):
    m=Model(); L=q['lean']; g=q.get('terra',0); ph=q['tail']*0.1*(1-0.7*g); w=(q['wing']*0.42+8*np.sin(ph))*(1-g)+(q['wing']*0.2+4)*g; B=tr(0,(68+q['lift']+4*np.sin(ph+1)-q['crouch']*1.6-max(L-20,0)*0.7)*(1-g)+(37-q['crouch']*0.4+max(L,0)*0.1)*g,q['dx']*1.5)@rx((L*0.5+4)*(1-g)+(L*0.42-16)*g)@ry(8)@rz(-34+2*np.sin(ph)+3*g); st=stars()      # terra = 1: tirata giù, le ali posate
    m.group().ell(B,14,9.5,26,'skin',pat=st); m.ell(B@tr(0,1,20),11,8,13,'skin',k=8,pat=st); m.group().ell(B@tr(0,-3.4,6),11,7.4,25,'belly',pat=ribs(2,5.4,-0.3))
    for s in(-1,1):       # ali da manta: lame larghe che si piegano
        sw=0.5 if s>0 else 0.15; pr=None
        for i in range(9):
            t=i/8; x=s*(8+t*56); y=np.sin(t*1.5)*w*0.9+t*t*13; z=8-t*20-16*t; ch=28*(1-t)**0.75+2.0; M=B@tr(x,y,z)@rz(s*(w*0.7*t+10*t)); 
            if i==0: m.group()
            m.ell(M,7.0,3.4*(1-t)+0.8,ch,'skin' if i<8 else 'spine',k=4.5,pat=st)
            if 0<i<8: pass
        lead=[at(B,s*(8+t*56),np.sin(t*1.5)*w*0.9+t*t*13+0.6,8-t*20-16*t+(28*(1-t)**0.75)*0.94) for t in np.linspace(0,1,9)]; m.group(); chain(m,lead,lambda t:2.4*(1-t)+0.8,'spine',k=1)
        horn(m,B,(s*7,2,30),(s*13,0,42),(s*7,-3,52+q['jaw']*0.1),3.0,'spine'); m.group().ell(B@tr(s*9.4,4.4,25)@ry(s*30),2.8,2.1,3.0,'eye')
    T=[B[:3,3]]; pts=[at(B,5*np.sin(ph+i*0.7)*i/6,0.4*i+3*np.sin(ph*1.3+i*0.6)*i/6,-22-i*8.4) for i in range(9)]; m.group(); chain(m,pts,lambda t:5.4*(1-t)+1.3,'skin',k=2,pat=st)
    X=tr(*pts[-1])
    for i in range(5): m.group().spike(X@rx(90)@rz(i*72+q['tail']*2),3.4,0.3,13,'star2'); 
    m.group().ell(X,4.6,4.6,4.6,'fire')
    for i in range(5): m.group().fin(B@tr(0,8.4,14-i*9)@rx(-52)@ry(90),3.4,10-i,0.9,'spine',t=0.1)
    j=q['jaw']; F=B@tr(0,-3,31)@rx(j*0.3); m.group().ell(F,8.0,2.0+j*0.13,6,'mouth')
    if q['glow']>0.05: m.group().ell(F@tr(0,0,1.4),6.6,1.6+j*0.11,5.4,'fire')
    for i in range(6): x=-6+i*2.4; m.group().limb(at(B,x,-1.4,35.4-abs(x)*0.5),at(B,x,-5,36.4-abs(x)*0.5),1.1,0.3,'tooth')
    m.mouth=at(B,0,-3,38); m.parti=dict(testa=at(B,0,0,30),corpo=at(B,0,3,2),braccia=at(B,-34,np.sin(0.8)*w*0.9+6,-6),gambe=pts[5]); return m
def nebulon(q):
    m=Model(); L=q['lean']; ph=q['tail']*0.1; B=tr(0,0,q['dx']*1.3); r=np.random.default_rng(5); c=q['crouch']; st=stars('star',0.03); sq=1-0.012*c+0.02*np.sin(ph); m.group()
    top=B@tr(0,66*sq-c,L*0.9)@rx(L*0.4)
    for i in range(8): t=i/7; m.ell(B@tr(3*np.sin(ph+i*0.8),10+t*50*sq-c*t*0.6,L*0.9*t*t-3),36-20*t+3*np.sin(i*1.7+ph),13,32-17*t+3*np.cos(i*2.1),'skin',k=12,pat=st)
    m.ell(top,20,17,18,'skin',k=12,pat=st)
    for i in range(9): a=i*40+12*np.sin(ph+i); R=36+6*np.sin(i*2.3+ph); m.ell(B@tr(R*np.sin(np.radians(a)),5,R*0.85*np.cos(np.radians(a))),11,6.4,11,'skin',k=8,pat=st)
    for x,y,z,s in((-9,2,15,5.6),(8,5,14.6,7.4),(0,-8,16,4.2),(-15,-9,10,3.6),(15,-10,10,4.6),(-3,12,12.4,3.8)): m.group().ell(top@tr(x,y,z),s,s,s*0.8,'eyeball'); m.group().ell(top@tr(x-0.7,y,z+s*0.62),s*0.52,s*0.52,s*0.4,'eye'); m.group().ell(top@tr(x-1.0,y,z+s*0.92),s*0.16,s*0.40,s*0.2,'mouth')
    j=q['jaw']; F=B@tr(0,40*sq-c*0.6,26+L*0.55)@rx(L*0.2); m.group().ell(F,13,3.4+j*0.22,6,'mouth')
    if q['glow']>0.05: m.group().ell(F@tr(0,0,2.4),10.5,2.8+j*0.18,5.4,'fire')
    for i in range(7): x=-10+i*3.3; m.group().limb(at(F,x,3.0+j*0.2-abs(x)*0.12,3.4),at(F,x,-1.8+j*0.13,5.4),1.9,0.5,'skin2')
    for s in(-1,1):
        ar=q['armL'] if s<0 else q['armR']; f=np.clip((ar[0]-26)/92,-0.3,1); S=at(B,s*20,38,6); P3=S+V(s*(28-10*f),-22+62*f,16+14*np.sin(np.clip(f,0,1)*3)); P3[1]=max(P3[1],14); P1=S+V(s*20,14*f+4,4); pts=bez(S,P1,P3,7); m.group(); chain(m,pts,lambda t:9.6-5.0*t,'skin',k=4,pat=st); m.ell(tr(*P3),7.4,6.4,7.4,'skin2',k=3)
        for t in(-1,0,1): m.limb(P3+V(t*3,0,3),P3+V(t*6,-7,9),3.0,1.4,'skin2',k=2)
    for i in range(7): a=i*51+20; y=22+9*np.sin(i*1.9+ph); R=29-y*0.12; m.group().ell(B@tr(R*np.sin(np.radians(a)),y,R*0.9*np.cos(np.radians(a))+L*0.1),3.4,3.4,3.4,'bubble')
    for i in range(4): a=i*90+q['tail']*3; m.group().ell(top@tr(30*np.cos(np.radians(a)),15+5*np.sin(ph*2+i),22*np.sin(np.radians(a))),3.6-i*0.4,3.6-i*0.4,3.6-i*0.4,'skin2')
    m.mouth=at(F,0,0,7); return m
# ------------------------------------------------------------------ deserto (Fortezza Itinerante)
def scorpiakon(q):
    m=Model(); L=q['lean']; ph=q['tail']*0.1; up=np.clip(-L,0,14); B=tr(0,0,q['dx']*1.6)@tr(0,25-q['crouch']*0.6+up*0.6,0)@rx(np.clip(L,-14,20)*0.5); pl=grooves([(2,-4.0),(2,4.0)],0.4)
    for i in range(5): m.group().ell(B@tr(0,2-i*0.3,14-i*10),19-abs(i-1)*2.4,10.5-abs(i-1)*0.8,8.4,'skin',pat=scales(5,0.16)); m.ell(B@tr(0,-3.6,14-i*10),15-abs(i-1)*2,7,7.6,'belly',k=1.5)
    atk=np.clip(L/30,0,1); P0=at(B,0,3,-30); P1=P0+V(0,14,-40+10*atk); P2=P0+V(0,96-26*atk+q['head']*0.4,-34+30*atk); P3=P0+V(4*np.sin(ph),84-46*atk-up,22+56*atk)
    pts=[(1-t)**3*P0+3*t*(1-t)**2*P1+3*t*t*(1-t)*P2+t**3*P3 for t in np.linspace(0,1,10)]
    for i in range(9): m.group().limb(pts[i],pts[i]*0.12+pts[i+1]*0.88,9.4-i*0.42,8.0-i*0.42,'skin' if i%2==0 else 'skin2',pat=scales(5,0.14)); m.group().limb(pts[i]*0.1+pts[i+1]*0.9,pts[i+1],4.4,4.4,'belly')
    X=tr(*pts[-1]); m.group().ell(X,8.6,8.6,9.4,'skin',pat=scales(5,0.14)); d=unit(V(0,-1.0,0.75)); m.group(); chain(m,[pts[-1]+d*5,pts[-1]+d*15+V(0,2,6),pts[-1]+d*25+V(0,-6,3)],[4.6,2.8,0.4],'fire' if q['glow']>0.05 else 'spine',k=1)
    for s in(-1,1):
        for i in range(4):
            a=(q['legL'][0] if (i%2==0)==(s<0) else q['legR'][0])*0.3; hip=at(B,s*14,0,14-i*10); ft=V(s*(39+3*abs(i-1.5)),0.8,24-i*19+a+q['dx']*1.6); kn=ik(hip,ft,22,29,(s*0.4,1,0)); m.group().limb(hip,kn,4.2,3.4,'skin2'); m.group().limb(kn,ft,3.4,0.6,'spine')
        ar=q['armL'] if s<0 else q['armR']; f=np.clip((ar[0]-20)/106,-0.2,1); S=at(B,s*15,1,20); H=S+V(s*(17-12*atk),4+28*f*(1-atk*0.6),20+14*atk); el=ik(S,H,17,17,(s*1,0.5,0)); m.group().limb(S,el,4.8,5.2,'skin2'); m.group().limb(el,H,5.6,5.6,'skin')
        X=tr(*H)@ry(-s*14)@rx(-10-46*f*(1-atk)); op=7+q['jaw']*0.5; m.group().ell(X@tr(0,0,6),6.6,7.6,9.4,'skin',pat=scales(4,0.16))
        for u,a in((1,op),(-1,-op)): Y=X@tr(0,u*3,12)@rx(-a); m.group(); chain(m,[at(Y,0,0,0),at(Y,0,u*3.6,9),at(Y,0,u*0.4,20)],[4.4,3.3,0.4],'spine' if u>0 else 'skin2',k=1)
    F=B@tr(0,1,22); m.group().ell(F,11,8,7,'skin2'); j=q['jaw']
    for s in(-1,1):
        m.group().ell(F@tr(s*4,5.4,5.4),2.3,2.0,1.8,'eye'); m.group().ell(F@tr(s*8,3.6,4.4),1.5,1.4,1.4,'eye'); m.group(); chain(m,[at(F,s*4.6,-2.4,5),at(F,s*(6+j*0.08),-4,11),at(F,s*(2+j*0.08),-7,14)],[2.6,2.2,0.4],'claw',k=1)
    m.group().ell(F@tr(0,-3,6),3.6,2+j*0.04,2,'mouth'); m.mouth=pts[-1]+d*20; return m
def dunaraptor(q):
    m=Model(); sk=stripes(9.5,0.36,'skin2',2,0.3); L=q['lean']; B=tr(0,0,q['dx']*1.7); G=B@tr(0,57-q['crouch']*1.2+q['lift'],-6)@rx(np.clip(L*0.55,-12,20)+6)
    m.group().ell(G,11,12.5,17,'skin',pat=sk); m.ell(G@tr(0,0.6,19),10.5,11.5,15+0.4*q['breath'],'skin',k=8,pat=sk); m.group().ell(G@tr(0,-4,12),8.4,9.4,22,'belly',pat=ribs(2,4.6,-0.3))
    m.group(); tail(m,G,q,-12,9.4,n=10,L=8.6,drop=-8,curl=-1,pat=sk,floor=False)
    for s,lg in((-1,q['legL'][0]),(1,q['legR'][0])):       # zampe da corsa: coscia, stinco, metatarso
        a=lg*0.85+(10 if s<0 else -6); hip=at(G,s*9.5,-1,1); ft=V(s*10,3.6,2+a+B[2,3]); an=ft+V(0,17,-9); kn=ik(hip,an,24,24,(0,0.1,1)); m.group().limb(hip,kn,11,6.2,'skin',pat=sk); m.limb(kn,an,6.0,3.4,'skin',k=2,pat=sk); m.limb(an,ft,3.4,3.0,'skin2',k=1.5)
        for t in(-1,0,1): A=ft+V(t*4,-1.4,8); m.limb(ft,A,2.8,2.0,'skin2',k=1); m.group().limb(A,A+V(t*0.6,4.6 if t==-s else -0.4,6),1.7,0.3,'claw')
    N0=at(G,0,5,28); N1=N0+V(0,28-np.clip(L,0,40)*0.72+q['head']*0.3,15+np.clip(L,-14,44)*0.42); m.group(); chain(m,bez(N0,N0+V(0,8,15),N1,5),lambda t:9.0-3.2*t,'skin',k=3,pat=sk)
    Hd=tr(*N1)@rx(6-q['head']*0.9)@ry(q['yaw'])@scale(1.12); 
    for i in range(9): a=-104+i*26; m.group().fin(Hd@tr(0,2,-4)@rz(-a)@rx(-34)@tr(0,4,0),4.4,17-abs(a)*0.04,0.9,'spine',t=0.42,pat=ribs(1,5,-0.25))         # collare
    head(m,Hd,q,W=4.6,H=3.4,L=10.0,skull=7.4,teeth=6,tooth=0.9,sk=None,eye=(5.0,4.8,5.6),taper=0.62); horn(m,Hd,(0,5.5,15),(0,10,17),(0,13,21),2.0,'claw')
    for s in(-1,1):
        ar=q['armL'] if s<0 else q['armR']; S=at(G,s*9.6,-3,28); f=np.clip((ar[0]-26)/92,-0.3,1); hand=S+V(s*4,-13+20*f,15+5*f); el=ik(S,hand,11,12,(s*0.4,-1,-0.5)); m.group().limb(S,el,4.6,3.4,'skin'); m.limb(el,hand,3.4,2.8,'skin',k=1.5); m.group().fin(tr(*hand)@rx(118-60*f)@ry(90),3.4,25,0.9,'claw',t=0.08); m.group().ell(tr(*hand),3.6,3.6,3.6,'skin2')
    m.mouth=at(Hd,0,-2,20); return m
def kaktoro(q):
    m=Model(); L=q['lean']; B=tr(0,0,q['dx']*1.3); G=B@tr(0,25-q['crouch']*0.4,-2)@rx(L*0.5)
    def ribbed(n): 
        def f(p,nn): a=np.arctan2(p[:,2],p[:,0]); s=np.sin(a*n); return np.where(s<-0.55,-0.34,np.where(s>0.86,0.12,0)).astype(np.float32)
        return f
    def body(P,Q,r1,r2,mat='skin',n=9): m.limb(P,Q,r1,r2,mat,k=5,pat=ribbed(n))
    m.group(); body(at(G,0,-3,0),at(G,0,26,0),21,23); body(at(G,0,26,0),at(G,0,58,1),23,19); m.ell(G@tr(0,66,1),18.6,17,18,'skin',k=6,pat=ribbed(9))
    r=np.random.default_rng(9)
    for i in range(44):
        a=r.uniform(-180,180); y=r.uniform(2,76); R=(22 if y<58 else 22*np.sqrt(max(0.05,1-((y-58)/26)**2))); M=G@tr(0,y,0)@ry(a)@tr(0,0,R-1.4)@rx(78 if y<62 else 40); m.group().spike(M@tr(0,2.4,0),0.85,0.15,6.4,'tooth',b=0.1)
    for s,(lg) in((-1,q['legL']),(1,q['legR'])): f=lg[0]*0.7; m.group().limb(at(G,s*11,-4,0),V(s*15,8,f+B[2,3]),11.5,10.5,'skin',pat=ribbed(7)); m.group().ell(tr(s*15.5,5,f+4+B[2,3]),11,5.4,13,'skin2')
    for s in(-1,1):
        ar=q['armL'] if s<0 else q['armR']; f=np.clip((ar[0]-26)/92,-0.3,1); S=at(G,s*20,38,1); E=S+V(s*17,-4+4*f,4+10*np.clip(L/30,0,1)); H=E+V(s*(1-9*np.clip(L/30,0,1)),26+7*f-30*np.clip(L/30,0,1),4+26*np.clip(L/30,0,1)); m.group(); chain(m,bez(S,E+V(s*2,-3,0),(E+H)/2,4)+[H],[10.4,10.8,11.4,11.4,11.0,9.6],'skin',k=3,pat=ribbed(7))
        for i in range(9): a=i*40; m.group().spike(tr(*(E*0.4+H*0.6))@ry(a)@tr(0,(i%3-1)*7,9.6)@rx(80)@tr(0,2.4,0),0.85,0.15,6,'tooth',b=0.1)
        FL=tr(*H)@tr(0,8.6,0); [m.group().ell(FL@ry(k*72)@tr(0,0.8,4.0)@rx(-20),2.6,1.2,4.0,'spine') for k in range(5)]; m.group().ell(FL@tr(0,1.4,0),2.2,2.0,2.2,'eye')
    F=G@tr(0,52,20.4)@ry(q['yaw']*0.4); j=q['jaw']
    m.group().box(F@tr(0,-9,-1),9.4,2.6+j*0.16,3.6,'mouth',r=1.4)
    if q['glow']>0.05: m.group().box(F@tr(0,-9,0.6),8.0,2.0+j*0.14,3.2,'fire',r=1.2)
    for i in range(5): m.group().spike(F@tr(-7+i*3.5,-6.6+j*0.13,2)@rx(180)@tr(0,1.6,0),1.6,0.2,5,'tooth'); m.group().spike(F@tr(-5.4+i*2.8,-11.4-j*0.13,2)@tr(0,1.2,0),1.4,0.2,4,'tooth')
    for s in(-1,1): m.group().ell(F@tr(s*7.4,4,-0.4),4.6,3.6,2.4,'mouth'); m.group().ell(F@tr(s*7.0,3.6,1.6),2.4,2.2,1.4,'eye'); m.group().box(F@tr(s*7.6,8.4,0.4)@rz(s*22),6,1.6,2.6,'skin2',r=1.2)
    FL=G@tr(3,82,0)@rx(-14); [m.group().ell(FL@ry(k*45)@tr(0,1.6,9)@rx(-28),4.4,1.6,8.4,'spine' if k%2 else 'petal') for k in range(8)]; m.group().ell(FL@tr(0,3,0),5.4,4.4,5.4,'eye',pat=rock(1.8,0.2))
    m.mouth=at(F,0,-9,6); return m
# ------------------------------------------------------------------ le nemesi delle Tesi
def divoratori(q):       # Nucleare: una bocca enorme su due zampe, gonfia di scorie
    m=Model(); L=q['lean']; ph=q['tail']*0.1; B=tr(0,0,q['dx']*1.4); j=q['jaw']; G=B@tr(0,57-q['crouch']*1.1+q['lift'],-2)@rx(L*0.7-3-q['head']*0.3); br=1+0.02*q['breath']+0.05*q['glow']; op=16+j*0.62; sk=scales(5.4,0.2,5)
    m.group().ell(G,35*br,33*br,31*br,'skin',pat=spots(10,0.5)); m.box(G@tr(0,-3,26)@rx(0),30,3.6+op*0.33,24,'skin',r=3.0,op=1,k=3)
    m.group().ell(G@tr(0,-3,2),27.5,4.4+op*0.42,25,'mouth'); 
    if q['glow']>0.05: m.group().ell(G@tr(0,-3,13),19*q['glow']+4,(4+op*0.30)*q['glow']+2,17,'fire')
    else: m.group(); chain(m,[at(G,0,-9-op*0.1,4),at(G,3*np.sin(ph),-8-op*0.12,18),at(G,6*np.sin(ph),-13-op*0.2,34),at(G,7*np.sin(ph),-24-op*0.2,40)],[8,7.4,6,3.4],'tongue',k=2,pat=grooves([(0,0)],0.6))
    for i in range(11):
        a=(i-5)*15.5; x=31*np.sin(np.radians(a)); z=28.4*np.cos(np.radians(a)); up=-3+3.2+op*0.33; 
        m.group().limb(at(G,x,up+1.4,z),at(G,x*0.97,up-8.4-(3.6 if i%3==1 else 0),z+1.6),3.0,0.4,'tooth'); m.group().limb(at(G,x*0.96,-6.6-op*0.33,z),at(G,x*0.93,1.6-op*0.33+(3 if i%3==0 else 0),z+1.4),2.8,0.4,'tooth')
    for x,y,s in((-11,24,6.4),(9,26,7.6),(-1,31,4.6),(22,18,4.4),(-23,17,4.0)): z=np.sqrt(max(0,1-(x/35)**2-(y/33)**2))*31; X=G@tr(x,y,z-1); m.group().ell(X,s,s,s,'eyeball'); m.group().ell(X@tr(-1,-0.6,s*0.66),s*0.56,s*0.56,s*0.44,'eye'); m.group().ell(X@tr(-1.4,-0.6,s*0.98),s*0.18,s*0.42,s*0.22,'mouth')
    r=np.random.default_rng(7)
    for i in range(8): a=r.uniform(100,260); y=r.uniform(-12,26); R=np.sqrt(max(0,1-(y/33)**2)); X=G@tr(35*R*np.sin(np.radians(a)),y,31*R*np.cos(np.radians(a))); m.group().ell(X,5+3*r.random(),5+3*r.random(),5,'pustule')
    for s in(-1,1):       # bidoni di scorie piantati nella schiena
        X=G@tr(s*17,24,-16)@rz(-s*26)@rx(-34); m.group().cyl(X@tr(0,7,0),6.4,9,'drum',b=0.8,pat=grooves([(1,-3.4),(1,3.4)],0.6)); m.group().cyl(X@tr(0,7,0),6.6,1.6,'mouth',b=0.2); m.group().cyl(X@tr(0,16.4,0),4.4,0.8,'fire',b=0.3)
    for s,lg in((-1,q['legL'][0]),(1,q['legR'][0])): leg(m,at(G,s*19,-23,-2),V(s*20,5.4,lg*0.6+B[2,3]),17,18,(0,0,1),(12.5,9.4,8.0),'skin','skin2','claw',toe=7.5,spread=6,pat=sk)
    for s in(-1,1): ar=q['armL'] if s<0 else q['armR']; f=np.clip((ar[0]-26)/92,-0.3,1); S=at(G,s*33,-4,8); H=S+V(s*(9-3*f),-7+24*f,14); m.group().limb(S,(S+H)/2+V(s*4,-3,0),4.6,3.6,'skin2'); m.limb((S+H)/2+V(s*4,-3,0),H,3.6,3.0,'skin2',k=1.5); [m.group().limb(H+V(t*2,0,1),H+V(t*3.4,-3,7),1.6,0.3,'claw') for t in(-1,0,1)]
    m.mouth=at(G,0,-3,32); return m
def spettri(q):          # Psicotronica: un cervello che galleggia, con maschera e tentacoli
    m=Model(); L=q['lean']; ph=q['tail']*0.1; B=tr(0,92+q['lift']+4*np.sin(ph)-q['crouch']*1.2-max(L,0)*0.35,q['dx']*1.4)@rx(L*0.6); br=1+0.02*q['breath']+0.04*q['glow']; j=q['jaw']
    m.group()
    for s in(-1,1): m.ell(B@tr(s*10.5,10,-3),20*br,21*br,28*br,'skin',k=2.0,pat=folds())
    m.group().ell(B@tr(0,-7,-16),16,11,13,'skin2',pat=ribs(1,2.6,-0.35)); m.group().torus(B@tr(0,-3,0),22,2.8,'spine')
    F=B@tr(0,-11,15)@rx(-L*0.35-q['head']*0.6)@ry(q['yaw']*0.7); m.group().ell(F,15,20,9.5,'mask'); m.box(F@tr(0,0,-12),20,24,9,'mask',r=0.2,op=1)     # maschera
    for s in(-1,1): m.group().ell(F@tr(s*6.0,3.4,7.0)@rz(s*20),4.6,2.4,2.2,'mouth'); m.group().ell(F@tr(s*5.8,3.2,8.6)@rz(s*20),2.1,1.6,1.2,'eye'); m.group().limb(at(F,s*3,11,7.4),at(F,s*10,14,4.4),1.1,0.5,'spine'); m.group().limb(at(F,s*8.6,-1,6.8),at(F,s*7.4,-9,6.2),0.9,0.3,'spine')
    m.group().ell(F@tr(0,12.4,6.8),2.4,3.4,2.0,'eye'); m.group().ell(F@tr(0,-10,6.6),4.2,1.4+j*0.10,2.4,'mouth')
    if q['glow']>0.05: m.group().ell(F@tr(0,-10,7.6),3.6,1.2+j*0.09,2.2,'fire')
    for i in range(11):       # tentacoli: due braccia lunghe, gli altri pendono
        a=i*360/11+16; x,z=17*np.sin(np.radians(a)),13*np.cos(np.radians(a))-3; S=at(B,x,-12,z); arm=i in(1,9); ar=q['armL'] if x<0 else q['armR']; f=np.clip((ar[0]-26)/92,-0.3,1)
        if arm: E=S+V(np.sign(x)*(20-6*f),-30+60*f,26+10*np.sin(f*2)); P1=S+V(np.sign(x)*18,-26+18*f,8)
        else: E=S+V(x*0.55+7*np.sin(ph+i),-58+10*np.sin(i*2.1)+max(L,0)*0.3,z*0.5-L*0.5+6*np.cos(ph+i*1.7)); P1=S+V(x*0.8,-26,-4+5*np.sin(ph+i))
        pts=bez(S,P1,E,8); m.group(); chain(m,pts,lambda t:(5.0 if arm else 4.2)*(1-t)+1.0,'skin2' if i%2 else 'spine',k=1.5)
        if arm: m.group().ell(tr(*E),4.4,4.4,4.4,'fire' if q['glow']>0.05 else 'mask')
    m.mouth=at(F,0,-10,10); return m
def sciame(q):           # Xeno-Biologia: la regina, sospesa sulle ali
    m=Model(); L=q['lean']; ph=q['tail']*0.1; w=q['wing']+9*np.sin(ph*3); B=tr(0,78+q['lift']+3*np.sin(ph)-q['crouch']*1.2-max(L,0)*0.4,q['dx']*1.5)@rx(-28+L*0.9); j=q['jaw']; bd=lambda p,n:(np.zeros(len(p),np.float32),[('skin2',((p[:,1]+0.25*np.abs(p[:,0]))%10.0)<4.4)])
    m.group().ell(B,14,14.5,15,'skin',pat=fur(0.3,1.5)); 
    A=[at(B,0,-8,-10)]; d=rx(-28+L*0.9)
    pts=bez(at(B,0,-9,-11),at(B,0,-26,-26),at(B,0,-62+min(max(L,0),30)*0.5,-10+max(L,0)*1.1),6); r=[7,14.5,17.5,16.5,13,8,3.4]        # addome a strisce
    m.group()
    for i in range(6): m.limb(pts[i],pts[i+1],r[i],r[i+1],'skin' if i%2==0 else 'skin2',k=1.6)
    u=unit(pts[-1]-pts[-2]); m.group().limb(pts[-1],pts[-1]+u*20,3.0,0.3,'fire' if q['glow']>0.05 else 'claw')
    Hd=B@tr(0,14,12)@rx(22-L*0.6-q['head'])@ry(q['yaw']); m.group().ell(Hd,10.5,9.4,9.4,'skin2'); m.group().ell(Hd@tr(0,-3,6),6,5,4.6,'skin'); m.group().ell(Hd@tr(0,-6,8.4),3.6,1.6+j*0.06,2.4,'mouth')
    for s in(-1,1):
        m.group().ell(Hd@tr(s*8.0,2.4,3.6)@rz(-s*18)@ry(s*20),4.6,7.6,6.4,'compound',pat=scales(1.7,0.34)); m.group(); chain(m,[at(Hd,s*4,-6,7),at(Hd,s*(8+j*0.1),-9,13),at(Hd,s*(2+j*0.14),-13,17)],[2.8,2.3,0.4],'spine',k=1)
        m.group(); chain(m,[at(Hd,*v) for v in bez((s*3,8,4),(s*8,24,6),(s*20,24,18),6)],lambda t:1.7*(1-t)+0.6,'skin2',k=0.6)
        for u,(ln,an,wd) in enumerate(((66,52,11.5),(50,86,9.0))): m.group().ell(B@tr(s*6,9,-8)@ry(s*(46 if s>0 else -26))@rz(-s*(an-w))@tr(0,ln/2,0),wd,ln/2,0.8,'wing',pat=veins(wd))
        for i in range(3):
            ar=q['armL'] if s<0 else q['armR']; f=np.clip((ar[0]-26)/92,-0.3,1)*(1 if i==0 else 0.35); S=at(B,s*10,2-i*5,6-i*4); H=S+V(s*(16+i*3),-24-i*7+44*f,20-i*13+4*np.sin(ph+i)); kn=ik(S,H,18,24,(s*0.7,1,0.2)); m.group().limb(S,kn,3.4,2.5,'skin2'); m.group().limb(kn,H,2.5,0.5,'spine')
    C=B@tr(0,13,-2); [m.group().spike(Hd@tr(x,8.4,-2)@rz(-x*5)@rx(-12),1.8,0.3,7+4*(x==0),'crown') for x in(-6,-3,0,3,6)]
    m.mouth=at(Hd,0,-6,12); return m
def veins(wd):
    def f(p,n): return np.where((np.abs(p[:,0])<0.6)|(((p[:,1]+np.abs(p[:,0])*1.4)%11)<1.5)|(np.abs(p[:,0])>wd-1.8),-0.34,0).astype(np.float32)
    return f
def vampiri(q):          # Fotonica: il pipistrello d'ombra, tutto ali
    m=Model(); L=q['lean']; ph=q['tail']*0.1; w=q['wing']*0.9+7*np.sin(ph); sk=fur(0.26); B=tr(0,62+q['lift']+3*np.sin(ph)-q['crouch']-max(L,0)*0.3,q['dx']*1.5)@rx(L*0.8)
    m.group().ell(B,14,19,12.5,'skin',pat=sk); m.ell(B@tr(0,14,1),16.5,12.5,13,'skin',k=8,pat=sk); m.group(); [m.ell(B@tr(x,19-abs(x)*0.25,6),6,8,7,'mane',k=2,pat=fur(0.4,1.2)) for x in(-12,-6,0,6,12)]; m.group().ell(B@tr(0,-3,7),8.4,13,6.4,'belly',pat=ribs(1,4.4,-0.3))
    for s in(-1,1):
        R0=B@tr(s*12,16,-5)@ry(s*(30 if s>0 else -4)); f=np.clip(w/30,-1.2,1.2); el=(s*22,24+12*f,-3); fing=[(s*66,40+30*f,-8),(s*76,4+26*f,-9),(s*60,-28+16*f,-8),(s*37,-42+8*f,-6),(s*10,-34,-3)]
        membrane(m,R0,s,(0,0,0),el,fing,arm=4.0,sag=0.27,thick=1.7,dens=2.4); m.group().limb(at(R0,*el),at(R0,s*20,35+12*f,5),2.4,0.3,'claw')
        lg=q['legL'] if s<0 else q['legR']; S=at(B,s*6.4,-15,2); K=S+V(s*3,-11,6+lg[0]*0.2+max(L,0)*0.5); H=K+V(0,-12,2+max(L,0)*0.6); m.group().limb(S,K,5.4,3.6,'skin',pat=sk); m.limb(K,H,3.4,2.6,'skin2',k=1.5); [m.group().limb(H+V(t*1.8,0,1),H+V(t*3.6,-8,5),1.8,0.3,'claw') for t in(-1,0,1)]
    Hd=B@tr(0,30,9)@rx(-L*0.55-q['head']*0.8)@ry(q['yaw'])@scale(1.22); j=q['jaw']; m.group().ell(Hd,9.4,8.8,8.8,'skin',pat=sk); m.group().ell(Hd@tr(0,-1.8,7.4),5.2,4.2,4.0,'skin2'); m.group().fin(Hd@tr(0,-1,10.4)@rx(-24),2.4,6.4,0.9,'skin2',t=0.1); m.group().ell(Hd@tr(0,-6-j*0.03,6.4),4.8,1.4+j*0.10,4,'mouth')
    if q['glow']>0.05: m.group().ell(Hd@tr(0,-6-j*0.03,7.4),4.0,1.2+j*0.09,3.8,'fire')
    m.group().ell(Hd@tr(0,-7.4-j*0.13,5)@rx(j*0.5),4.8,1.8,4.8,'skin2')
    for s in(-1,1): m.group().ell(Hd@tr(s*4.8,2.4,7.0)@rz(s*-22),2.8,1.7,1.8,'eye'); m.group().limb(at(Hd,s*2.6,-4.6,9.4),at(Hd,s*2.5,-10.4,10.2),1.4,0.25,'tooth'); m.group().fin(Hd@tr(s*6.4,5,-2)@rz(-s*20)@rx(-8),6.2,23,1.2,'skin',t=0.10); m.group().fin(Hd@tr(s*6.4,6,-0.4)@rz(-s*20)@rx(-8),3.9,17,0.9,'belly',t=0.10)
    m.mouth=at(Hd,0,-6,11); return m
def viaggiatori(q):      # Quantistica: l'occhio che attraversa il tempo, dentro i suoi anelli
    m=Model(); L=q['lean']; ph=q['tail']*0.1; B=tr(0,72+q['lift']+4*np.sin(ph)-q['crouch']-max(L,0)*0.2,q['dx']*1.4)@rx(L*0.35); g=q['glow']; j=q['jaw']
    Y=B@ry(q['yaw']*1.2)@rx(-q['head']*0.7); m.group().ell(B,24,24,24,'skin',pat=stars('belly',0.05,2.6)); m.group().ell(Y@tr(0,0,8),19.5,19.5,18.5,'eyeball',pat=eyeveins()); 
    m.group().ell(Y@tr(0,0,20.0),11.5,11.5,7.6,'iris',pat=irisrays()); m.group().ell(Y@tr(0,0,25.6),2.6+g*2.2,8.4+g,2.8,'fire' if g>0.05 else 'mouth')
    lid=np.clip(34+j*0.55-(18 if j<6 else 0),12,60)          # palpebre d'oro
    for u in(1,-1): m.group().ell(B,26,26,26,'belly',pat=grooves([(0,0),(1,16*u)],0.5)); m.box(Y@rx(-u*lid)@tr(0,-u*40,0),60,40,60,'belly',r=0.2,op=1)
    for i,(R,r,tx,tz,sp) in enumerate(((39,2.1,64,12,1.0),(50,1.8,-22,30,-0.7),(33,1.5,12,-62,1.4))):        # anelli
        X=B@rz(tz+q['tail']*sp*0.8+L*0.6)@rx(tx+q['tail']*sp); m.group().torus(X,R,r,'belly')
        for k in range(12 if i==0 else 6): a=k*(30 if i==0 else 60)+q['tail']*3*sp; m.group().box(X@ry(a)@tr(0,0,R),1.3,3.2 if k%3==0 else 1.8,2.6,'spine',r=0.5)
    for s in(-1,1):       # mani staccate dal corpo
        ar=q['armL'] if s<0 else q['armR']; f=np.clip((ar[0]-26)/92,-0.3,1); H=at(B,s*(46-10*f),-30+56*f,30+10*np.sin(np.clip(f,0,1)*3)); X=tr(*H)@ry(-s*20)@rx(20-60*f); X=X@scale(1.45); m.group().ell(X,6.4,7.4,4.2,'skin2',pat=stars('belly',0.04)); m.group().cyl(X@tr(0,-7.4,0),6.0,1.4,'belly',b=0.5)
        for t in range(4): m.group(); chain(m,[at(X,(t-1.5)*3.4,5,0),at(X,(t-1.5)*4.6,13,2),at(X,(t-1.5)*4.6,18,7)],[2.8,2.4,0.7],'skin2',k=0.8)
        m.group(); chain(m,[at(X,-s*6,-1,1),at(X,-s*11,4,4),at(X,-s*11,9,8)],[2.8,2.4,0.7],'skin2',k=0.8)
    for i in range(6): a=i*60+20+q['tail']*2; R=60+5*np.sin(ph+i*2); X=B@tr(R*np.cos(np.radians(a)),R*0.82*np.sin(np.radians(a)),-12)@rz(a+20*i)@ry(30*i); m.group().box(X,3.6,6.4,1.0,'crystal',r=0.3,tx=0.4)       # schegge di tempo
    m.group().spike(B@tr(0,-38,0)@rx(180)@tr(0,8,0),5.4,0.4,22,'belly',pat=grooves([(1,-4),(1,0),(1,4)],0.5)); m.group().spike(B@tr(0,34,0)@tr(0,6,0),4.4,0.4,15,'belly')
    m.mouth=at(Y,0,0,30); return m
def eyeveins():
    def f(p,n): a=np.arctan2(p[:,1],p[:,0]); r=np.hypot(p[:,0],p[:,1]); q=(np.abs(np.sin(a*4.5+0.5*np.sin(r*0.7)))<0.10)&(r>11.5); return np.zeros(len(p),np.float32),[('vein',q)]
    return f
def irisrays():
    def f(p,n): a=np.arctan2(p[:,1],p[:,0]); r=np.hypot(p[:,0],p[:,1]); return (0.2*np.sign(np.sin(a*17))*(r<9)-0.4*(r>9.6)).astype(np.float32)
    return f
def ferrofagi(q):        # Magnetica: un golem di rottami con una calamita per testa
    m=Model(); L=q['lean']; B=tr(0,0,q['dx']*1.3); G=B@tr(0,36-q['crouch'],-4); W=G@rx(8+L*0.7); j=q['jaw']; pn=grooves([(1,-6),(1,5),(0,0)],0.4); r=np.random.default_rng(13)
    for s,lg in((-1,q['legL'][0]),(1,q['legR'][0])):
        ft=V(s*17,6,lg*0.6+B[2,3]); hip=at(G,s*12,-2,0); kn=ik(hip,ft,16,17,(0,0,1)); m.group().limb(hip,kn,5,5,'steel'); m.group().box(tr(*((hip+kn)/2)),8.4,7,8.4,'skin',r=1.4,tx=1.1,pat=pn); m.group().cyl(tr(*kn)@rz(90),5.4,8,'steel',b=1); m.group().box(tr(*((kn+ft)/2))@tr(0,-2,0),10,9.4,10,'skin2',r=1.4,tx=0.8,pat=pn); m.group().box(tr(*ft)@tr(0,-2,4),12,4.2,15,'steel',r=1.2,tz=0.8)
    m.group().box(G@tr(0,1,0),15,7,12,'steel',r=2); m.group().cyl(W@tr(0,10,0),9,8,'steel',b=1,pat=ribs(1,3,-0.5))
    T=W@tr(0,34,2); m.group().box(T,28,19,19,'skin',r=2.4,tx=1.12,tz=1.05,pat=grooves([(1,8),(0,-16),(0,16)],0.5)); m.box(T@tr(0,-5,18),17,7.6+j*0.05,8,'skin',r=1.4,op=1)
    m.group().box(T@tr(0,-5,8),16,7+j*0.05,6,'mouth',r=1)          # tritarottami
    if q['glow']>0.05: m.group().box(T@tr(0,-5,12),14,6+j*0.05,3.4,'fire',r=1)
    for u in(-1,1):
        X=T@tr(0,-5+u*(6.4+j*0.05),17)@rz(90); m.group().cyl(X,3.6,16,'steel',b=0.4)
        for i in range(8): m.group().spike(X@tr(0,-14+i*4,0)@ry(i*50+q['tail']*9)@rx(90)@tr(0,3.4,0),1.9,0.3,4.6,'tooth')
    for s in(-1,1): m.group().cyl(T@tr(s*20,19,-8)@rx(-6),4.0,9,'steel',b=0.8); m.group().cyl(T@tr(s*20,29,-9)@rx(-6),4.6,1.4,'mouth',b=0.3)            # ciminiere
    Hd=T@tr(0,28,5)@rx(-L*0.4-q['head']*0.8)@ry(q['yaw']); m.group().cyl(Hd@tr(0,-8,0),6,5,'steel',b=0.8); m.group().box(Hd,10.5,6.4,9,'skin2',r=1.8,pat=grooves([(1,-2.6)],0.4)); m.group().box(Hd@tr(0,1,8.4),8,2.0,1.6,'mouth',r=0.6)
    for s in(-1,1):
        m.group().ell(Hd@tr(s*4.2,1,9.4),2.6,1.7,1.4,'eye'); P=[at(Hd,s*6,5,0),at(Hd,s*21,8,0),at(Hd,s*20,24,2)]; m.group(); chain(m,bez(P[0],P[1],P[2],5),[5.4]*6,'spine',k=2); u=unit(V(*(P[2]-P[1]))); X=np.eye(4); X[:3,3]=P[2]; m.group().limb(P[2],P[2]+u*9,5.8,5.8,'steel')       # calamita
    for s in(-1,1):
        ar=q['armL'] if s<0 else q['armR']; f=np.clip((ar[0]-26)/92,-0.3,1); S=at(T,s*34,9,0); hand=S+V(s*(7-6*f),-36+66*f,12+22*np.sin(np.clip(f,0,1)*2.6)); hand[1]=max(hand[1],22); el=ik(S,hand,23,23,(s*1,-0.2,-0.6)); m.group().ell(tr(*S),12,11,12,'skin2',pat=grooves([(1,-2)],0.5)); m.group().limb(S,el,5.4,5.4,'steel'); m.group().ell(tr(*el),6.4,6.4,6.4,'skin2'); d=unit(hand-el); m.group().limb(el+d*4,hand,9.4,10.4,'skin',pat=pn)
        X=tr(*(hand+d*5)); side=unit(np.cross(d,V(0,0.2,1))); m.group().ell(tr(*hand),10.4,10.4,10.4,'steel')
        for t in(-1,1): a=hand+side*t*8+d*4; m.group().limb(a,a+d*7+side*t*2,4.6,4.6,'spine'); m.group().limb(a+d*9+side*t*2,a+d*14+side*t*1.4,4.8,4.8,'steel')
    for i in range(14): x,y=r.uniform(-24,24),r.uniform(-14,16); X=T@tr(x,y,-19)@rx(-80+r.uniform(-30,30))@rz(r.uniform(-40,40)); (m.group().box(X@tr(0,4,0),r.uniform(1.6,4),r.uniform(4,8),1.2,'skin2' if i%2 else 'steel',r=0.4) if i%3 else m.group().cyl(X@tr(0,4,0),2.0,6,'steel',b=0.4))
    m.mouth=at(T,0,-5,20); return m
# ------------------------------------------------------------------ l'assalto finale
def imperatore(q):
    kaiju.SHAPE['imperatore']=dict(bulk=1.12,arm=1.12,horns='horns',spines='spikes',wings=1,neck=1.05); q=dict(q); q['wing']=q['wing']+12; m=kaiju.build('imperatore',q); Hd=m.headM
    for x,h in((-9.5,13),(-5,18),(0,24),(5,18),(9.5,13)): m.group().spike(Hd@tr(x*0.8,8+4-abs(x)*0.3,-1)@rz(-x*3.4)@rx(-14)@tr(0,h*0.4-3,0),2.5,0.3,h,'belly')
    X=m.chestM@tr(0,-9,14.6); m.group().torus(X@rx(82),7.4,2.0,'spine'); m.group().ell(X,6.4+q['glow'],6.4+q['glow'],4,'fire')
    for s in(-1,1): m.group().ell(m.chestM@tr(s*19,2,0)@rz(-s*24),11,7,11,'plate',pat=grooves([(1,-1)],0.5)); m.group().spike(m.chestM@tr(s*22,6,0)@rz(-s*38)@tr(0,7,0),3.6,0.4,15,'belly')
    return m
MODELS=dict(rocciodonte=rocciodonte,gelartiglio=gelartiglio,muskorr=muskorr,karapax=karapax,squalarion=squalarion,idrakon=idrakon,talpadon=talpadon,centurix=centurix,micelion=micelion,cristallon=cristallon,cometar=cometar,nebulon=nebulon,scorpiakon=scorpiakon,dunaraptor=dunaraptor,kaktoro=kaktoro,
 divoratori=divoratori,spettri=spettri,sciame=sciame,vampiri=vampiri,viaggiatori=viaggiatori,ferrofagi=ferrofagi,imperatore=imperatore)
VIEW=dict(rocciodonte=-60,gelartiglio=-64,dunaraptor=-66,idrakon=-56,centurix=-58,cometar=-50,karapax=-30,scorpiakon=-58,vampiri=-36,viaggiatori=-34,spettri=-40,sciame=-56,micelion=-38,nebulon=-34,cristallon=-42,kaktoro=-34,divoratori=-40,ferrofagi=-42,muskorr=-46)
# grandezza nella scena, e di quanto spostare i piedi (in pixel) perché il corpo stia in mezzo
ZOOM=dict(rocciodonte=1.50,gelartiglio=1.42,muskorr=1.24,karapax=1.36,squalarion=1.26,idrakon=1.20,talpadon=1.42,centurix=1.16,micelion=1.18,cristallon=1.14,cometar=1.52,nebulon=1.30,scorpiakon=1.24,dunaraptor=1.22,kaktoro=1.22,divoratori=1.30,spettri=1.18,sciame=1.16,vampiri=1.20,viaggiatori=1.16,ferrofagi=1.18,imperatore=1.24)
SHIFT=dict(rocciodonte=-6,gelartiglio=-10,scorpiakon=6,dunaraptor=-16,idrakon=-22,centurix=-26,squalarion=-12,cometar=-14)
# ------------------------------------------------------------------ i colori
CRY=lambda *c: gem(*c)
PAL=dict(
 rocciodonte=pal(('#17181f','#2c3038','#474d58','#69717c','#939ca4','#c6ccca'),('#121319','#22252d','#383d47','#545b66','#78808a','#a6acae'),('#2c2824','#4c443a','#766a56','#a29478','#ccbe9c','#ece2c6'),('#2a2018','#524030','#86684a','#b8946a','#dcbf94','#f6e6c8'),eye='#ff7a2a',plate=('#1c1c26','#363844','#565c68','#7e858e','#aab0b2','#dcdeda'),snow=SNOW),
 gelartiglio=pal(('#1a2440','#30456e','#51719c','#82a6c4','#bcd6e4','#f2fafc'),('#141c34','#263858','#405c84','#6688ac','#96b4cc','#cce0ea'),('#3a4666','#667898','#98acc4','#c6d6e2','#e8f2f4','#ffffff'),('#1a3a6e','#2c62a8','#4c96d4','#84c6ee','#c4ecfa','#ffffff'),eye='#ff4a3a',fire=ICEFIRE,ice=CRY('#1a4a86','#2c7cc0','#58b0e4','#98daf6','#d6f6fe','#ffffff')),
 muskorr=pal(('#1a1420','#322a3a','#524658','#786a78','#a4949c','#d2c6c4'),('#120e18','#241e2c','#3c3444','#5a4e5e','#7e707c','#a89a9e'),('#382c34','#64525a','#94807e','#bea89c','#dccab8','#f2e6d4'),('#122a1c','#1e4a2a','#34702e','#5e9a38','#94c44e','#d0ea84'),eye='#ffb02a',moss=('#10261a','#1c4426','#306a2c','#589434','#90c048','#cce67c'),wood=('#1e120e','#3c241a','#624028','#8c6240','#b88c60','#dcb88c'),pine=('#0a1e1c','#12382e','#1e5a40','#348252','#62ac68','#a4d48c')),
 karapax=pal(('#360a14','#6a141c','#a82a20','#e0502a','#fa8a4a','#ffc88c'),('#260812','#4c101c','#7e1e22','#b03c28','#d8683a','#f4a066'),('#4a3030','#80584c','#b48a6c','#dcb890','#f2dcb4','#fff4da'),('#2c1a2c','#5a3650','#926074','#c49090','#e8c0ac','#ffe8cc'),eye='#fff04a',fire=CYANFIRE,barn=('#2a3440','#4a5c66','#768a8c','#a8b8b0','#d2dcca','#f4f6e4')),
 squalarion=pal(('#0e1a2c','#1a304c','#2c4e70','#487494','#74a0b6','#b2d0d8'),('#0a1422','#132438','#203c56','#345a76','#527e96','#82a8b8'),('#4a5264','#7e8a98','#b0bcc2','#d8e0de','#f0f4ee','#ffffff'),('#0a1422','#132438','#203c56','#345a76','#527e96','#82a8b8'),eye='#ffe04a',fire=CYANFIRE),
 idrakon=pal(('#08222a','#0e3e42','#18625a','#2c8c74','#5cbc92','#aae6bc'),('#061a20','#0a2e34','#124a48','#1e6c60','#3c947a','#74bea0'),('#3c3a28','#6e6a40','#a49e5a','#d2cc7c','#eeeaa8','#fffcd8'),('#3c0c3a','#701a58','#b03070','#e85a80','#ff9a98','#ffd4c0'),eye='#ff5a3a',fire=GREENFIRE),
 talpadon=pal(('#1a100e','#34201a','#563828','#7e583c','#aa8058','#d6b084'),('#3a1a1e','#6a3034','#a05050','#cc7c72','#eaaa98','#ffdaca'),('#3a2820','#664838','#987058','#c49c7c','#e4c6a4','#f8e8ce'),('#3a2408','#724810','#b47a18','#e8ae2c','#fcd866','#fff6b8'),eye='#ffb82a',steel=STEEL,crystal=CRY('#4a2006','#8a460a','#d08018','#f8b83c','#ffe284','#fffce0')),
 centurix=pal(('#140a14','#2a1424','#4a2034','#742e40','#a4504e','#d88a70'),('#0e0710','#1e0e1c','#361828','#562234','#7c3a42','#a86458'),('#3c200e','#6e3c14','#a8641c','#d8922e','#f4c05a','#ffe8a0'),('#4a1c08','#8a3a0a','#cc6412','#f4942a','#ffc45e','#ffeeb0'),eye='#7aff5a',fire=GREENFIRE),
 micelion=pal(('#3a2c30','#665050','#968074','#c2ae98','#e2d4bc','#f8f0de'),('#2c2028','#4e3c42','#766060','#a08a82','#c6b2a2','#e4d6c4'),('#4a3a38','#7e6a5e','#b09c86','#d8c8ac','#f0e4ca','#fffaea'),('#1e0c38','#3a1866','#5e2c96','#8a4cc0','#b87ede','#e4bcf6'),eye='#4affd0',fire=CYANFIRE,cap2=('#1a4a56','#2a7a80','#46aca4','#7ad8c0','#b8f4da','#eafff2'),gill=('#144048','#1e6a6c','#30a090','#60d0b0','#a8f0d0','#e8fff0')),
 cristallon=pal(('#12101c','#221f32','#3a3550','#585272','#7e7898','#b0acc4'),('#0e0c16','#1a1828','#2c2840','#443e5c','#625c7c','#8c86a4'),('#221f32','#3a3550','#585272','#7e7898','#b0acc4','#dcdae6'),('#1a1828','#2c2840','#443e5c','#625c7c','#8c86a4','#b8b4cc'),eye='#ff5ad0',fire=PINKFIRE,crystal=CRY('#4a0a5a','#8a1a96','#d03cc4','#fa74dc','#ffb4ee','#fff0fc')),
 cometar=pal(('#080a24','#101640','#1c2866','#304494','#5474c4','#98b8f0'),('#060818','#0c102e','#161e4c','#24346e','#3c5696','#6484be'),('#2c1c50','#4e347e','#7a58ae','#aa88d4','#d6bcf0','#f8ecff'),('#0c3a5a','#14648a','#24a0b8','#5cd4d8','#aaf4ea','#f0fffa'),eye='#ffe65a',fire=CYANFIRE,star=ramp('#ffffff','#ffffff','#fff4c0','#ffffff','#ffffff','#ffffff',glow=True),star2=CRY('#0c4a6a','#1880a0','#38bcd0','#84e8e8','#ccfcf4','#ffffff')),
 nebulon=pal(('#200830','#401058','#6c1e86','#a03cb0','#d272d0','#f6b8ec'),('#4a0c4a','#861c70','#c83a92','#f06ab0','#ffa6cc','#ffe0ec'),('#2c0a3e','#54146c','#8a2c9c','#c054c0','#ea92dc','#ffd0f4'),('#4a0c4a','#861c70','#c83a92','#f06ab0','#ffa6cc','#ffe0ec'),eye='#ffd83a',fire=CYANFIRE,star=ramp('#ffb8f0','#ffb8f0','#ffd0f6','#ffe8fc','#ffffff','#ffffff',glow=True),eyeball=('#4a4a6a','#7a7a9a','#b0b0c4','#dcdce4','#f6f6f6','#ffffff'),bubble=CRY('#1a2a7a','#2c50b8','#4c8ae8','#8cc4ff','#ccecff','#ffffff')),
 scorpiakon=pal(('#241208','#48260c','#7a4612','#b0701e','#dea03c','#fcd47e'),('#1a0c08','#34180c','#583012','#844e1c','#b07832','#d8a85c'),('#3c2818','#6a4a2c','#9c7646','#caa468','#e8cc94','#fcecc4'),('#1c0a14','#3a1222','#641e30','#96303c','#cc5648','#f49268'),eye='#4affe0',fire=GREENFIRE),
 dunaraptor=pal(('#3a2010','#6a3c1a','#a0662a','#d0964a','#ecc47c','#fcecb8'),('#2a1210','#4e221a','#7e3a24','#ae5a34','#d48450','#f0b482'),('#4e3c2c','#84694c','#b89a72','#deC69c','#f4e6c4','#fffaea'),('#0a3a44','#12666c','#209c94','#54ccb4','#a0eccc','#e6ffee'),eye='#ff3a3a'),
 kaktoro=pal(('#0c2418','#164228','#266638','#44904a','#7cba62','#c0e48c'),('#091a14','#102f20','#1c4c2e','#306e3c','#569450','#8cba70'),('#0c2418','#164228','#266638','#44904a','#7cba62','#c0e48c'),('#4a0c2c','#8c1a48','#d43468','#fc6c86','#ffaeae','#ffe4da'),eye='#ffd63a',petal=('#5a1c0c','#a03a12','#e46a22','#ff9c4a','#ffcc88','#fff0cc')),
 divoratori=pal(('#1c1430','#34264e','#544074','#7c629c','#ac90c4','#dcc8e6'),('#2a3a10','#4a641a','#74962a','#a4c83c','#d0ec62','#f2ffa8'),('#3a2048','#643a70','#965e98','#c48cba','#e6bcd8','#fae4f0'),('#3a2048','#643a70','#965e98','#c48cba','#e6bcd8','#fae4f0'),eye='#5ae82a',fire=GREENFIRE,mouth=('#0c1408','#142810','#1e4216','#30641c','#4c8c26','#78b83c'),tongue=('#3a0a2a','#701a48','#b03464','#e05a7c','#fa94a0','#ffcccc'),pustule=CRY('#2a4a0a','#4c8a10','#80cc20','#b4f040','#e0ff88','#fcffdc'),drum=('#4a2a06','#8a560a','#d08e12','#f8c42c','#ffe672','#fffcca'),eyeball=('#5a5a48','#8c8c6c','#bebe96','#e4e4c0','#f8f8e4','#ffffff')),
 spettri=pal(('#3c1030','#702048','#a83c66','#dc6a86','#f8a2ac','#ffdcd8'),('#24103e','#421e68','#683896','#965cc0','#c692e0','#f0ccf8'),('#24103e','#421e68','#683896','#965cc0','#c692e0','#f0ccf8'),('#121c40','#1e346e','#3458a0','#5c86cc','#98b8ec','#d6e8fe'),eye='#5affea',fire=VIOLETFIRE,mask=('#4a3c44','#7e6c70','#b2a09c','#dccec2','#f4ece0','#ffffff')),
 sciame=pal(('#33240c','#5e4310','#94700f','#cc9c1c','#f0c840','#fdf08a'),('#0e0a10','#1c141c','#30242c','#4a3a40','#6a5858','#94827c'),('#2c1c10','#54381c','#86602c','#ba8e44','#e2be6c','#faeaa8'),('#3a0c10','#6e1814','#ac3018','#e25a24','#ff9a48','#ffd894'),eye='#ff3a2a',fire=GREENFIRE,wing=('#3a4a6a','#6480a0','#9cb8c8','#cce0e2','#ecf6f0','#ffffff'),compound=CRY('#3c0610','#780e1a','#b8201c','#f04826','#ff8a50','#ffd4a4'),crown=('#6e1814','#ac3018','#e25a24','#ff9a48','#ffd894','#fff4d8')),
 vampiri=pal(('#0c0818','#1a1230','#2e204e','#4a3672','#6e569a','#a28ec8'),('#1c0c22','#38183a','#5c2a52','#88466c','#b66c86','#e0a2a8'),('#2a1428','#4c2840','#764460','#a46a80','#cc98a0','#eec8c4'),('#2c0612','#5c0c1c','#941626','#cc2a2e','#f45a42','#ffa47c'),eye='#ffb21a',fire=VIOLETFIRE,wing=('#2a0618','#520c28','#841838','#bc2e42','#e65c50','#ffa078'),mane=('#241c38','#443a5c','#6e6286','#9e92b0','#ccc4d8','#f4f0fa')),
 viaggiatori=pal(('#06081e','#0e1238','#1a225a','#2c3a88','#4a60ba','#84a0ec'),('#0e1238','#1c2666','#30409c','#4e68cc','#86a4f0','#ccdcff'),('#4a2c0c','#865412','#c48a1e','#f0be3a','#fee67a','#fffcd2'),('#2a4a5a','#40808c','#62b8b4','#9ce4d4','#d4fbee','#ffffff'),eye='#ffffff',fire=CYANFIRE,eyeball=('#5a5a7c','#8c8cac','#bebed2','#e2e2ec','#fafafa','#ffffff'),vein=('#a83a4a','#c04a56','#d8646a','#e88486','#f4a8a4','#fcc8c0'),iris=CRY('#0a3a5a','#0e6890','#18a0c4','#4cd4e4','#a4f4f0','#f0ffff'),crystal=CRY('#2a1a7a','#4a34b8','#7a62e8','#b0a0ff','#dcd4ff','#ffffff')),
 ferrofagi=pal(('#24100c','#482014','#783a1c','#aa5e2c','#d68e4c','#f8c484'),('#1a1214','#32261f','#54402e','#7c6242','#a88c60','#d2ba8c'),('#241c1c','#3e3432','#5e524c','#847870','#aca298','#d6ccc0'),('#4a0a12','#861220','#c2222a','#ec4640','#ff8468','#ffc8a8'),eye='#5af0ff',fire=CYANFIRE,steel=STEEL),
 imperatore=pal(('#0c0a18','#1a1628','#2e2840','#48405e','#6c6484','#a098b4'),('#08070f','#13101e','#221d30','#362f48','#524a66','#7c748e'),('#4a2408','#8a4a0c','#cc7e14','#f4b430','#ffde72','#fffac8'),('#3a0614','#7a0c20','#c01a28','#f2403a','#ff8460','#ffcca0'),eye='#ff2a2a',fire=('#e81a3a','#ff3a3a','#ff6a42','#ffa05a','#ffdc9a','#ffffff'),wing=('#240410','#4c0a1c','#80142a','#b82434','#e64e44','#ff9670'),plate=('#4a2408','#8a4a0c','#cc7e14','#f4b430','#ffde72','#fffac8')),
)
def build(kind,pose={}):
    q=dict(POSE); q.update(pose); return MODELS[kind](q)
