"""nuove.py - Le famiglie arrivate il 2026-12-31: Volanti e Covata, un mostro per ognuno dei cinque posti
(i Colossi sono in colossi.py). La posa è quella degli altri mostri (kaiju.POSE) con un campo in più:
terra = 1 quando un Volante è stato tirato giù. I piccoli della Covata sono la madre, più piccola."""
import numpy as np
from kit import *
import kaiju
from bestie import pal,ramp,gem,STEEL,SNOW,ICEFIRE,GREENFIRE,PINKFIRE,CYANFIRE,VIOLETFIRE,quad,neckhead
POSE=dict(kaiju.POSE,terra=0)
lerp=lambda a,b,t: np.asarray(a,float)*(1-t)+np.asarray(b,float)*t

def verso(R0,p,a,s,z=0.0):
    """matrice in p (riferimento R0) con l'asse y che punta all'angolo a (gradi, 0 = in fuori, 90 = in alto)"""
    return R0@tr(*p)@tr(0,0,z)@rz((a-90) if s>0 else (90-a))
def piuma(m,X,w,L,th,mat,t=0.5):
    """una piuma con la punta tonda"""
    m.group().fin(X,w,L-w*0.5,th,mat,t=t); m.ell(X@tr(0,L-w*0.7,0),w*t*1.02,w*0.95,th*0.9,mat,k=1.0)
def ala(m,R0,s,el,wr,fan=(66,-74),n=9,ln=(40,30),w=5.2,sec=6,lsec=26,mats=('penna','penna2'),cov='skin',arm=5.0,asec=-84,copr=True):
    """ala di piume: remiganti a ventaglio dal polso, secondarie lungo l'avambraccio, copritrici sul braccio"""
    P=lambda v: at(R0,s*v[0],v[1],v[2]); el=np.asarray(el,float); wr=np.asarray(wr,float)
    for i in range(sec):
        t=(i+0.6)/sec; p=lerp((0,0,0),el,t*2) if t<0.5 else lerp(el,wr,t*2-1); X=verso(R0,(s*p[0],p[1]+1,p[2]),asec+t*14,s,-1.0-0.45*i); piuma(m,X,w*1.12,lsec*(0.78+0.34*t),1.3,mats[i%2],t=0.6)
    for i in range(n):
        t=i/(n-1); a=fan[1]+(fan[0]-fan[1])*t; L=ln[1]+(ln[0]-ln[1])*np.sin(np.pi*(0.18+0.62*t)); X=verso(R0,(s*wr[0],wr[1],wr[2]),a,s,-1.4-0.5*(n-i)); piuma(m,X,w*1.16,L,1.3,mats[(i+1)%2],t=0.55)
    if copr:
        for i in range(7):
            t=i/6; p=lerp((0,0,0),el,t*2) if t<0.5 else lerp(el,wr,t*2-1); X=verso(R0,(s*p[0],p[1]+1,p[2]),asec+8+t*(24 if t>0.8 else 10),s,0.8); m.group().fin(X,w*0.98,lsec*0.46,1.7,cov,t=0.55)
    m.group(); chain(m,[P((0,0,0)),P(el),P(wr)],[arm,arm*0.86,arm*0.62],cov,k=2)
def zampa_rapace(m,S,F,r,mat='zampa',claw='claw',sp=3.4,mat2=None):
    """coscia e zampa con quattro artigli che si chiudono"""
    K=ik(S,F,np.linalg.norm(F-S)*0.62,np.linalg.norm(F-S)*0.62,(0,0.2,1)); m.group().limb(S,K,r,r*0.62,mat2 or 'skin'); m.group().limb(K,F,r*0.42,r*0.36,mat)
    for t in(-1,0,1): A=F+V(t*sp,-2.4,4.4); m.group().limb(F,A,r*0.36,r*0.28,mat); m.limb(A,A+V(t*0.5,-5.4,1.4),r*0.26,0.3,claw,k=0.6)
    A=F+V(0,-2.0,-4.0); m.group().limb(F,A,r*0.34,r*0.24,mat); m.limb(A,A+V(0,-4.4,0.6),r*0.24,0.3,claw,k=0.6)
def volo(q,alto,basso,l=1.0):
    """altezza, inclinazione e battito: in aria (terra = 0) o a terra (1)"""
    g=q.get('terra',0); ph=q['tail']*0.1; y=(alto+q['lift']+4*np.sin(ph+1)-q['crouch']*1.4-max(q['lean']-20,0)*0.7)*(1-g)+(basso-q['crouch']*0.5)*g
    return g,ph,y
# ------------------------------------------------------------------ Volanti
def aquilonix(q):       # l'aquila dei ghiacciai
    m=Model(); g,ph,y=volo(q,60,30); L=q['lean']; j=q['jaw']; sk=fur(0.24,1.8); w=q['wing']*0.72+9*np.sin(ph)
    B=tr(0,y,q['dx']*1.5)@rx(L*0.75+(30-34*g)); m.group().ell(B,12.5,13,19,'skin',pat=sk); m.ell(B@tr(0,3,13),11.5,12,12.5+0.4*q['breath'],'skin',k=8,pat=sk); m.group().ell(B@tr(0,-3.4,8),9.4,11,16,'belly',pat=ribs(2,4.4,-0.26))
    for i in range(5): m.group().fin(B@tr((i-2)*4.4,1.0,-14)@ry(180+(i-2)*13)@rx(82-6*g),4.4,30-abs(i-2)*2.5,1.4,('penna','penna2')[i%2],t=0.5)       # coda a ventaglio
    for s in(-1,1):
        f=np.clip(w/30,-1.2,1.2); up=1-g; R0=B@tr(s*9,8,6)@rx(-L*0.5-(24-30*g))@ry(s*(34 if s>0 else 2))
        if g<0.5: ala(m,R0,s,(20,20+12*f,-2),(40,30+22*f,-5),fan=(72+14*f,-58+20*f),ln=(46,34),w=5.4,sec=6,lsec=30)
        else: ala(m,R0,s,(13,14+8*f,-6),(20,-2+14*f,-14),fan=(-20+30*f,-96+20*f),n=7,ln=(34,26),w=5.2,sec=5,lsec=22,asec=-98)
        for i in range(3): X=B@tr(s*(9+i*1.5),13-i*1.5,8-i*6)@rz(-s*(34+i*8))@rx(-30); m.group().spike(X,2.6,0.3,12-i*2,'ice')      # ghiaccioli sulle spalle
        lg=(q['legL'] if s<0 else q['legR'])[0]; S=at(B,s*6.4,-9,-2); F=V(S[0]+s*2.5,6.6,S[2]+6+lg*0.5) if g>0.5 else S+V(s*2.4,-19,7+lg*0.3+max(L,0)*0.55); zampa_rapace(m,S,F,6.6,mat2='skin2')
    N=B@tr(0,11,20)@rx(-(26-26*g)-L*0.4-6); top=at(N,0,13,7); m.group().limb(at(B,0,6,14),top,9.6,6.8,'skin',pat=sk)
    for i in range(9): a=-80+i*20; X=tr(*lerp(at(B,0,8,17),top,0.45))@rx(L*0.2)@rz(a)@rx(-40); m.group().fin(X@tr(0,4,0),3.0,11,1.2,'penna2' if i%2 else 'penna',t=0.2)      # collare
    Hd=tr(*top)@rx(4-q['head']*0.8+L*0.1)@ry(q['yaw'])@scale(1.12); m.group().ell(Hd,7.8,7.4,8.8,'skin',pat=sk); m.group().box(Hd@tr(0,4.4,3.0)@rx(10),6.4,1.6,5.6,'skin2',r=1.4)
    m.group(); chain(m,[at(Hd,*v) for v in((0,1.4,6),(0,2.2,13),(0,-1.4,19),(0,-6.4,20.4))],[4.8,3.9,2.7,0.5],'becco',k=1.5); m.group(); chain(m,[at(Hd@rx(j*0.7),0,-3.0,5),at(Hd@rx(j*0.7),0,-3.2,11),at(Hd@rx(j*0.7),0,-3.8,15.6)],[3.5,2.6,0.8],'becco2',k=1)
    if q['glow']>0.05: m.group().ell(Hd@tr(0,-1.8,11),2.8,2.2,5.6,'fire')
    for s in(-1,1): m.group().ell(Hd@tr(s*5.9,2.2,4.8)@ry(s*26)@rz(-s*16),2.1,1.4,2.2,'eye')
    for i in range(5): X=Hd@tr((i-2)*2.2,5.4,-2.5-abs(i-2))@rz(-(i-2)*13)@rx(-46); m.group().spike(X,2.2,0.25,15-abs(i-2)*3,'ice')      # cresta
    m.mouth=at(Hd,0,-3,16); m.parti=dict(testa=at(Hd,0,1,6),corpo=at(B,0,0,8),braccia=at(B@rx(-L*0.5-(24-30*g)),-26,24+6*np.sin(ph),6) if g<0.5 else at(B,-14,8,-4),gambe=at(B,-7,-19,6)); return m
def albatrax(q):        # l'albatro col petto a prua di nave
    m=Model(); g,ph,y=volo(q,60,34); L=q['lean']; j=q['jaw']; w=q['wing']*0.72+8*np.sin(ph+0.4); sk=fur(0.12,2.4)
    B=tr(0,y,q['dx']*1.5)@rx(L*0.7+(12-16*g)); m.group().ell(B,14,13,21,'skin',pat=sk); m.ell(B@tr(0,3,-14),9,8,14,'skin',k=7,pat=sk)
    H=B@tr(0,-4,5); m.group().ell(H,12.4,13.5,19,'scafo',pat=ribs(1,5.2,-0.30)); m.group().fin(H@tr(0,-12,3)@rx(76)@ry(90),5.0,30,2.4,'scafo2',t=0.3)       # la chiglia
    for x,yy,z,r in((-9,-3,11,2.8),(-10.4,-8,2,2.2),(9,-4,10,2.6),(-6,-12,9,2.0)): m.group().spike(H@tr(x,yy,z)@rz(90 if x<0 else -90),r*1.3,r*0.7,r*1.3,'barn'); 
    for i in range(3): m.group().fin(B@tr((i-1)*4.6,2,-24)@ry(180+(i-1)*17)@rx(80),4.6,20,1.4,('penna2','penna','penna2')[i],t=0.5)
    for s in(-1,1):
        f=np.clip(w/30,-1.2,1.2); R0=B@tr(s*10,8,4)@rx(-L*0.45-(8-10*g))@ry(s*(30 if s>0 else 0))
        if g<0.5: ala(m,R0,s,(25,15+13*f,0),(54,14+27*f,-7),fan=(26+18*f,-52+18*f),n=6,ln=(36,24),w=4.8,sec=8,lsec=20,arm=4.8)
        else: ala(m,R0,s,(15,16+8*f,-8),(17,-6+14*f,-22),fan=(-40+24*f,-104+18*f),n=6,ln=(28,22),w=4.6,sec=5,lsec=18,asec=-100)
        lg=(q['legL'] if s<0 else q['legR'])[0]; S=at(B,s*6.6,-12,-7); F=V(S[0]+s*4,2.6,S[2]+7+lg*0.5) if g>0.5 else S+V(s*3,-13,-7+lg*0.3-max(L,0)*0.3); K=ik(S,F,13,13,(0,0.2,1)); m.group().limb(S,K,4.6,2.6,'zampa'); m.limb(K,F,2.6,2.2,'zampa',k=1)
        for t in(-1,0,1): m.group().limb(F,F+V(t*5.6,-1.4 if g>0.5 else -5,8),2.4,1.5,'zampa')
        m.group().ell(tr(*(F+V(0,-1.0 if g>0.5 else -3,5)))@rx(0 if g>0.5 else 26),6.4,1.2,4.8,'zampa2')
    P0=at(B,0,9,15); P2=at(B,0,24-0.1*q['head'],24)+V(0,3-max(L,0)*0.35,2+max(L,0)*0.4); m.group(); chain(m,bez(P0,P0+V(0,10,2),P2,4),lambda t:8.6-2.6*t,'skin',k=3,pat=sk)
    Hd=tr(*P2)@rx(8-q['head']*0.8+L*0.2)@ry(q['yaw'])@scale(1.14); m.group().ell(Hd,8.4,7.6,9.0,'skin',pat=sk); m.ell(Hd@tr(0,3.6,-5),6.4,5,6.4,'skin2',k=3)
    m.group(); chain(m,[at(Hd,*v) for v in((0,2.4,6),(0,2.8,17),(0,2.2,27),(0,-1.4,33),(0,-6.0,34))],[5.0,4.0,3.6,2.8,0.6],'becco',k=1.5)                       # il becco lungo, a uncino
    J=Hd@tr(0,-2,4)@rx(j*0.62); m.group().ell(J@tr(0,-5.4-j*0.05,12),5.2,6.4+j*0.05,13,'sacca',pat=ribs(2,4.2,-0.24)); m.group(); chain(m,[at(J,0,-1.2,2),at(J,0,-1.0,14),at(J,0,-1.4,26)],[3.4,2.7,1.2],'becco2',k=1)
    if q['glow']>0.05: m.group().ell(Hd@tr(0,-2.4,15),3.4,2.8+j*0.05,11,'fire')
    for s in(-1,1): m.group().ell(Hd@tr(s*6.4,3.0,3.6)@ry(s*24)@rz(-s*18),2.3,1.7,2.4,'eye'); m.group().box(Hd@tr(s*5.2,5.6,3.4)@rz(-s*14)@rx(8),3.4,1.1,4.6,'skin2',r=0.9)
    for i in range(4): m.group().fin(Hd@tr(0,6.4-i*0.8,-3-i*2.4)@rx(-56-i*6)@ry(90),2.6,12-i*1.6,1.2,'cresta',t=0.15)
    m.mouth=at(Hd,0,-3,24); m.parti=dict(testa=at(Hd,0,1,10),corpo=at(H,0,-3,10),braccia=at(B,-32,20+6*np.sin(ph),2) if g<0.5 else at(B,-15,10,-10),gambe=at(B,-8,-22,-8)); return m
def quetzalor(q):       # il serpente piumato
    m=Model(); g,ph,y=volo(q,72,46); L=q['lean']; j=q['jaw']; w=q['wing']*0.72+9*np.sin(ph); sk=scales(3.6,0.2,3); A=np.clip(L,-14,44)
    O=V(0,y,q['dx']*1.5)
    if g<0.5: ctrl=[V(-3,-58+5*np.sin(ph),-46),V(9*np.sin(ph),-52,-22),V(-10,-34,-2+4*np.sin(ph)),V(8,-20,-18),V(0,-2,-12),V(0,10,4+A*0.3),V(0,24-A*0.35,16+A*0.55)]
    else: ctrl=[V(-6,-31,-58),V(16,-31.5,-40),V(-14,-31.5,-22),V(10,-30,-6),V(-2,-22,-12),V(0,-4,-2+A*0.2),V(0,16-A*0.45,12+A*0.6)]
    pts=[]
    for i in range(len(ctrl)-1):        # curva morbida che passa vicino ai punti (Catmull-Rom)
        a,b,c,d=ctrl[max(i-1,0)],ctrl[i],ctrl[i+1],ctrl[min(i+2,len(ctrl)-1)]
        for k in range(4): t=k/4; pts.append(O+0.5*((2*b)+(-a+c)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t**3))
    pts.append(O+ctrl[-1]); n=len(pts)-1; R=[2.0+8.4*np.sin(np.pi*min(i/n*0.72+0.02,1))**0.8 for i in range(n+1)]
    m.group(); chain(m,pts,R,'skin',k=2.5,pat=sk)
    for i in range(1,n):
        d=unit(pts[i+1]-pts[i-1]); up=unit(np.cross(d,V(1,0,0.001))); up=up if up[1]*1.0+(-up[2])*0.4>0 else -up; r=R[i]; m.group().ell(tr(*(pts[i]-up*r*0.52)),r*0.74,r*0.62,r*0.74,'belly')
        if i%2==0: X=np.eye(4); X[:3,1]=unit(up*1.0-d*0.8); X[:3,0]=V(1,0,0); X[:3,2]=unit(np.cross(X[:3,0],X[:3,1])); X[:3,3]=pts[i]+up*r*0.7; m.group().fin(X@ry(90),2.4,5+r*0.9,1.2,'penna' if i%4 else 'penna3',t=0.2)
    T=pts[0]; back=unit(pts[0]-pts[1])          # la coda finisce in un ventaglio di piume
    for i in range(5): a=(i-2)*20; X=np.eye(4); u=unit(rx(a)[:3,:3]@back); X[:3,1]=u; X[:3,0]=V(1,0,0); X[:3,2]=unit(np.cross(X[:3,0],u)); X[:3,3]=T; m.group().fin(X@ry(70),3.4,20-abs(i-2)*2.4,1.3,('penna','penna3')[i%2],t=0.6)
    C=O+(ctrl[4]+ctrl[5])/2+V(0,4,0); W=tr(*C)
    for s in(-1,1):
        f=np.clip(w/30,-1.2,1.2); R0=W@tr(s*6,4,-1)@ry(s*(34 if s>0 else 0))
        if g<0.5: ala(m,R0,s,(17,18+12*f,-2),(35,26+22*f,-5),fan=(66+14*f,-64+18*f),n=8,ln=(42,30),w=5.0,sec=5,lsec=26,mats=('penna','penna2'),cov='penna3',arm=4.0)
        else: ala(m,R0,s,(14,10+8*f,-6),(22,-8+14*f,-14),fan=(-26+26*f,-92+18*f),n=6,ln=(30,22),w=4.8,sec=4,lsec=18,cov='penna3',arm=4.0,asec=-96)
    Hd=tr(*pts[-1])@rx(6-q['head']*0.8+A*0.12)@ry(q['yaw'])@scale(1.16)
    for i in range(11): a=-115+i*23; X=Hd@tr(0,0,-5)@rz(-a)@rx(-30)@tr(0,5,0); m.group().fin(X,3.4,19-abs(a)*0.05,1.3,('penna3','penna')[i%2],t=0.5)      # la corona di piume
    head(m,Hd,q,W=5.8,H=4.0,L=8.8,skull=7.6,teeth=5,sk=sk,eye=(5.6,4.8,5.6),taper=0.7); horn(m,Hd,(0,6,14),(0,11,16),(0,13,21),1.9,'claw')
    m.group(); chain(m,[at(Hd,0,-2.6,14),at(Hd,1.5*np.sin(ph),-4.4-j*0.10,22),at(Hd,3*np.sin(ph),-3-j*0.12,29)],[1.3,1.0,0.5],'lingua',k=0.6)
    m.mouth=at(Hd,0,-2,17); m.parti=dict(testa=at(Hd,0,1,7),corpo=C+V(0,-4,6),braccia=at(W,-26,24+6*np.sin(ph),4) if g<0.5 else at(W,-16,6,-4),gambe=pts[5]); return m
def nekrovolt(q):       # l'avvoltoio del deserto: mezzo scheletro
    m=Model(); g,ph,y=volo(q,60,36); L=q['lean']; j=q['jaw']; w=q['wing']*0.72+9*np.sin(ph); sk=fur(0.3,1.6)
    B=tr(0,y,q['dx']*1.5)@rx(L*0.75+(24-34*g)); m.group().ell(B,11.5,12.5,17,'skin',pat=sk); m.ell(B@tr(0,5,9),12.5,11.5,11,'skin',k=8,pat=sk)
    C=B@tr(0,-3,10); m.group().ell(C,8.4,11,9,'mouth')          # il petto è una gabbia d'ossa
    if q['glow']>0.05: m.group().ell(C@tr(0,0,2),6.4,8,7,'fire')
    else: m.group().ell(C@tr(0,0,1.5),4.2,5.2,5,'fire')
    m.group(); chain(m,[at(C,0,10,7.6),at(C,0,1,10.4),at(C,0,-9,7)],[1.9,1.9,1.3],'osso',k=0.6)
    for i in range(5):
        for s in(-1,1): m.group(); chain(m,[at(C,0,8-i*4.0,9.4),at(C,s*6.6,8.6-i*4.0,7.0),at(C,s*9.6,9.4-i*3.8,-1)],[1.2,1.4,1.0],'osso',k=0.5)
    for i in range(5): m.group().fin(B@tr((i-2)*3.8,1,-12)@ry(180+(i-2)*15)@rx(80-4*g),3.4,25-abs(i-2)*3+3*(i%2),1.3,('penna','penna2')[i%2],t=0.12)
    for s in(-1,1):
        f=np.clip(w/30,-1.2,1.2); R0=B@tr(s*9,9,4)@rx(-L*0.5-(18-30*g))@ry(s*(34 if s>0 else 2))
        if g<0.5: el,wr=(19,23+12*f,-2),(41,27+22*f,-5); ala(m,R0,s,el,wr,fan=(62+14*f,-66+20*f),n=8,ln=(44,30),w=4.0,sec=6,lsec=27,copr=False,cov='osso',arm=2.7)
        else: el,wr=(13,14+8*f,-6),(21,-4+14*f,-14); ala(m,R0,s,el,wr,fan=(-22+30*f,-96+20*f),n=7,ln=(33,24),w=4.0,sec=5,lsec=21,copr=False,cov='osso',arm=2.7,asec=-98)
        for p in(el,wr): m.group().ell(R0@tr(s*p[0],p[1],p[2]+1),3.7,3.7,3.7,'osso')
        m.group().fin(verso(R0,(s*2,3,1),-60,s,1.5),6,17,2.6,'skin',t=0.35,pat=sk)
        lg=(q['legL'] if s<0 else q['legR'])[0]; S=at(B,s*6,-9,-3); F=V(S[0]+s*2.5,6.4,S[2]+6+lg*0.5) if g>0.5 else S+V(s*2.4,-20,6+lg*0.3+max(L,0)*0.55); zampa_rapace(m,S,F,5.8,mat='osso',mat2='skin')
    for i in range(10): a=-100+i*22; X=B@tr(0,11,14)@rz(a)@rx(-14); m.group().fin(X@tr(0,3,0),3.2,11,2.0,'mane',t=0.3)       # gorgiera di piume chiare
    P0=at(B,0,10,14); P2=P0+V(0,20-max(L,0)*0.55+q['head']*0.15,17+np.clip(L,-14,40)*0.42); m.group(); chain(m,bez(P0,P0+V(0,3,14),P2,5),lambda t:5.4-1.4*t,'pelle',k=2,pat=ribs(1,2.6,-0.26))
    Hd=tr(*P2)@rx(10-q['head']*0.9+L*0.15)@ry(q['yaw'])@scale(1.2); m.group().ell(Hd,6.6,6.2,7.8,'pelle'); m.group().ell(Hd@tr(0,3.4,-1.5),5.8,3.6,6.6,'osso')
    m.group(); chain(m,[at(Hd,*v) for v in((0,1.0,5),(0,1.6,12),(0,-1.0,18),(0,-6.8,19.6))],[4.0,3.3,2.7,0.5],'becco',k=1.5); J=Hd@rx(j*0.72); m.group(); chain(m,[at(J,0,-2.8,4),at(J,0,-3.0,10),at(J,0,-3.6,14.6)],[2.8,2.2,0.7],'becco2',k=1)
    if q['glow']>0.05: m.group().ell(Hd@tr(0,-1.6,10),2.2,2.0,5,'fire')
    for s in(-1,1): m.group().ell(Hd@tr(s*4.6,1.4,3.4)@ry(s*24),3.0,2.6,2.6,'mouth'); m.group().ell(Hd@tr(s*5.4,1.2,4.6)@ry(s*24),1.7,1.5,1.7,'eye')
    m.mouth=at(Hd,0,-3,15); m.parti=dict(testa=at(Hd,0,1,6),corpo=at(C,0,0,8),braccia=at(B@rx(-L*0.5-(18-30*g)),-26,28+6*np.sin(ph),4) if g<0.5 else at(B,-15,8,-6),gambe=at(B,-7,-19,5)); return m
# ------------------------------------------------------------------ Covata: le madri
def istrikora(q):       # l'istrice dei monti
    m=Model(); sk=fur(0.26,1.6); L=q['lean']; G,C=quad(m,q,29,23,(18,17,17),(15.5,15,15),sk,stance=12,legr=(8.0,6.0,4.8),toe=5.0,arch=5,rear=1.2)
    r=np.random.default_rng(12); up=np.clip(-L*0.9,-20,16)+q['glow']*10+8*(q['jaw']>30)      # quando si arrabbia gli aculei si drizzano
    for ring in range(7):
        t=ring/6; z=30-t*56; n=9 if 0<ring<6 else 6; R=(12+7*np.sin(np.pi*(0.25+0.65*t)))
        for i in range(n):
            a=-86+172*i/(n-1)+r.uniform(-5,5); ln=(18+20*np.sin(np.pi*(0.2+0.62*t)))*r.uniform(0.86,1.1); X=G@tr(0,3+4*np.sin(np.pi*t),z)@rz(-a)@tr(0,R-3,0)@rx(-(58-24*(1-t)-up)+r.uniform(-7,7))
            m.group().spike(X,1.75,0.9,ln*0.62,'aculeo',b=0.1); m.spike(X@tr(0,ln*0.58,0),1.0,0.12,ln*0.46,'punta',b=0.1,k=0.2)
    Hd=neckhead(C,q,-1,12,14,1.18); m.group().ell(Hd,8.4,8.0,9.6,'skin',pat=sk); m.group(); chain(m,[at(Hd,0,0.4,5),at(Hd,0,-0.6,11),at(Hd,0,0.4,17)],[6.4,4.6,3.0],'skin2',k=3); m.group().ell(Hd@tr(0,1.4,19),2.5,2.1,1.9,'mouth'); j=q['jaw']
    J=Hd@tr(0,-2.4,3)@rx(j*0.8); m.group().ell(Hd@tr(0,-3.2,10)@rx(j*0.4),3.6,1.0+j*0.06,5.6,'mouth'); m.group().box(J@tr(0,-3.0,7),3.4,1.5,6.0,'skin2',r=1.2)
    if q['glow']>0.05: m.group().ell(Hd@tr(0,-3.4,11),3.0,1.0+j*0.05,5.0,'fire')
    for s in(-1,1):
        m.group().ell(Hd@tr(s*6.0,3.2,6.6)@ry(s*26)@rz(-s*22),2.3,1.7,2.4,'eye'); m.group().box(Hd@tr(s*5.0,5.6,6.0)@rz(-s*18),3.0,1.1,3.2,'skin2',r=0.8); m.group().ell(Hd@tr(s*7.4,6.2,-1)@rz(-s*24),3.0,4.2,1.8,'skin2'); m.group().ell(Hd@tr(s*7.6,6.0,0.6)@rz(-s*24),1.6,2.8,1.4,'belly')
        for u in(-1,1): m.group().limb(at(Hd,s*1.1,-1.4,16),at(Hd,s*1.2,-6.0,17),1.1,0.4,'tooth')
    for i in range(7): a=-66+i*22; X=Hd@tr(0,4,-5)@rz(-a)@tr(0,4,0)@rx(-38+up*0.6); m.group().spike(X,1.4,0.2,13+4*np.cos(np.radians(a)),'punta')       # ciuffo
    for i in range(8): X=G@tr(r.uniform(-9,9),19+r.uniform(0,3),r.uniform(-12,30)); m.group().ell(X,3.6,2.0,3.6,'snow')
    m.mouth=at(Hd,0,-3,17); m.parti=dict(testa=at(Hd,0,1,8),corpo=at(G,0,14,16),braccia=at(C,-10,-20,8)); return m
def oktopandra(q):      # la piovra
    m=Model(); L=q['lean']; ph=q['tail']*0.1; c=q['crouch']; B=tr(0,30-c*0.8+q['lift'],q['dx']*1.4)@rx(np.clip(L,-14,40)*0.42); j=q['jaw']; st=spots(6.5,0.60); br=1+0.02*q['breath']+0.05*q['glow']
    M=B@tr(0,40,-9)@rx(-22+L*0.2); m.group().ell(M,24*br,31*br,24*br,'skin',pat=st); m.ell(B@tr(0,14,1),19,15,17,'skin',k=9,pat=st)      # il mantello
    for i in range(5): a=(i-2)*26; m.group().fin(M@rz(-a)@tr(0,27,2-abs(i-2)*2)@rx(-8),4.6,15-abs(i-2)*2.4,2.2,'spine',t=0.35,pat=ribs(1,4,-0.24))       # la corona
    F=B@tr(0,20,14)@ry(q['yaw']*0.5)
    for s in(-1,1):
        m.group().ell(F@tr(s*10.4,5,-1),7.6,8.2,7.0,'skin2'); m.group().ell(F@tr(s*11.6,5.4,3.2)@ry(s*24),5.6,5.4,4.6,'eyeball'); m.group().ell(F@tr(s*12.4,5.2,6.2)@ry(s*24),4.2,3.4,2.4,'eye'); m.group().ell(F@tr(s*12.8,5.2,8.2)@ry(s*24),3.4,1.0,1.0,'mouth'); m.group().box(F@tr(s*10.6,10.4,4.4)@ry(s*20)@rz(s*22),7.2,2.2,4.6,'skin2',r=1.6)
    K=F@tr(0,-9,4); m.group().ell(K,7.4,5.2+j*0.06,4.0,'mouth'); 
    if q['glow']>0.05: m.group().ell(K@tr(0,0,1.6),5.6,4.0+j*0.05,3.4,'fire')
    m.group(); chain(m,[at(K,0,3.4,1),at(K,0,3.0,6.4),at(K,0,-1.6,8.6)],[3.6,2.8,0.5],'becco',k=1); m.group(); chain(m,[at(K,0,-3.6-j*0.06,1),at(K,0,-3.8-j*0.07,5.4),at(K,0,-1.6-j*0.05,7.4)],[3.0,2.2,0.5],'becco',k=1)
    # otto tentacoli: due alzati come braccia, sei a terra
    for i in range(8):
        a=np.radians(i*45+22.5); sx,cz=np.sin(a),np.cos(a); arm=i in(1,6); ar=q['armL'] if sx<0 else q['armR']; f=np.clip((ar[0]-26)/92,-0.35,1); S=at(B,sx*13,2,cz*11+1); w=np.sin(ph*1.6+i*1.3)
        if arm:
            sg=np.sign(sx); reach=np.clip(L,0,40); P1=S+V(sg*(30-4*f),4+16*f,10); P2=S+V(sg*(40-10*f),16+44*f-reach*0.9,14+reach*0.9); P3=S+V(sg*(24-4*f)+3*w,32+52*f-reach*1.4,20+8*f+reach*1.4); pts=[(1-t)**3*S+3*t*(1-t)**2*P1+3*t*t*(1-t)*P2+t**3*P3 for t in np.linspace(0,1,11)]
        else:
            R=30+4*(i%2)+(6 if i in(0,7) else 0); E=V(S[0]*0+B[0,3]+sx*(R+16),2.4,B[2,3]+cz*(R+8)-4+3*w); Kn=V(B[0,3]+sx*R*0.86,15+4*w,B[2,3]+cz*R*0.8); T=E+V(sx*10-cz*9*w,1.2+3*(w>0),cz*9+sx*6*w); pts=[(1-t)**3*S+3*t*(1-t)**2*Kn+3*t*t*(1-t)*E+t**3*T for t in np.linspace(0,1,11)]
        Rr=[7.0*(1-k/10)**0.85+1.0 for k in range(11)]; pts=[V(p[0],max(p[1],Rr[k]*0.8),p[2]) for k,p in enumerate(pts)]; m.group(); chain(m,pts,Rr,'skin' if i%2 else 'skin2',k=2,pat=st)
        for k in range(1,10):
            d=unit(pts[k+1]-pts[k-1]); down=unit(V(0,-1,0.55)-d*np.dot(V(0,-1,0.55),d)) if not arm else unit(V(0,-0.5,1.0)-d*np.dot(V(0,-0.5,1.0),d)); m.group().ell(tr(*(pts[k]+down*Rr[k]*0.74)),Rr[k]*0.42,Rr[k]*0.42,Rr[k]*0.42,'belly')
    m.mouth=at(K,0,0,7); m.parti=dict(testa=at(K,0,1,6),corpo=at(M,0,4,18),braccia=at(B,-26,24,26)); return m
def tarantessa(q):      # la regina dei ragni
    m=Model(); L=q['lean']; ph=q['tail']*0.1; up=np.clip(-L,0,14); atk=np.clip(L/30,0,1); B=tr(0,35-q['crouch']*0.9+up*0.6+q['lift'],q['dx']*1.5)@rx(np.clip(L,-14,24)*0.6-4); sk=fur(0.3,1.3); j=q['jaw']
    m.group().ell(B@tr(0,2,8),15,10.5,15.5,'skin',pat=sk); m.group().ell(B@tr(0,11.4,6),8.4,2.6,9.6,'spine',pat=ribs(2,3.4,-0.26))
    A=B@tr(0,15+up*0.4,-27)@rx(-12-4*np.sin(ph)); def_=lambda p,n:(np.zeros(len(p),np.float32),[('spine',(np.abs(p[:,0])<1.6+4.6*np.abs(np.sin(p[:,2]*0.20+0.5)))&(p[:,1]>6)),('belly',((np.abs(p[:,2])%9)<1.5)&(p[:,1]>-6))])
    m.group().limb(at(B,0,3,-6),at(A,0,-4,16),5.4,5.0,'skin2'); m.group().ell(A,22,19.5*(1+0.02*q['breath']),25,'skin',pat=def_); m.ell(A@tr(0,1,-20),12,11,10,'skin',k=8); m.group().spike(A@tr(0,0,-27)@rx(-104),4.0,1.0,8,'spine')
    r=np.random.default_rng(5)
    for i in range(26): a=r.uniform(-95,95); z=r.uniform(-19,17); X=A@tr(0,0,z)@rz(a)@tr(0,17.5*np.sqrt(max(0.1,1-(z/25)**2)),0)@rx(-34); m.group().spike(X,0.9,0.1,8,'skin2')
    for s in(-1,1):       # otto zampe, le prime due alzate
        for i in range(4):
            ar=q['armL'] if s<0 else q['armR']; f=np.clip((ar[0]-26)/92,-0.3,1); hip=at(B,s*12,1,16-i*6.4)
            if i==0: ft=hip+V(s*(17-7*f),-14+58*f-30*atk*f,30+10*np.sin(np.clip(f,0,1)*3)+14*atk); ft[1]=max(ft[1],1.0); l1,l2=30,34
            else: a=(q['legL'][0] if (i%2==0)==(s<0) else q['legR'][0])*0.4; ft=V(hip[0]*0+B[0,3]+s*(47-3*abs(i-2)),1.0,B[2,3]+34-i*24+a); l1,l2=33,46
            kn=ik(hip,ft,l1,l2,(s*0.45,1,0.05)); an=kn*0.40+ft*0.60+V(0,3.0,0); m.group().limb(hip,kn,5.0,3.8,'skin',pat=sk); m.group().limb(kn,an,3.9,2.8,'skin2',pat=sk); m.group().limb(an,ft,2.6,0.5,'spine' if i==0 else 'skin')
            m.group().ell(tr(*kn),4.3,4.3,4.3,'spine')
    Hd=B@tr(0,5,21)@rx(-q['head']*0.6-L*0.1)@ry(q['yaw']*0.6); m.group().ell(Hd,9.6,8.4,8.0,'skin',pat=sk)
    for s in(-1,1):
        for (x,yy,z,rr) in((3.0,2.6,7.0,2.7),(7.0,3.8,4.6,1.9),(3.0,6.6,5.0,1.6),(6.4,7.4,1.6,1.4)): m.group().ell(Hd@tr(s*x,yy,z),rr,rr,rr*0.8,'eye')
        m.group().ell(Hd@tr(s*4.0,-4.6,6.0),4.0,5.0,4.4,'skin2',pat=sk); m.group(); chain(m,[at(Hd,s*4.0,-7,8),at(Hd,s*(5.4+j*0.10),-12,11),at(Hd,s*(2.2+j*0.12),-18,9.5)],[2.7,2.1,0.4],'claw',k=1)
    if q['glow']>0.05: m.group().ell(Hd@tr(0,-7,7),3.0,3.4,3.0,'fire')
    for i in range(7): x=(i-3)*2.7; m.group().spike(Hd@tr(x,7.6-abs(i-3)*0.8,-1)@rz(-x*5)@rx(-10),1.9,0.25,14-abs(i-3)*2.4,'spine')       # la corona
    m.mouth=at(Hd,0,-7,10); m.parti=dict(testa=at(Hd,0,1,6),corpo=at(A,0,4,14),braccia=at(B,-30,4,34)); return m
def gelatrix(q):        # la madre di gelatina
    m=Model(); L=q['lean']; ph=q['tail']*0.1; c=q['crouch']; sq=1-0.010*c+0.025*np.sin(ph); wd=1+0.008*c-0.02*np.sin(ph); B=tr(0,0,q['dx']*1.3); T=B@tr(0,30*sq,0)@rx(np.clip(L,-14,44)*0.42); j=q['jaw']
    bl=lambda p,n:(np.zeros(len(p),np.float32),[('bolla',(np.sin(p[:,0]*0.61+p[:,2]*0.4)+np.sin(p[:,1]*0.55+1.0)+np.sin((p[:,0]-p[:,1])*0.37+p[:,2]*0.3))>2.15)])
    m.group(); m.ell(T@tr(0,30,0),31*wd,33*sq,28*wd,'skin',pat=bl); m.ell(T@tr(0,8,0),36*wd,20,32*wd,'skin',k=12,pat=bl)          # la campana
    for i in range(10): a=i*36+6*np.sin(ph); R=33*wd; x,z=R*np.sin(np.radians(a)),R*0.88*np.cos(np.radians(a)); m.ell(T@tr(x,-3+2.4*np.sin(ph*2+i*1.7),z),8.4,7.4,8.4,'skin',k=6)          # il bordo che cola
    for i in range(5): X=T@tr(0,60*sq,0)@rz((i-2)*24)@rx(-10); m.group(); chain(m,[at(X,0,-3,0),at(X,2*np.sin(ph+i),7,0),at(X,4*np.sin(ph+i),13,0)],[3.4,2.2,1.6],'skin2',k=1); m.group().ell(tr(*at(X,4*np.sin(ph+i),16,0)),3.9,3.9,3.9,'nucleo')       # la corona di antenne
    for i in range(8):     # le frange che la reggono
        a=np.radians(i*45+20); x,z=np.sin(a),np.cos(a); w=np.sin(ph*1.4+i*1.9); lg=(q['legL'] if x<0 else q['legR'])[0]*0.25; S=at(T,x*20,-2,z*17); E=V(B[0,3]+x*(27+3*w),3.0,B[2,3]+z*(24+3*w)+lg); pts=bez(S,(S+E)/2+V(x*7,3*w,z*6),E,5); m.group(); chain(m,pts,[8.0,6.8,5.8,5.2,5.0,5.6],'skin2' if i%2 else 'skin',k=2)
    F=T@tr(0,29,24)@ry(q['yaw']*0.5); g=q['glow']      # l'occhio, uno solo, e dentro il nucleo
    m.group().ell(F@tr(0,3,0),14.5,13.5,8.6,'eyeball'); m.group().ell(F@tr(-1.0,2.6,5.4),9.0,9.0,5.4,'eye'); m.group().ell(F@tr(-1.6,2.6,9.6),2.2,6.4,2.0,'mouth'); m.group().ell(F@tr(-4.6,7.0,9.8),2.2,2.2,1.4,'tooth'); m.group().box(F@tr(0,15.4-g*2,3)@rx(16),13.5,2.4,6.0,'skin2',r=2)
    K=T@tr(0,5,30); m.group().ell(K,12.5,2.6+j*0.18,5,'mouth')
    if g>0.05: m.group().ell(K@tr(0,0,2),10,2.0+j*0.15,4.6,'fire')
    for i in range(6): x=-9+i*3.6; m.group().limb(at(K,x,2.0+j*0.16-abs(x)*0.1,3),at(K,x,-2.2+j*0.11,4.6),1.6,0.4,'tooth')
    for s in(-1,1):       # due tentacoli per braccia
        ar=q['armL'] if s<0 else q['armR']; f=np.clip((ar[0]-26)/92,-0.35,1); S=at(T,s*26,18,8); at_=np.clip(L,0,40); P3=S+V(s*(26-14*f),-16+58*f-at_*0.8,20+14*np.sin(np.clip(f,0,1)*3)+at_*0.7); P3[1]=max(P3[1],7); P1=S+V(s*24,16*f+2,4); pts=bez(S,P1,P3,8); m.group(); chain(m,pts,lambda t:8.0-4.2*t,'skin',k=3,pat=bl); m.group().ell(tr(*P3),6.4,6.4,6.4,'nucleo')
    for (x,yy,z,rr) in((-17,48,12,4.6),(19,40,14,5.4),(-23,24,18,3.6),(8,53,13,3.4)): m.group().ell(T@tr(x*wd,yy*sq,z),rr,rr,rr,'nucleo')          # uova in trasparenza
    m.mouth=at(K,0,0,6); m.parti=dict(testa=at(F,0,3,8),corpo=at(T,0,44,14),braccia=at(T,-44,16,20)); return m
def kobrana(q):         # il cobra reale
    m=Model(); L=q['lean']; ph=q['tail']*0.1; A=np.clip(L,-14,44); c=q['crouch']; sk=scales(3.4,0.2,4); B=tr(0,0,q['dx']*1.4); j=q['jaw']
    spire=[]       # tre giri di spire a terra
    for i in range(27): t=i/26; a=t*2*np.pi*2.5+0.6+0.05*np.sin(ph); R=37-15*t; spire.append(at(B,R*np.sin(a),8.4+20*t**1.4,-8+R*0.80*np.cos(a)))
    rag=[9.4+1.8*np.sin(np.pi*i/26) for i in range(27)]
    for a in range(0,26,4): m.group(); chain(m,spire[a:a+5],rag[a:a+5],'skin',k=1.2,pat=scales(4.4,0.24,2)); [m.group().torus(tr(*spire[b])@rx(90)@ry(np.degrees(np.arctan2(*(spire[min(b+1,26)]-spire[b-1])[[0,2]]))),rag[b]-0.6,1.5,'spine' if b%4==1 else 'skin2') for b in(a+1,a+3) if 0<b<26]
    T=spire[0]; m.group(); chain(m,[T,T+V(12,-1,-7),T+V(24,3+3*np.sin(ph*2),-6),T+V(33,10+5*np.sin(ph*2+1),-2)],[8.4,5.6,3.4,1.0],'skin2',k=2)
    P0=spire[-1]; P3=V(3*np.sin(ph),104-abs(A)*0.92-c+q['head']*0.3,14+A*1.35+B[2,3]); P1=P0+V(0,30,-16); P2=P3+V(0,-34,-26-A*0.3); pts=[(1-t)**3*P0+3*t*(1-t)**2*P1+3*t*t*(1-t)*P2+t**3*P3 for t in np.linspace(0,1,13)]
    m.group(); chain(m,pts,lambda t:11.4-2.2*t,'skin',k=2,pat=sk)
    for i in range(1,13):
        d=unit(pts[min(i+1,12)]-pts[i-1]); fr=unit(np.cross(V(1,0,0),d)); fr=fr if fr[2]>0 or fr[1]<-0.5 else -fr; t=i/12; X=np.eye(4); X[:3,0]=V(1,0,0); X[:3,1]=d; X[:3,2]=np.cross(X[:3,0],d); X[:3,3]=pts[i]
        m.group().ell(X@tr(0,0,(6.6-1.4*t)*(1 if X[2,2]>0 else -1)),7.4-1.0*t,5.4,4.6,'belly')
        if t>0.42:       # il cappuccio
            u=(t-0.42)/0.58; wd=31*np.sin(np.pi*min(u*0.80+0.10,1))**0.72*(1+0.06*q['breath']+0.10*q['glow']); m.group() if i%20==0 else None; m.ell(X@tr(0,0,-1.5),wd,7.2,3.4,'cappa',k=3.0,pat=lambda p,n,w=wd:(ribs(1,3.4,-0.18)(p,n),[('skin2',np.abs(p[:,0])>w*0.80)]))
    k=9; d=unit(pts[10]-pts[8]); X=np.eye(4); X[:3,0]=V(1,0,0); X[:3,1]=d; X[:3,2]=np.cross(X[:3,0],d); X[:3,3]=pts[k]
    for s in(-1,1): m.group().torus(X@tr(s*17,2,2.6)@rx(90),5.4,1.7,'spine'); m.group().ell(X@tr(s*17,2,2.6),2.9,2.9,1.8,'eye')       # gli occhi disegnati sul cappuccio
    for i in range(3): m.group().box(X@tr(0,-6-i*8.4,8.2-i*0.3),9.6-i*1.0,1.7,2.2,'spine',r=0.8)                           # il pettorale d'oro
    Hd=tr(*(pts[-1]+V(0,3,3)))@rx(10-q['head']*0.8+A*0.1)@ry(q['yaw'])@scale(1.2); m.group().ell(Hd@tr(0,1,2),9.4,6.6,10,'skin',pat=sk); m.box(Hd@tr(0,0.4,11)@rx(5),6.6,3.6,6.4,'skin',r=2.8,tx=0.74,k=4,pat=sk); J=Hd@tr(0,-1.4,0)@rx(j*0.9)
    m.group().ell(Hd@tr(0,-3.2,8)@rx(j*0.45),5.8,1.4+j*0.07,8.4,'mouth'); m.group().box(J@tr(0,-3.0,8),5.6,1.7,8.0,'skin2',r=1.4,tx=0.8)
    if q['glow']>0.05: m.group().ell(Hd@tr(0,-3.4,10),4.4,1.4+j*0.06,7,'fire')
    for s in(-1,1): m.group().ell(Hd@tr(s*7.2,3.4,6.0)@ry(s*30)@rz(-s*20),2.4,1.5,2.6,'eye'); m.group().box(Hd@tr(s*6.4,5.6,5.4)@ry(s*20)@rz(-s*20),3.6,1.1,4.6,'spine',r=0.8); m.group(); chain(m,[at(Hd,s*3.6,-2.0,14),at(Hd,s*3.7,-7,14.8),at(Hd,s*3.4,-11.5,12.6)],[1.7,1.3,0.3],'tooth',k=0.6)
    m.group().spike(Hd@tr(0,6.6,4)@rx(-24),3.4,0.6,11,'spine'); m.group().ell(Hd@tr(0,8.0,7),2.2,2.2,2.0,'eye')           # l'ureo sulla fronte
    m.group(); chain(m,[at(Hd,0,-3.4,14),at(Hd,1.6*np.sin(ph*2),-5.0-j*0.1,22),at(Hd,3*np.sin(ph*2),-3.6-j*0.1,28)],[1.2,0.9,0.5],'lingua',k=0.6)
    m.mouth=at(Hd,0,-3,14); m.parti=dict(testa=at(Hd,0,1,8),corpo=at(X,0,-6,8),braccia=V(-30,18,B[2,3]+22)); return m
# ------------------------------------------------------------------ i nidi: intero (0) e rotto (1)
def nido(kind,st=0,t=0.0):
    m=Model(); r=np.random.default_rng(len(kind)*7+3); rot=st>0; X0=tr(0,0,0)
    uova=[(-13,0,10,8.2),(6,0,13,9.0),(20,0,3,7.4),(-2,0,-4,9.4),(-20,0,-3,7.6),(9,12,1,7.8)]
    def uovo(x,y,z,s,k):
        if rot:        # guscio aperto, con le schegge attorno
            m.group().ell(tr(x,y+s*0.95,z),s,s*1.1,s,'uovo',pat=spots(4.0,0.30,'macchia',k)); m.box(tr(x,y+s*1.95,z)@rz(-12+k*9),s*1.4,s*0.95,s*1.4,'uovo',r=0.2,op=1); m.group().ell(tr(x,y+s*0.86,z),s*0.80,s*0.34,s*0.80,'dentro')
            for u in range(5): a=np.radians(u*72+k*20); m.group().fin(tr(x+s*0.86*np.sin(a),y+s*0.92,z+s*0.86*np.cos(a))@ry(np.degrees(a))@rx(8),s*0.42,s*0.62,1.0,'uovo',t=0.1)
            return
        b=1+0.03*np.sin(t+k*1.7); m.group().ell(tr(x,y+s*1.12,z)@rz((k%3-1)*9),s*b,s*1.34*b,s*b,'uovo',pat=spots(4.0,0.30,'macchia',k))
    if kind=='istrikora':       # rami, neve e uova
        for i in range(26): a=i*137.5; R=26+4*r.random(); P=V(R*np.sin(np.radians(a)),2.4+7*r.random()*(0.4 if rot else 1),R*0.72*np.cos(np.radians(a))); d=rx(r.uniform(-14,14))@ry(a+90+r.uniform(-24,24)); m.group().limb(P-(d@[0,0,14,0])[:3],P+(d@[0,0,14,0])[:3],2.0,1.1,'ramo')
        for i in range(6): a=i*60+20; m.group().ell(tr(27*np.sin(np.radians(a)),9 if not rot else 4,19*np.cos(np.radians(a))),6,2.4,5,'neve')
    elif kind=='oktopandra':    # uno scoglio di corallo
        m.group().ell(tr(0,3,0),33,8,24,'ramo',pat=rock(5,0.3))
        for i in range(9): a=i*40; x,z=30*np.sin(np.radians(a)),21*np.cos(np.radians(a)); h=(10+9*r.random())*(0.45 if rot else 1); m.group().limb(V(x,3,z),V(x*1.10,h,z*1.08),3.0,1.7,'corallo'); m.limb(V(x*1.05,h*0.6,z*1.04),V(x*1.24+3,h*1.05,z*1.05),1.9,1.1,'corallo',k=1)
    elif kind=='tarantessa':    # il bozzolo di seta
        if not rot:
            m.group().ell(tr(0,25,0)@rz(-8),19*(1+0.02*np.sin(t)),26,18,'uovo',pat=lambda p,n:np.where(((p[:,1]*0.8+p[:,0]*0.6+3*np.sin(p[:,0]*0.2))%6.4)<1.2,-0.26,0).astype(np.float32))
            for (x,y,z) in((-7,30,15),(6,24,17),(-3,16,17),(9,35,12),(-11,20,12)): m.group().ell(tr(x,y,z),3.6,3.2,2.4,'dentro')
        else:
            m.group().ell(tr(0,9,0),20,11,18,'uovo',pat=ribs(1,4,-0.24)); m.ell(tr(0,20,0),24,10,22,'uovo',op=1); m.group().ell(tr(0,10,0),16,3,14,'dentro')
            for i in range(7): a=i*51; m.group().spike(tr(18*np.sin(np.radians(a)),6,16*np.cos(np.radians(a)))@ry(a)@rx(24),4.6,0.6,16+5*r.random(),'uovo',b=0.6)
        for i in range(7): a=np.radians(i*51+10); P=V(16*np.sin(a),30 if not rot else 8,14*np.cos(a)); m.group().limb(P,V(37*np.sin(a),0.6,27*np.cos(a)),1.3,0.8,'uovo')
    elif kind=='gelatrix':      # una pozza di gelatina con le bolle
        m.group().ell(tr(0,2,0),35,8,25,'ramo'); [m.ell(tr(31*np.sin(a),2,22*np.cos(a)),9,5,8,'ramo',k=5) for a in np.radians(np.arange(0,360,45))]
    else:                        # kobrana: sabbia e anfore rotte
        m.group().ell(tr(0,0,0),36,11,26,'neve',pat=fur(0.16,1.3)); m.ell(tr(0,13,0),25,9,18,'neve',op=1)
        for i in range(8): a=i*45+12; m.group().spike(tr(29*np.sin(np.radians(a)),4,21*np.cos(np.radians(a)))@ry(a)@rx(-28),3.8,0.8,9+5*r.random(),'ramo',b=0.4)
    if kind!='tarantessa':
        base={'istrikora':4,'oktopandra':7,'gelatrix':5,'kobrana':3}[kind]
        for k,(x,y,z,s_) in enumerate(uova):
            if rot and y>0: continue
            uovo(x,y+base,z,s_,k)
    return m
def cova(guscio,macchia,dentro,ramo,neve='#ffffff',corallo=None):
    d=dict(COMMON); d.update(uovo=ramp(*guscio),macchia=ramp(*macchia),dentro=ramp(*dentro,glow=True),ramo=ramp(*ramo),neve=SNOW,corallo=ramp(*(corallo or ramo))); return d
NIDI=dict(
 istrikora=cova(('#4a4438','#7e7460','#b6a888','#e0d2ae','#f8eed0','#ffffff'),('#2a2018','#524030','#86684a','#a8825c','#c4a078','#dcbf94'),('#8a2a0a','#c8500e','#f2881e','#ffb84a','#ffe08a','#fff8d0'),('#1e120e','#3c241a','#624028','#8c6240','#b88c60','#dcb88c')),
 oktopandra=cova(('#4a1c3a','#84345a','#c05c7c','#ee94a0','#ffccc4','#fff2ea'),('#2c0a28','#581642','#92285a','#ca486a','#f0807e','#ffc4a8'),('#0a4a5a','#107c8c','#22b8bc','#5ce4d8','#b0fff0','#ffffff'),('#1c2636','#34465a','#54708a','#7e9cb0','#b0c8d0','#e0eeea'),corallo=('#5a1c0c','#a03a12','#e46a22','#ff9c4a','#ffcc88','#fff0cc')),
 tarantessa=cova(('#4a4458','#7a7488','#aca8b8','#d8d4dc','#f4f2f2','#ffffff'),('#4a4458','#7a7488','#aca8b8','#d8d4dc','#f4f2f2','#ffffff'),('#4a0a8a','#7a22c4','#a850f0','#cc8aff','#e8c8ff','#ffffff'),('#1c1628','#322840','#4e4058','#746278','#a894a4','#d0c0c8')),
 gelatrix=cova(('#6a0a5a','#a81c8c','#e84cba','#ff8cd6','#ffc8ec','#ffffff'),('#4a0a4a','#8a1a80','#cc3cae','#f676ca','#ffb4e0','#fff0fa'),('#ff8cd6','#ffa8e0','#ffc4ea','#ffdef4','#fff0fa','#ffffff'),('#0a3c28','#146a3c','#2ca24c','#62d25c','#a8f07c','#e8ffc0')),
 kobrana=cova(('#5a4a34','#8e7a56','#c4ac7c','#ecd6a8','#fcf2d4','#ffffff'),('#163464','#245894','#3e86c4','#74b8e4','#a0d4f0','#c0e8fa'),('#0a5a4a','#148878','#2cb894','#6ce0b0','#c0fad4','#ffffff'),('#4a1c08','#8a3a0a','#c46a24','#e89a4a','#fcc888','#fff0d0')),
)
NIDI['kobrana']['neve']=ramp('#6a4420','#a06c34','#d09a54','#eec684','#fce6b4','#fffae0')
# ------------------------------------------------------------------ un Veloce dello spazio (Cometar è passata ai Volanti)
def lama(m,pts,w,mat,side,th=1.3):
    """una lama ricurva: ellissi piatte lungo i punti; side = verso cui guarda il piatto"""
    m.group(); n=len(pts)-1
    for i in range(n):
        a,b=np.asarray(pts[i],float),np.asarray(pts[i+1],float); t=unit(b-a); x=unit(np.asarray(side,float)-t*np.dot(side,t)); M=np.eye(4); M[:3,0]=x; M[:3,1]=np.cross(t,x); M[:3,2]=t; M[:3,3]=(a+b)/2; r=w[i]*0.5+w[i+1]*0.5; m.ell(M,th*(0.5+0.5*r/max(w)),r,np.linalg.norm(b-a)*0.72,mat,k=1.2)
def astromante(q):      # la mantide delle stelle: ali di cielo notturno e due falci di cristallo
    m=Model(); L=q['lean']; ph=q['tail']*0.1; j=q['jaw']; c=q['crouch']; st=stars(dens=0.05); B=tr(0,45-c*1.0+q['lift'],q['dx']*1.5-8)
    A=B@rx(-6+3*np.sin(ph)-L*0.12); pts=[at(A,0,-1.5*np.sin(i*0.5)+0.10*i*i*0.4,-4-i*7.4) for i in range(8)]; R=(9.4,11.8,13.0,12.6,11.0,8.6,5.4,1.8)       # addome ad anelli
    for i in range(7): m.group().limb(pts[i],pts[i+1],R[i],R[i+1]*0.94,'skin' if i%2==0 else 'skin2')
    op=np.clip((q['wing']+6)/32,0,1.05)       # le ali: chiuse sulla schiena come un mantello, spalancate quando minaccia
    for s in(-1,1):
        for mat,w0,ln,dy,o in(('ala2',14.0,54,5.6,0.66),('ala',12.0,62,8.8,1.0)):
            W=B@tr(s*(5.6+2*op),dy,1)@ry(-s*(7+op*40*o))@rx(-(100-62*op*o))@ry(-s*(58-26*op)); m.group()
            for i in range(9): t=(i+0.4)/9; m.ell(W@tr(s*op*5*np.sin(np.pi*t),t*ln,2.0*np.sin(np.pi*t)),w0*np.sin(np.pi*(0.13+0.80*t))**0.8,ln*0.095,1.1,mat,k=2.2,pat=st if mat=='ala' else None)
    m.group().ell(B@tr(0,1,0),9.0,9.4,10.5,'skin'); m.group().ell(B@tr(0,-3.4,4),6.4,6.6,8.4,'belly',pat=ribs(2,3.6,-0.26))
    N=B@tr(0,4,5)@rx(np.clip(24+L*0.85,2,58)); m.group(); chain(m,[at(N,0,0,0),at(N,0,15,1.0),at(N,0,30,0.4),at(N,0,41,1.4)],[8.6,6.4,7.6,4.8],'skin',k=2); m.group(); chain(m,[at(N,0,4,5.0),at(N,0,18,4.6),at(N,0,31,5.0)],[4.6,3.8,4.2],'belly',k=1.2,pat=ribs(1,4.0,-0.26))
    for s in(-1,1):       # i petali del torace
        for i in range(3): X=N@tr(s*(4.4+i*0.6),7+i*10,-1.4)@rz(-s*(62-i*8))@rx(-22); m.group().fin(X,4.4,11.5+i*1.5,1.1,'spine' if i==2 else 'skin2',t=0.25)
    at_=np.clip(L/30,0,1)
    for s in(-1,1):       # quattro zampe sottili, con un petalo sulla coscia
        for i,(x,z) in enumerate(((25,23),(33,-25))):
            a=(q['legL'][0] if (i%2==0)==(s<0) else q['legR'][0])*0.42; hip=at(B,s*6.4,-3,5-i*9); ft=V(s*x,1.0,B[2,3]+z+a); kn=ik(hip,ft,39,56,(s*0.42,1,0.10*(1-2*i))); an=kn*0.30+ft*0.70+V(0,2.4,0); m.group().limb(hip,kn,4.4,2.9,'skin'); m.group().limb(kn,an,3.0,2.2,'skin2'); m.group().limb(an,ft,2.1,0.6,'spine')
            D=unit(kn-hip); lama(m,[hip+(kn-hip)*u+V(0,-2.6*np.sin(np.pi*u),0) for u in(0.28,0.45,0.62,0.80)],[2.8,7.4,8.0,3.0],'belly',(s,0.25,0.2),1.2); m.group().ell(tr(*kn),2.9,2.9,2.9,'spine')
    for s in(-1,1):       # le falci: in preghiera, alzate, o giù addosso al Robot
        ar=q['armL'] if s<0 else q['armR']; r=np.clip((ar[0]-34)/86,0,1); sw=1.2*np.sin(ph+s); S=at(N,s*5.6,31,3)
        pray=(V(s*13,-18,13),V(s*6,22+sw,13),V(s*1,-29,28)); up=(V(s*17,4,7),V(s*14,30,0),V(s*2,5,52)); giu=(V(s*9,-3,19),V(s*3,13,25),V(-s*7,-44,31)); v=[lerp(lerp(a,b,r),d,at_) for a,b,d in zip(pray,up,giu)]
        E=S+v[0]; K=E+v[1]; T=K+v[2]; m.group().limb(S,E,3.6,2.9,'skin2'); m.group().limb(E,K,3.4,4.2,'skin'); ctrl=(K+T)/2+unit(np.cross(np.cross(v[2],v[1]),v[2]))*13; pt=bez(K,ctrl,T,8); lama(m,pt,[3.4,5.8,7.6,7.8,7.0,5.8,4.2,2.3,0.4],'lama',(1,0,0.0),1.9)
        for i in range(1,6): p=pt[i]; inn=unit((K+T)/2-ctrl); m.group().limb(p+inn*4.0,p+inn*(9.4-i*0.7),1.3,0.2,'spine')       # i denti
        for u in(0.35,0.55,0.75): p=E+(K-E)*u; m.group().limb(p,p+unit(np.cross(v[1],(s,0,0)))*(-7*s),1.4,0.2,'spine')
        m.group().ell(tr(*K),4.8,4.8,4.8,'spine'); m.group().ell(tr(*E),3.6,3.6,3.6,'skin2')
        if s<0: falce=pt[4]
    Hd=tr(*at(N,0,46,3))@rx(8-q['head']*0.7+L*0.15)@ry(q['yaw'])@rz(4*np.sin(ph*0.7))@scale(1.26); m.group().ell(Hd@tr(0,2.4,0),8.6,5.0,5.4,'skin'); m.limb(at(Hd,0,1,1),at(Hd,0,-7.4,3.4),5.2,2.4,'skin',k=2.5); m.group().ell(Hd@tr(0,5.2,3.4)@rx(24),2.6,3.6,1.8,'gemma')
    for s in(-1,1):
        m.group().ell(Hd@tr(s*8.4,4.4,1.6)@rz(-s*28),4.4,6.0,4.8,'eye'); m.group().ell(Hd@tr(s*9.4,5.0,5.0),1.1,1.5,1.0,'mouth'); m.group(); chain(m,[at(Hd,s*2.0,-6.4,4.6),at(Hd,s*(3.8+j*0.07),-9.6,6.0),at(Hd,s*(1.0+j*0.07),-13,5.4)],[1.9,1.5,0.3],'spine',k=0.8)
        w=2.4*np.sin(ph+s*0.7); m.group(); chain(m,[at(Hd,s*2.4,6.4,3.0),at(Hd,s*(6+w*0.3),17,5),at(Hd,s*(11+w),26,1),at(Hd,s*(16+w),31,-8)],[1.5,1.2,0.9,0.5],'spine',k=0.8); m.group().ell(tr(*at(Hd,s*(16+w),31,-8)),2.2,2.2,2.2,'star')
    if q['glow']>0.05: m.group().ell(Hd@tr(0,-9.0,6.6),3.4+q['glow'],3.4+q['glow'],3.4,'fire')
    m.mouth=at(Hd,0,-9,8); m.parti=dict(testa=at(Hd,0,1,5),corpo=at(B,0,3,4),braccia=falce,gambe=at(B,-20,-10,12)); return m
MODELS=dict(astromante=astromante,aquilonix=aquilonix,albatrax=albatrax,quetzalor=quetzalor,nekrovolt=nekrovolt,
 istrikora=istrikora,oktopandra=oktopandra,tarantessa=tarantessa,gelatrix=gelatrix,kobrana=kobrana)
VIEW=dict(astromante=-52,aquilonix=-48,albatrax=-46,quetzalor=-50,nekrovolt=-48,istrikora=-62,oktopandra=-38,tarantessa=-54,gelatrix=-36,kobrana=-28)
ZOOM=dict(astromante=1.40,aquilonix=1.50,albatrax=1.44,quetzalor=1.42,nekrovolt=1.52,istrikora=1.58,oktopandra=1.42,tarantessa=1.62,gelatrix=1.36,kobrana=1.22)
GRANDE=((320,236),(160,222))      # i Volanti vogliono un fotogramma più grande
# dove si colpiscono le ali, in pixel dall'ancora (in volo, a terra): sul polso, lontano dalla testa
ALI=dict(aquilonix=((58,-128),(32,-48)),albatrax=((62,-112),(38,-50)),quetzalor=((58,-142),(38,-60)),nekrovolt=((54,-132),(34,-74)))
SHIFT=dict(astromante=-4,istrikora=-6,tarantessa=8,kobrana=-4)
GOLD=('#4a2408','#8a4a0c','#cc7e14','#f4b430','#ffde72','#fffac8')
PAL=dict(
 astromante=pal(('#3a2a52','#6e5488','#b08cbc','#e2bedc','#f8e4f0','#ffffff'),('#2c1e44','#553c72','#8e669e','#c294bc','#e8c2d8','#fbe8f0'),('#5a2048','#943a6c','#d0648e','#f49cb0','#ffd0d0','#fff0ea'),GOLD,eye='#ffc83a',fire=CYANFIRE,star=ramp('#ffffff','#ffffff','#fff4c0','#ffffff','#ffffff','#ffffff',glow=True),
   ala=('#0a0e2e','#141c52','#22307e','#364cae','#5a78d4','#9ab4f4'),ala2=('#3a1060','#6a2496','#a248c8','#d67ce8','#f6b4f8','#ffe4ff'),lama=gem('#0c3a4a','#127080','#26b0b4','#64e0d4','#b4f8ea','#ffffff'),gemma=gem('#0a4a6a','#1488b0','#2cc4dc','#7cf0f0','#ccfffa','#ffffff')),
 aquilonix=pal(('#1c2a48','#34507a','#5a80a8','#92b6d0','#cce2ec','#ffffff'),('#141e38','#243a60','#40608c','#6a90b4','#a0c4d8','#dceef4'),('#3a4666','#667898','#98acc4','#c6d6e2','#e8f2f4','#ffffff'),('#1a3a6e','#2c62a8','#4c96d4','#84c6ee','#c4ecfa','#ffffff'),eye='#ff5a2a',fire=ICEFIRE,ice=gem('#1a4a86','#2c7cc0','#58b0e4','#98daf6','#d6f6fe','#ffffff'),
   penna=('#16244a','#284678','#4674a8','#78a6cc','#b4d8ea','#eafaff'),penna2=('#101a36','#1c305a','#325684','#5682aa','#88b2ce','#c4e2f0'),becco=GOLD,becco2=('#3a1a08','#6e360c','#a86214','#d89428','#f6c65a','#ffeeb0'),zampa=GOLD),
 albatrax=pal(('#4a5670','#7a8ca4','#aec0cc','#dae6e8','#f6faf6','#ffffff'),('#28324a','#465872','#6e8498','#9cb2be','#c8d8dc','#eef6f4'),('#4a5264','#7e8a98','#b0bcc2','#d8e0de','#f0f4ee','#ffffff'),('#0a1422','#132438','#203c56','#345a76','#527e96','#82a8b8'),eye='#ffd63a',fire=CYANFIRE,
   penna=('#0c2438','#143e56','#20627a','#38909e','#66bec0','#aee6dc'),penna2=('#4a5670','#7a8ca4','#aec0cc','#dae6e8','#f6faf6','#ffffff'),becco=('#5a1c0c','#a03a12','#e46a22','#ff9c4a','#ffcc88','#fff0cc'),becco2=('#4a1408','#862c10','#c45420','#ee8444','#ffb888','#ffe6cc'),sacca=('#5a1420','#94283a','#cc4c54','#f08078','#ffb8a4','#ffe4d4'),
   scafo=('#141a2c','#232e48','#38496a','#566c90','#8098b4','#b8ccd8'),scafo2=('#4a0a12','#861220','#c2222a','#ec4640','#ff8468','#ffc8a8'),barn=('#2a3440','#4a5c66','#768a8c','#a8b8b0','#d2dcca','#f4f6e4'),zampa=('#5a1c0c','#a03a12','#e46a22','#ff9c4a','#ffcc88','#fff0cc'),zampa2=('#4a1408','#862c10','#c45420','#ee8444','#ffb888','#ffe6cc'),cresta=('#0c2438','#143e56','#20627a','#38909e','#66bec0','#aee6dc')),
 quetzalor=pal(('#06282a','#0c4a44','#14785e','#28a87a','#5cd49a','#b0f6c4'),('#051e22','#0a3836','#10584a','#1c7e60','#3ca47c','#7cd0a2'),('#4a3a10','#86701e','#c4a834','#ecd45a','#fdf09a','#fffde0'),('#4a0c2c','#8c1a48','#d43468','#fc6c86','#ffaeae','#ffe4da'),eye='#ff3a2a',fire=GREENFIRE,
   penna=('#062a4a','#0c4a7e','#1478b4','#32a8de','#74d2f4','#c8f4ff'),penna2=('#06303a','#0c5658','#148878','#2cb894','#6ce0b0','#c0fad4'),penna3=('#4a0616','#8a0e20','#cc2226','#f24c34','#ff8a58','#ffcca4'),lingua=('#5a0a1a','#98162a','#d42c3c','#f85a5a','#ff9a8c','#ffd4c8')),
 nekrovolt=pal(('#120c14','#241a26','#3e2e3c','#5e4a54','#866e70','#b49c94'),('#0c080e','#1a121c','#2c202c','#46363e','#66525a','#907a7c'),('#3a2c24','#6a5442','#9c8264','#c8ae88','#e8d4ae','#fbf2d8'),('#3a1a08','#6e360e','#a86018','#d8922e','#f6c464','#fff0b8'),eye='#6affc8',fire=GREENFIRE,
   penna=('#160e18','#2c1e2c','#4a3444','#70525c','#9a7a78','#c8aa9c'),penna2=('#241420','#44283a','#6c4454','#966670','#c0928e','#e4c2b2'),osso=('#4a3c30','#84705a','#bca684','#e4d2ac','#f8eed0','#ffffff'),pelle=('#4a1420','#84303a','#bc5a58','#e08a7c','#f6baa6','#ffe4d6'),mane=('#5a4c44','#8e7e70','#c0b09c','#e4d8c4','#f8f2e4','#ffffff'),becco=('#1c1418','#362a2c','#584844','#806c60','#ac967e','#d8c6a4'),becco2=('#160f12','#2a2022','#463836','#68574e','#8e7a68','#b8a48a')),
 istrikora=pal(('#1e1416','#3a2826','#5e4238','#8a6650','#b89272','#e4c6a0'),('#140e10','#281c1c','#443028','#684c3c','#927058','#c09c7e'),('#3a2c28','#6a5246','#9c7e68','#cca88a','#eccfb0','#fcf0da'),('#2a2018','#524030','#86684a','#b8946a','#dcbf94','#f6e6c8'),eye='#ff9a2a',snow=SNOW,
   aculeo=('#1c1620','#38303c','#5c5260','#8a7e88','#b8acb0','#e4dcd8'),punta=('#6a5a5c','#a08e8a','#d0c0b4','#f2e8dc','#ffffff','#ffffff')),
 oktopandra=pal(('#2c0a28','#581642','#92285a','#ca486a','#f0807e','#ffc4a8'),('#200722','#421038','#701d4e','#a63660','#d4626e','#f49c8c'),('#6a3a4c','#a46a70','#d8a494','#f6d2b8','#fff0dc','#ffffff'),('#4a2408','#8a4a0c','#cc7e14','#f4b430','#ffde72','#fffac8'),eye='#ffd23a',fire=CYANFIRE,eyeball=('#5a5a7c','#8c8cac','#bebed2','#e2e2ec','#fafafa','#ffffff'),becco=('#160f1c','#2c2234','#4a3c50','#6e5c72','#9a889a','#ccbcc8')),
 tarantessa=pal(('#0e0a16','#1c1628','#322840','#4e4058','#746278','#a894a4'),('#0a0710','#15101e','#261e32','#3c3048','#5a4a62','#847088'),('#1a0a3a','#34186a','#5c34a4','#8a5cd4','#bc94f2','#e8d4ff'),('#4a1c08','#8a3a0a','#cc6412','#f4942a','#ffc45e','#ffeeb0'),eye='#ff3a4a',fire=GREENFIRE,claw=('#3a0a10','#701420','#ac2830','#e05048','#ff9478','#ffdcc4')),
 gelatrix=pal(('#0a3c28','#146a3c','#2ca24c','#62d25c','#a8f07c','#e8ffc0'),('#083024','#105636','#228646','#4cb454','#86dc6c','#c8f8a4'),('#0a3c28','#146a3c','#2ca24c','#62d25c','#a8f07c','#e8ffc0'),('#4a0a4a','#8a1a80','#cc3cae','#f676ca','#ffb4e0','#fff0fa'),eye='#ff5ac8',fire=PINKFIRE,bolla=('#2ca24c','#62d25c','#a8f07c','#d8ffa4','#f4ffd8','#ffffff'),nucleo=gem('#6a0a5a','#a81c8c','#e84cba','#ff8cd6','#ffc8ec','#ffffff'),eyeball=('#5a5a7c','#8c8cac','#bebed2','#e2e2ec','#fafafa','#ffffff')),
 kobrana=pal(('#2a1808','#54300c','#8a5614','#c08426','#e8b850','#fce8a0'),('#0c1c3a','#163464','#245894','#3e86c4','#74b8e4','#c0e8fa'),('#4e3c2c','#84694c','#b89a72','#dec69c','#f4e6c4','#fffaea'),('#06303a','#0c5658','#148878','#2cb894','#6ce0b0','#c0fad4'),eye='#ff3a2a',fire=GREENFIRE,cappa=ramp('#3a200a','#74440e','#b87a1c','#eab43c','#fce08a','#fff8d4',gain=1.25),lingua=('#5a0a1a','#98162a','#d42c3c','#f85a5a','#ff9a8c','#ffd4c8')),
)
def build(kind,pose={}):
    q=dict(POSE); q.update(pose); return MODELS[kind](q)
